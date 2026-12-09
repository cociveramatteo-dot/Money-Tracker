import Foundation

/// Esito della pulizia cache (S-93b): byte realmente liberati e residuo ancora presente.
nonisolated struct CacheCleanupResult: Equatable, Sendable {
    let freedBytes: Int64
    let remainingBytes: Int64
}

/// Wrapper Sendable per `URLCache` (thread-safe per documentazione Foundation).
nonisolated private final class URLCacheBox: @unchecked Sendable {
    let cache: URLCache
    init(_ cache: URLCache) { self.cache = cache }
}

/// Calcolo e pulizia sicura dei dati temporanei/rigenerabili dell'app (S-93b).
///
/// Pulisce SOLO dati temporanei che si rigenerano da soli o file residui di export/anteprima:
/// - `URLCache.shared` (risposte HTTP memorizzate)
/// - `Library/Caches/` (escluse le cartelle di sistema gestite da iOS e i file SQLite di URLCache)
/// - `tmp/` (`temporaryDirectory`: PDF report, esportazioni/anteprime temporanee, residui diagnostici)
/// - `Documents/Inbox/` (se presente: copie temporanee da «Apri in Bucktrail»)
/// - cache in memoria rigenerabili (`AccountBalanceCache`)
///
/// NON tocca MAI database SwiftData (`default.store*`), Keychain, chiavi E2E, `UserDefaults`,
/// backup automatici di import (`Application Support/import/`), backup E2E (`Application Support/E2EBackup/`),
/// `AuditLogger` (`Application Support/audit-log.jsonl`), cassetta bozze (`BankInbox`) o memoria (`MemoryStore`).
nonisolated struct AppCacheCleaner: Sendable {
    static let shared = AppCacheCleaner.defaultInstance()

    /// Cartelle di sistema dentro `Library/Caches` gestite da iOS da non toccare.
    private static let systemCacheEntries: Set<String> = [
        "Snapshots",
        "com.apple.dyld",
        "com.apple.metal",
        "com.apple.opengl",
        "com.apple.nsurlsessiond",
        "com.apple.UIKit.pboard",
        "CloudKit",
    ]

    /// File SQLite/cartelle gestiti direttamente da `URLCache` dentro `Library/Caches/<bundle-id>/`.
    /// Conteggiati tramite `URLCache.currentDiskUsage` e svuotati con `removeAllCachedResponses()`.
    private static let urlCacheManagedEntries: Set<String> = [
        "Cache.db",
        "Cache.db-wal",
        "Cache.db-shm",
        "fsCachedData",
    ]

    /// Protezione difensiva: nomi di file/cartelle utente che non vanno mai eliminati
    /// anche se in uno scenario di test o fallback si trovassero in una cartella temporanea.
    private static let protectedUserDataNames: Set<String> = [
        "default.store",
        "default.store-wal",
        "default.store-shm",
        "bank-inbox-v1.json",
        "bank-inbox-v1.json.corrupt",
        "audit-log.jsonl",
        "E2EBackup",
        ".DS_Store",
    ]

    private static let protectedUserDataPrefixes: [String] = [
        "memory-v1-",
    ]

    let cacheDirectories: [URL]
    let cachesRootDirectory: URL?
    let bundleIdentifier: String?
    private let urlCacheBox: URLCacheBox?
    let onMemoryCacheReset: (@Sendable () async -> Void)?

    init(
        cacheDirectories: [URL],
        cachesRootDirectory: URL? = nil,
        bundleIdentifier: String? = nil,
        urlCache: URLCache? = nil,
        onMemoryCacheReset: (@Sendable () async -> Void)? = nil
    ) {
        self.cacheDirectories = Self.deduplicate(cacheDirectories)
        self.cachesRootDirectory = cachesRootDirectory?.resolvingSymlinksInPath().standardizedFileURL
        self.bundleIdentifier = bundleIdentifier
        self.urlCacheBox = urlCache.map(URLCacheBox.init)
        self.onMemoryCacheReset = onMemoryCacheReset
    }

    static func defaultInstance() -> AppCacheCleaner {
        let fm = FileManager.default
        var dirs: [URL] = []
        let cachesDir = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
        if let cachesDir {
            dirs.append(cachesDir)
        }
        dirs.append(fm.temporaryDirectory)
        if let docsDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            dirs.append(docsDir.appendingPathComponent("Inbox", isDirectory: true))
        }
        return AppCacheCleaner(
            cacheDirectories: dirs,
            cachesRootDirectory: cachesDir,
            bundleIdentifier: Bundle.main.bundleIdentifier,
            urlCache: URLCache.shared,
            onMemoryCacheReset: {
                await MainActor.run {
                    AccountBalanceCache.shared.invalidateAll()
                }
            }
        )
    }

    /// Calcola in modo sincrono i byte eliminabili in sicurezza (da chiamare fuori dal main thread).
    func calculateSize() -> Int64 {
        let fm = FileManager.default
        var total: Int64 = 0
        if let urlCache = urlCacheBox?.cache {
            total += max(0, Int64(urlCache.currentDiskUsage))
        }
        for root in cacheDirectories {
            total += directorySize(at: root, root: root, fileManager: fm)
        }
        return max(0, total)
    }

    /// Calcola in modo asincrono fuori dal main thread i byte eliminabili.
    func calculateSizeAsync() async -> Int64 {
        await Task.detached(priority: .userInitiated) {
            self.calculateSize()
        }.value
    }

    /// Pulisce tutti i dati temporanei/cache in sicurezza e restituisce i byte realmente liberati.
    func clean() async -> CacheCleanupResult {
        let fm = FileManager.default
        let urlCacheBefore: Int64 = max(0, Int64(urlCacheBox?.cache.currentDiskUsage ?? 0))
        let diskBefore = cacheDirectories.reduce(Int64(0)) { acc, root in
            acc + directorySize(at: root, root: root, fileManager: fm)
        }

        if let urlCache = urlCacheBox?.cache {
            urlCache.removeAllCachedResponses()
        }

        for root in cacheDirectories {
            cleanDirectory(at: root, root: root, isRoot: true, fileManager: fm)
        }

        if let onMemoryCacheReset {
            await onMemoryCacheReset()
        }

        let diskAfter = cacheDirectories.reduce(Int64(0)) { acc, root in
            acc + directorySize(at: root, root: root, fileManager: fm)
        }
        // `URLCache.removeAllCachedResponses()` può svuotare il DB SQLite in modo asincrono su CFNetwork:
        // dopo l'invocazione la cache HTTP è logicamente azzerata (0 byte utili).
        let urlCacheAfter: Int64 = 0
        let remaining = max(0, diskAfter + urlCacheAfter)
        let freed = max(0, (diskBefore - diskAfter) + urlCacheBefore)
        return CacheCleanupResult(freedBytes: freed, remainingBytes: remaining)
    }

    /// Esegue la pulizia fuori dal main thread.
    func cleanAsync() async -> CacheCleanupResult {
        await Task.detached(priority: .userInitiated) {
            await self.clean()
        }.value
    }

    /// Formatta i byte con stile file (base 1000, coerente con Impostazioni iOS e Android).
    static func formattedSize(_ bytes: Int64, locale: Locale = .current) -> String {
        let clamped = max(0, bytes)
        let style = ByteCountFormatStyle(
            style: .file,
            allowedUnits: [.bytes, .kb, .mb, .gb],
            spellsOutZero: false,
            includesActualByteCount: false,
            locale: locale
        )
        return style.format(clamped)
    }

    // MARK: - Helpers privati

    private static func deduplicate(_ urls: [URL]) -> [URL] {
        var seen: Set<String> = []
        var result: [URL] = []
        for url in urls {
            let canonical = url.resolvingSymlinksInPath().standardizedFileURL
            if seen.insert(canonical.path).inserted {
                result.append(canonical)
            }
        }
        return result
    }

    private func isCachesRoot(_ dir: URL) -> Bool {
        guard let cachesRootDirectory else { return false }
        return dir.path == cachesRootDirectory.path
    }

    private func isBundleURLCacheContainer(_ dir: URL) -> Bool {
        guard let cachesRootDirectory, let bundleIdentifier, !bundleIdentifier.isEmpty else { return false }
        let expected = cachesRootDirectory.appendingPathComponent(bundleIdentifier, isDirectory: true).path
        return dir.path == expected
    }

    private func shouldSkipEntry(url: URL, parent: URL, root: URL) -> Bool {
        let name = url.lastPathComponent
        if Self.protectedUserDataNames.contains(name) { return true }
        if Self.protectedUserDataPrefixes.contains(where: { name.hasPrefix($0) }) { return true }
        if isCachesRoot(root), parent.path == root.path,
           (Self.systemCacheEntries.contains(name) || name.hasPrefix("com.apple.")) {
            return true
        }
        if isBundleURLCacheContainer(parent), Self.urlCacheManagedEntries.contains(name) {
            return true
        }
        return false
    }

    private func directorySize(at dir: URL, root: URL, fileManager fm: FileManager) -> Int64 {
        guard let children = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey, .fileSizeKey],
            options: []
        ) else {
            return 0
        }

        var sum: Int64 = 0
        for child in children {
            if shouldSkipEntry(url: child, parent: dir, root: root) { continue }
            guard let values = try? child.resourceValues(
                forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey, .fileSizeKey]
            ) else { continue }
            // Sicurezza: mai seguire symlink fuori dalla cartella cache.
            if values.isSymbolicLink == true { continue }
            if values.isDirectory == true {
                sum += directorySize(at: child, root: root, fileManager: fm)
            } else if values.isRegularFile == true, let size = values.fileSize {
                sum += Int64(max(0, size))
            }
        }
        return sum
    }

    @discardableResult
    private func cleanDirectory(at dir: URL, root: URL, isRoot: Bool, fileManager fm: FileManager) -> Bool {
        guard let children = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey],
            options: []
        ) else {
            return false
        }

        var hasKeptChildren = false
        for child in children {
            if shouldSkipEntry(url: child, parent: dir, root: root) {
                hasKeptChildren = true
                continue
            }
            guard let values = try? child.resourceValues(
                forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey]
            ) else {
                hasKeptChildren = true
                continue
            }
            // Sicurezza: non seguire symlink; non uscire mai dalla directory cache.
            if values.isSymbolicLink == true {
                hasKeptChildren = true
                continue
            }
            if values.isDirectory == true {
                let childFullyCleared = cleanDirectory(at: child, root: root, isRoot: false, fileManager: fm)
                if childFullyCleared && !isBundleURLCacheContainer(child) {
                    if (try? fm.removeItem(at: child)) == nil {
                        hasKeptChildren = true
                    }
                } else {
                    hasKeptChildren = true
                }
            } else {
                if (try? fm.removeItem(at: child)) == nil {
                    hasKeptChildren = true
                }
            }
        }
        return !isRoot && !hasKeptChildren
    }
}
