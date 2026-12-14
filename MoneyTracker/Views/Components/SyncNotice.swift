import SwiftUI

/// Cosa dire sulla sincronizzazione. Se va tutto bene non si dice niente: un problema si annuncia
/// una volta sola, e quando si risolve lo si conferma.
enum SyncNotice: Equatable {
    case offline, failed, backOnline, recovered

    var text: LocalizedStringKey { LocalizedStringKey(key) }

    var key: String {
        switch self {
        case .offline:    "Sei senza internet: intanto salvo tutto qui"
        case .failed:     "Non riesco a sincronizzare: riprovo da solo"
        case .backOnline: "Di nuovo connesso"
        case .recovered:  "Tutto di nuovo sincronizzato"
        }
    }

    var icon: String {
        switch self {
        case .offline:    "wifi.slash"
        case .failed:     "exclamationmark.arrow.triangle.2.circlepath"
        case .backOnline: "wifi"
        case .recovered:  "checkmark"
        }
    }
}

/// Ricorda il problema già annunciato, così i tentativi successivi restano muti.
struct SyncNoticeTracker {
    private var reported: SyncNotice?

    mutating func notice(for status: SyncStatus) -> SyncNotice? {
        switch status {
        case .syncing:
            return nil
        case .offline:
            guard reported != .offline else { return nil }
            reported = .offline
            return .offline
        case .waitingForRetry:
            guard reported == nil else { return nil }
            reported = .failed
            return .failed
        case .idle:
            defer { reported = nil }
            return reported.map { $0 == .offline ? .backOnline : .recovered }
        }
    }
}

/// La barretta in alto: compare per qualche secondo e se ne va.
struct SyncNoticeBanner: View {
    let status: SyncStatus
    @ObservedObject private var reveal = AppReveal.shared
    @State private var tracker = SyncNoticeTracker()
    @State private var shown: SyncNotice?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            if let shown {
                HStack(spacing: 6) {
                    Image(systemName: shown.icon)
                        .scaledFont(size: 11, weight: .semibold)
                        .accessibilityHidden(true)
                    Text(shown.text)
                        .scaledFont(size: 12, weight: .medium)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(DS.paper)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(DS.ink.opacity(0.88), in: Capsule())
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
                .padding(.top, 8)
                .padding(.horizontal, DS.Space.m)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilityIdentifier("syncNotice")
            }
        }
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8), value: shown)
        .onChange(of: status, initial: true) { _, next in
            guard let notice = tracker.notice(for: next) else { return }
            shown = notice
            AccessibilityNotification.Announcement(String(localized: String.LocalizationValue(notice.key))).post()
        }
        // I secondi contano solo da quando la schermata è davvero visibile (non sotto l'apertura).
        .task(id: Visible(notice: shown, ready: reveal.isReady)) {
            guard shown != nil, reveal.isReady else { return }
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            shown = nil
        }
    }

    private struct Visible: Equatable {
        let notice: SyncNotice?
        let ready: Bool
    }
}
