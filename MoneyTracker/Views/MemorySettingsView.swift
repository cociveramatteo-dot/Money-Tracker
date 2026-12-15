import SwiftData
import SwiftUI

struct MemorySettingsView: View {
    @Query private var accounts: [Account]
    @Query private var categories: [Category]
    @ObservedObject private var auth = SupabaseManager.shared
    @AppStorage("demoModeEnabled") private var demo = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @State private var snapshot: MemoryPanelSnapshot?
    @State private var filter: MemoryPanelEntry.Kind?
    @State private var confirmation: Confirmation?
    @State private var latestRemoval: MemoryPanelEntry?
    @State private var error = false
    @State private var busy = false
    @State private var compactHeader = false
    @State private var fixture: MemoryService?

    private enum Confirmation: Identifiable {
        case delete(MemoryPanelEntry), forget
        var id: String {
            switch self {
            case .delete(let entry): entry.id
            case .forget: "forget"
            }
        }
    }

    private var service: MemoryService { fixture ?? .shared }
    private var expectedScope: String { MemoryScope.scope(for: auth.userID?.uuidString.lowercased()) }
    private var visible: MemoryPanelSnapshot? {
        guard fixture != nil || (!demo && snapshot?.scope == expectedScope) else { return nil }
        return snapshot
    }
    private var active: [MemoryPanelEntry] { visible?.entries.filter { $0.deletedAt == nil } ?? [] }
    private var deleted: [MemoryPanelEntry] {
        Array((visible?.entries ?? []).filter { $0.deletedAt != nil }
            .sorted { ($0.deletedAt ?? 0) > ($1.deletedAt ?? 0) }.prefix(20))
    }
    private var size: String {
        ByteCountFormatter.string(fromByteCount: visible?.bytes ?? 0, countStyle: .file)
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.m) {
                    header.id("memory_top")
                    filters(reader)
                    content
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.bottom, DS.Space.l)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 80
            } action: { _, compact in
                compactHeader = compact
            }
            .accessibilityIdentifier("memory_scroll")
        }
        .background(DS.paper)
        .navigationBarTitleDisplayMode(.inline)
        .themedNavBar()
        .toolbar {
            if compactHeader {
                ToolbarItem(placement: .principal) {
                    Text("memory_panel_short_title").font(DS.Typo.rowName)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let entry = latestRemoval, deleted.contains(where: { $0.id == entry.id }) {
                undoBanner(entry)
            }
        }
        .task(id: "\(expectedScope):\(demo):\(scenePhase)") {
            guard scenePhase == .active else { return }
            if fixture == nil { fixture = await makeFixture() }
            for _ in 0..<4 {
                await refresh()
                if demo || visible != nil || Task.isCancelled { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        .onChange(of: expectedScope) { _, _ in
            confirmation = nil
            latestRemoval = nil
        }
        .onChange(of: demo) { _, _ in
            confirmation = nil
            latestRemoval = nil
        }
        .sheet(item: $confirmation) { action in
            confirmationSheet(action)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(DS.surface)
        }
        .alert("memory_panel_error", isPresented: $error) {
            Button("OK", role: .cancel) {}
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("memory_panel_title")
                .font(DS.Typo.wordmark)
                .tracking(DS.Typo.screenTitleTracking)
                .foregroundStyle(DS.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("memory_title")
            Label {
                Text(String(format: NSLocalizedString("memory_panel_storage", comment: ""), size))
            } icon: {
                Image(systemName: "lock.shield")
            }
            .font(DS.Typo.caption)
            .foregroundStyle(DS.smoke)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func filters(_ reader: ScrollViewProxy) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: DS.Space.s) {
                FilterChip(title: Text("\(NSLocalizedString("memory_panel_all", comment: "")) (\(active.count.formatted()))"), isActive: filter == nil) {
                    filter = nil
                    reader.scrollTo("memory_top", anchor: .top)
                }
                .accessibilityIdentifier("memory_filter_all")
                ForEach(MemoryPanelEntry.Kind.allCases, id: \.self) { kind in
                    FilterChip(title: Text(kind.filterTitle), isActive: filter == kind) {
                        filter = kind
                        reader.scrollTo("memory_top", anchor: .top)
                    }
                    .accessibilityIdentifier("memory_filter_\(kind.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var content: some View {
        if visible?.available != true {
            Card {
                if visible == nil && !demo {
                    ProgressView().tint(DS.accent)
                } else {
                    Text(demo ? "memory_panel_demo" : "memory_panel_unavailable")
                        .accessibilityIdentifier("memory_unavailable")
                }
            }
        } else {
            let shown = active.filter { filter == nil || $0.kind == filter }
            if shown.isEmpty {
                Card {
                    Text("memory_panel_empty")
                        .accessibilityIdentifier("memory_empty")
                }
            }
            ForEach(MemoryPanelEntry.Kind.allCases, id: \.self) { kind in
                let rows = shown.filter { $0.kind == kind }
                if !rows.isEmpty {
                    section(kind.title, count: rows.count, entries: rows)
                }
            }
            if !deleted.isEmpty && filter == nil {
                section("memory_panel_deleted", count: deleted.count, entries: deleted)
            }
            if filter == nil {
                VStack(spacing: DS.Space.s) {
                    actionButton("memory_panel_forget", icon: "trash", kind: .outline) { confirmation = .forget }
                        .accessibilityIdentifier("memory_forget")
                        .disabled(busy)
                    Text("memory_panel_safe")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, DS.Space.l)
            }
        }
    }

    private func section(_ title: LocalizedStringKey, count: Int, entries: [MemoryPanelEntry]) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack {
                Text(title)
                    .font(DS.Typo.secondary.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: DS.Space.s)
                Text(count.formatted()).monospacedDigit()
            }
            .font(DS.Typo.caption)
            .foregroundStyle(DS.smoke)
            Card {
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    ForEach(entries) { entry in
                        if entry.id != entries.first?.id { ThinDivider() }
                        row(entry)
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: DS.Layout.cardRadius)
                    .strokeBorder(DS.divider, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private func row(_ entry: MemoryPanelEntry) -> some View {
        let deleted = entry.deletedAt != nil
        let appearance = appearance(entry)
        return VStack(alignment: .leading, spacing: DS.Space.xs) {
            HStack(spacing: DS.Space.s) {
                if !deleted {
                    Image(systemName: appearance.icon)
                        .font(DS.Typo.rowName)
                        .foregroundStyle(appearance.ink)
                        .frame(width: 38, height: 38)
                        .background(appearance.fill, in: RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            if appearance.dashed {
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(appearance.ink, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            }
                        }
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: DS.Space.s) {
                            rowTitle(entry).fixedSize()
                            rowBadge(entry, appearance: appearance)
                        }
                        VStack(alignment: .leading, spacing: DS.Space.xs) {
                            rowTitle(entry)
                            rowBadge(entry, appearance: appearance)
                        }
                    }
                    Text(subtitle(entry))
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if deleted {
                    restoreButton(entry, banner: false)
                } else if entry.kind != .ignored {
                    Button { confirmation = .delete(entry) } label: {
                        Image(systemName: "trash")
                            .font(DS.Typo.rowName)
                            .foregroundStyle(DS.smoke)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("memory_panel_delete"))
                    .accessibilityIdentifier("memory_delete")
                    .disabled(busy)
                }
            }
            if entry.kind == .ignored && !deleted {
                compactButton("memory_panel_stop_ignoring", icon: nil, banner: false) {
                    confirmation = .delete(entry)
                }
                .accessibilityIdentifier("memory_stop_ignoring")
                .disabled(busy)
            }
        }
    }

    private func rowTitle(_ entry: MemoryPanelEntry) -> some View {
        Text(title(entry))
            .font(DS.Typo.rowName.weight(.semibold))
            .foregroundStyle(entry.deletedAt == nil ? DS.ink : DS.smoke)
            .strikethrough(entry.deletedAt != nil)
            .fixedSize(horizontal: false, vertical: true)
    }

    private struct Appearance {
        let icon: String
        let ink: Color
        let fill: Color
        var badge: LocalizedStringKey?
        var badgeIcon: String?
        var dashed = false
    }

    @ViewBuilder private func badge(_ appearance: Appearance) -> some View {
        if let key = appearance.badge {
            HStack(spacing: DS.Space.xs) {
                if let icon = appearance.badgeIcon { Image(systemName: icon).accessibilityHidden(true) }
                Text(key)
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(appearance.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(appearance.fill, in: Capsule())
        }
    }

    @ViewBuilder private func rowBadge(_ entry: MemoryPanelEntry, appearance: Appearance) -> some View {
        if entry.deletedAt == nil, entry.relation == "categorized", let category = categoryName(entry) {
            Text(category)
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(DS.fog.opacity(0.65), in: Capsule())
        } else {
            badge(appearance)
        }
    }

    private func categoryName(_ entry: MemoryPanelEntry) -> String? {
        categories.first { $0.id.uuidString.lowercased() == entry.target.lowercased() }?.name ?? entry.label
    }

    private func appearance(_ entry: MemoryPanelEntry) -> Appearance {
        guard entry.deletedAt == nil else { return Appearance(icon: "", ink: DS.smoke, fill: DS.fog) }
        switch entry.kind {
        case .accounts:
            if entry.state == "suspended" || accounts.contains(where: { $0.id.uuidString.lowercased() == entry.target.lowercased() && $0.isArchived }) {
                return Appearance(icon: "creditcard", ink: DS.danger, fill: DS.dangerSoft, badge: "memory_panel_suspended")
            }
            if entry.state == "verified" {
                return Appearance(icon: "creditcard", ink: DS.accent, fill: DS.accentSoft, badge: "memory_panel_verified", badgeIcon: "lock")
            }
            return Appearance(icon: "creditcard", ink: DS.plannedText, fill: DS.plannedSoft, badge: "memory_panel_assumed", dashed: true)
        case .names:
            return Appearance(icon: entry.relation == "titled" ? "tag" : "square.grid.2x2", ink: DS.accent, fill: DS.accentSoft)
        case .formats:
            if entry.state == "consolidated" {
                return Appearance(icon: "doc.text", ink: DS.accent, fill: DS.accentSoft, badge: "memory_panel_consolidated")
            }
            if entry.corrections >= 2 {
                return Appearance(icon: "doc.text", ink: DS.danger, fill: DS.dangerSoft, badge: "memory_panel_suspended")
            }
            return Appearance(icon: "doc.text", ink: DS.plannedText, fill: DS.plannedSoft, badge: "memory_panel_provisional", dashed: true)
        case .ignored:
            return Appearance(icon: "eye.slash", ink: DS.smoke, fill: DS.fog)
        case .transfers:
            return Appearance(icon: "arrow.left.arrow.right", ink: DS.transfer, fill: DS.transfer.opacity(0.13))
        case .people:
            return Appearance(icon: "person", ink: DS.accent, fill: DS.accentSoft, badge: entry.relation == "self" ? "memory_panel_self" : "memory_panel_person")
        }
    }

    private func title(_ entry: MemoryPanelEntry) -> String {
        let source = sourceName(entry.source)
        switch entry.kind {
        case .accounts:
            let suffix = entry.from.split(separator: ":", maxSplits: 1).last.map(String.init) ?? ""
            return suffix.isEmpty || entry.from.hasPrefix("sourceOnly:") ? source : "\(source) · ••\(suffix)"
        case .names:
            if entry.relation == "titled" { return entry.label ?? entry.target }
            let party = entry.from.localizedCapitalized
            guard entry.deletedAt != nil else { return party }
            return "\(party) → \(categoryName(entry) ?? NSLocalizedString("memory_panel_missing_category", comment: ""))"
        case .formats:
            let key = entry.confirmations == 1 ? "memory_panel_format_one" : "memory_panel_format_many"
            return "\(source) · \(String(format: NSLocalizedString(key, comment: ""), entry.confirmations.formatted()))"
        case .ignored:
            return entry.label.map { "\(source) · «\($0)…»" } ?? source
        case .transfers:
            return "\(accountName(entry.from)) → \(accountName(entry.target))"
        case .people:
            if entry.relation == "self" { return entry.label ?? entry.target }
            return "\(entry.from.uppercased()) → \(entry.label ?? NSLocalizedString("memory_panel_person", comment: ""))"
        }
    }

    private func sourceName(_ source: String) -> String {
        switch source {
        case "wallet", "apple wallet": "Apple Wallet"
        case "com.google.android.apps.walletnfcrel": "Google Wallet"
        case "unicredit", "com.unicredit": "UniCredit"
        default: source.capitalized
        }
    }

    private func subtitle(_ entry: MemoryPanelEntry) -> String {
        if entry.deletedAt != nil { return NSLocalizedString("memory_panel_deleted_note", comment: "") }
        let date = Date(timeIntervalSince1970: TimeInterval(entry.at)).formatted(.dateTime.day().month(.abbreviated))
        if entry.kind == .ignored {
            return String(format: NSLocalizedString("memory_panel_hits", comment: ""), entry.confirmations.formatted(), date)
        }
        var detail: [String] = []
        if entry.kind == .accounts { detail.append(accountName(entry.target)) }
        if entry.relation == "titled" {
            detail.append(String(format: NSLocalizedString("memory_panel_from", comment: ""), entry.from.uppercased()))
        }
        if let alias = entry.detail { detail.append(String(format: NSLocalizedString("memory_panel_currency_alias", comment: ""), alias)) }
        if entry.relation == "self" { detail.append(NSLocalizedString("memory_panel_self_note", comment: "")) }
        let dateKey = entry.corrections > 0 && entry.kind != .formats ? "memory_panel_corrected" : "memory_panel_learned"
        detail.append(String(format: NSLocalizedString(dateKey, comment: ""), date))
        if entry.confirmations > 0 && entry.kind != .formats {
            let key = entry.confirmations == 1 ? "memory_panel_confirmation_one" : "memory_panel_confirmations"
            detail.append(String(format: NSLocalizedString(key, comment: ""), entry.confirmations.formatted()))
        }
        return detail.joined(separator: " · ")
    }

    private func accountName(_ id: String) -> String {
        accounts.first { $0.id.uuidString.lowercased() == id.lowercased() }?.name
            ?? NSLocalizedString("memory_panel_missing_account", comment: "")
    }

    private func undoBanner(_ entry: MemoryPanelEntry) -> some View {
        HStack(spacing: DS.Space.s) {
            Text(String(format: NSLocalizedString("memory_panel_removed", comment: ""), title(entry)))
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.heroText)
                .frame(maxWidth: .infinity, alignment: .leading)
            restoreButton(entry, banner: true)
        }
        .padding(.leading, DS.Space.m)
        .padding(.trailing, DS.Space.xs)
        .background(DS.hero, in: RoundedRectangle(cornerRadius: DS.Layout.cardRadius))
        .padding(.horizontal, DS.Layout.margin)
        .padding(.bottom, DS.Space.s)
        .task(id: entry.id) {
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { latestRemoval = nil }
        }
    }

    private func restoreButton(_ entry: MemoryPanelEntry, banner: Bool) -> some View {
        compactButton("memory_panel_restore", icon: "arrow.uturn.backward", banner: banner) {
            perform { service, scope in await service.panelRestore(entry, scope: scope) }
        }
        .accessibilityIdentifier(banner ? "memory_undo" : "memory_restore")
        .disabled(busy)
    }

    private func compactButton(_ label: LocalizedStringKey, icon: String?, banner: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Space.xs) {
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(label)
            }
            .multilineTextAlignment(.center)
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(banner ? DS.heroAccent : DS.ink)
            .padding(.horizontal, DS.Space.s)
            .padding(.vertical, DS.Space.s)
            .background(banner ? DS.heroDivider : DS.fog.opacity(0.65), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private enum ActionKind { case outline, destructive, cancel }

    private func actionButton(_ label: LocalizedStringKey, icon: String? = nil, kind: ActionKind, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Space.s) {
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(label)
            }
            .multilineTextAlignment(.center)
            .font(DS.Typo.rowName.weight(.semibold))
            .foregroundStyle(kind == .destructive ? DS.surface : kind == .outline ? DS.danger : DS.ink)
            .padding(DS.Space.s)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(kind == .destructive ? DS.danger : kind == .outline ? DS.dangerSoft : DS.surface,
                        in: RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DS.Layout.buttonRadius)
                    .strokeBorder(kind == .outline ? DS.danger : DS.divider, lineWidth: kind == .destructive ? 0 : 1)
            }
        }
        .buttonStyle(.plain)
    }

    private func confirmationSheet(_ action: Confirmation) -> some View {
        let deleting: MemoryPanelEntry?
        if case .delete(let entry) = action { deleting = entry } else { deleting = nil }
        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                HStack(alignment: .top, spacing: DS.Space.m) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(DS.danger)
                        .frame(width: 44, height: 44)
                        .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: DS.Space.xs) {
                        Text(deleting == nil ? "memory_panel_confirm_forget" : "memory_panel_confirm_delete")
                            .font(DS.Typo.sectionTitle)
                            .foregroundStyle(DS.ink)
                            .accessibilityAddTraits(.isHeader)
                        if let deleting {
                            Text(title(deleting)).foregroundStyle(DS.smoke)
                        } else {
                            Text(String(format: NSLocalizedString("memory_panel_current", comment: ""), size))
                                .foregroundStyle(DS.smoke)
                        }
                    }
                    .font(DS.Typo.caption)
                }
                Text(deleting == nil ? "memory_panel_forget_body" : "memory_panel_delete_body")
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.ink)
                if deleting == nil {
                    VStack(alignment: .leading, spacing: DS.Space.s) {
                        Label("memory_panel_safe", systemImage: "checkmark.circle")
                            .foregroundStyle(DS.ink)
                        Label("memory_panel_rebuild", systemImage: "checkmark.circle")
                            .foregroundStyle(DS.smoke)
                    }
                    .font(DS.Typo.caption)
                    .padding(DS.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DS.paper, in: RoundedRectangle(cornerRadius: 12))
                }
                actionButton(deleting == nil ? "memory_panel_forget" : deleting?.kind == .ignored ? "memory_panel_stop_ignoring" : "memory_panel_delete",
                             icon: "trash", kind: .destructive) {
                    confirmation = nil
                    if let deleting {
                        perform(showUndo: true) { service, scope in await service.panelDelete(deleting, scope: scope) }
                    } else {
                        perform { service, scope in
                            let forgotten = await service.panelForgetAll(scope: scope)
                            if forgotten, fixture == nil {
                                let history = await MemoryHistoryReader(modelContainer: modelContext.container).makeEntries()
                                if let history {
                                    await service.panelRebuildHistory(history.entries, fingerprint: history.fingerprint, scope: scope)
                                }
                            }
                            return forgotten
                        }
                    }
                }
                .accessibilityIdentifier("memory_confirm")
                actionButton("memory_panel_cancel", kind: .cancel) { confirmation = nil }
                    .accessibilityIdentifier("memory_cancel")
            }
            .padding(DS.Layout.margin)
            .padding(.top, DS.Space.s)
            .frame(maxWidth: 580)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("memory_confirmation")
    }

    private func refresh() async {
        let current = await service.panelSnapshot()
        guard !Task.isCancelled else { return }
        snapshot = current
    }

    private func perform(showUndo: Bool = false, _ action: @escaping (MemoryService, String) async -> Bool) {
        guard !busy, let current = visible, current.available else { return }
        busy = true
        let previous = Set(deleted.map(\.id))
        Task {
            let succeeded = await action(service, current.scope)
            if succeeded, fixture == nil { await BankInboxViewModel.shared.refreshMemoryProjection() }
            await refresh()
            if succeeded, showUndo, visible?.scope == current.scope {
                latestRemoval = deleted.first { !previous.contains($0.id) }
            } else {
                latestRemoval = nil
            }
            error = !succeeded && visible?.scope == current.scope
            busy = false
        }
    }
}

private extension MemoryPanelEntry.Kind {
    var title: LocalizedStringKey {
        switch self {
        case .accounts: "memory_panel_accounts"
        case .names: "memory_panel_names"
        case .formats: "memory_panel_formats"
        case .ignored: "memory_panel_ignored"
        case .transfers: "memory_panel_transfers"
        case .people: "memory_panel_people"
        }
    }

    var filterTitle: LocalizedStringKey {
        switch self {
        case .names: "memory_panel_filter_names"
        case .formats: "memory_panel_filter_formats"
        case .ignored: "memory_panel_filter_ignored"
        default: title
        }
    }
}

private extension MemorySettingsView {
    func makeFixture() async -> MemoryService? {
        #if DEBUG && targetEnvironment(simulator)
        guard MoneyTrackerApp.isUITesting,
              ProcessInfo.processInfo.arguments.contains("--uitesting-memory-panel") else { return nil }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("memory-panel-" + UUID().uuidString)
        let fixture = MemoryService(directoryURL: directory)
        let date = Int64(Date().timeIntervalSince1970) - 86_400
        let first = accounts.first?.id.uuidString ?? UUID().uuidString
        let second = accounts.dropFirst().first?.id.uuidString ?? UUID().uuidString
        await fixture.correctAccount(sourceKey: "UniCredit", kind: .card, suffix: "1234", accountId: first, eventId: "card", at: date)
        await fixture.recordAssumedAccount(sourceKey: "Apple Wallet", kind: .walletCard, suffix: "1234", accountId: first, eventId: "wallet", at: date)
        await fixture.correctAccount(sourceKey: "Fineco", kind: .card, suffix: "2813", accountId: second, eventId: "fineco", at: date)
        await fixture.contradictAccount(sourceKey: "Fineco", kind: .card, suffix: "2813", chosenAccountId: first, eventId: "contradiction", at: date)
        await fixture.correctTitle(counterpartyKey: "Supermercato Esselunga", title: "Esselunga", eventId: "name", at: date)
        if let category = categories.first {
            await fixture.correctCategory(counterpartyKey: "Pepco", direction: .out, categoryId: category.id.uuidString,
                                          categoryLabel: category.name, eventId: "category", at: date)
        }
        let spec = #"{"before":"pagamento","after":"<eol>","alias":"e","currency":"EUR","direction":"out","kind":"card"}"#
        for source in ["N26", "Wise"] {
            await fixture.upsertFormatTemplate(sourceKey: source, titleKey: "pagamento", spec: spec,
                                               state: source == "N26" ? "consolidated" : "provisional",
                                               confirmations: source == "N26" ? 9 : 1, corrections: 0, lastAppliedAt: date, createdAt: date)
        }
        let signature = "unicredit|novità per te|offerte"
        await fixture.recordIgnoreSignature(sourceKey: "UniCredit", signature: signature, at: date)
        let hits = (1...4).map { BankIgnoreHit(id: "hit-\($0)", scope: MemoryScope.localScope, source: "UniCredit", signature: signature, at: date) }
        _ = await fixture.recordBankIgnoreHits(hits, scope: MemoryScope.localScope)
        await fixture.correctTransferPair(debitAccountId: first, creditAccountId: second, eventId: "transfer", at: date)
        await fixture.recordPersonAlias(counterpartyKey: "Luca Rossi", personId: "luca", personLabel: "Luca", eventId: "person", at: date)
        await fixture.recordSelfName("Matteo Coci", eventId: "owner", at: date)
        return fixture
        #else
        return nil
        #endif
    }
}
