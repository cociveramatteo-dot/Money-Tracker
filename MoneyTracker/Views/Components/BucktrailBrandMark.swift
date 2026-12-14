import SwiftUI
import UIKit
import Combine

// MARK: - Animazione di apertura «Bucktrail» (T-SPLASH, approvata da Matteo il 2026-12-11)
//
// Il logo (tre barre + linea che sale + freccia) è disegnato qui, senza sfondo: lo sfondo lo
// dà sempre il tema dell'utente. Il fotogramma finale dell'animazione è lo stesso logo che
// compare, statico, in tutte le schermate che prima usavano il cerchio a torta
// (blocco Face ID, benvenuto, login, caricamento).
// Tempi e curve sono quelli del prototipo approvato (ms).

// MARK: Tempi

struct BucktrailMarkFrame: Equatable {
    var barScale: [Double]      // 3 barre: scala verticale 0…1
    var barOpacity: [Double]
    var line: Double            // avanzamento della linea 0…1
    var arrowScale: Double
    var arrowOpacity: Double
    var reveal: Double          // onda di colore sulla terza barra 0…1
    var wordmark: Double        // comparsa della scritta 0…1
    var shift: Double           // spostamento verso il basso del logo (pt), 24 → 0

    /// Durata dell'animazione vera e propria.
    static let end: Double = 3400
    /// Fotogramma finale fermo prima della dissolvenza, e durata della dissolvenza.
    static let hold: Double = 450
    static let fade: Double = 350
    static var total: Double { end + hold + fade }

    static let final = BucktrailMarkFrame.at(end)

    static func at(_ t: Double) -> BucktrailMarkFrame {
        func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
        func pr(_ a: Double, _ b: Double) -> Double { clamp((t - a) / (b - a)) }
        func out(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
        func inOut(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
        func back(_ x: Double) -> Double { let k = 1.4; return 1 + (k + 1) * pow(x - 1, 3) + k * pow(x - 1, 2) }

        let bars = (0..<3).map { out(pr(250 + Double($0) * 150, 1050 + Double($0) * 150)) }
        let ap = pr(2000, 2400)
        return BucktrailMarkFrame(
            barScale: bars,
            barOpacity: bars.map { clamp($0 * 4) },
            line: inOut(pr(950, 2050)),
            arrowScale: 0.35 + 0.65 * back(ap),
            arrowOpacity: clamp(ap * 3),
            reveal: out(pr(1800, 2500)),
            wordmark: out(pr(2300, 3300)),
            shift: 24 * (1 - inOut(pr(2200, 3100)))
        )
    }
}

// MARK: Orologio condiviso

/// Un solo orologio per tutte le viste dell'apertura (quella a tutto schermo e quella dentro la
/// finestra di copertura del blocco Face ID): così restano sincronizzate e il «salta» vale per
/// entrambe. Parte una sola volta per processo: se l'app resta in stand-by e poi si riapre,
/// l'animazione non riparte.
@MainActor
final class OpeningGate: ObservableObject {
    static let shared = OpeningGate()

    @Published private(set) var isFinished: Bool
    private var startDate: Date?
    private var offsetMs: Double = 0
    private var runner: Task<Void, Never>?

    private init() {
        // Nei test automatici l'apertura è spenta: non deve cambiare i flussi esistenti.
        // `--opening` la riaccende per registrare e controllare le animazioni che vengono dopo.
        isFinished = (MoneyTrackerApp.isUITesting && !ProcessInfo.processInfo.arguments.contains("--opening"))
            || MoneyTrackerApp.isRunningUnitTests
        if isFinished { AppReveal.shared.openingFinished() }
    }

    /// Millisecondi trascorsi dall'inizio (compreso l'eventuale «salta»).
    func elapsedMs(at date: Date) -> Double {
        guard let startDate else { return 0 }
        return date.timeIntervalSince(startDate) * 1000 + offsetMs
    }

    /// Chiamato dalla prima vista che compare; ripetuto non fa nulla.
    func begin() {
        guard !isFinished, startDate == nil else { return }
        startDate = Date()
        if UIAccessibility.isReduceMotionEnabled { offsetMs = BucktrailMarkFrame.end }
        OpeningHaptics.start()
        runner = Task { [weak self] in
            while let self, !self.isFinished {
                if self.elapsedMs(at: Date()) >= BucktrailMarkFrame.total { self.finish() }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    /// Un tocco porta l'animazione subito al fotogramma finale.
    func skip() {
        guard !isFinished, startDate != nil else { return }
        let now = elapsedMs(at: Date())
        if now < BucktrailMarkFrame.end {
            offsetMs += BucktrailMarkFrame.end - now
            OpeningHaptics.skip()
        }
    }

    func finish() {
        isFinished = true
        AppReveal.shared.openingFinished()
        runner?.cancel()
        runner = nil
    }

    /// Serve al blocco Face ID: prima l'animazione, poi la richiesta di sblocco.
    func waitUntilFinished() async {
        while !isFinished { try? await Task.sleep(for: .milliseconds(60)) }
    }
}

// MARK: Logo

private enum BucktrailPalette {
    static let bar   = Color(lightHex: 0x2B2F2D, darkHex: 0xE4E8E2)
    static let red   = Color(lightHex: 0xB5251C, darkHex: 0xE2573F)
    static let mid   = Color(lightHex: 0xD9A03A, darkHex: 0xD9A03A)
    static let green = Color(lightHex: 0x1F9A5E, darkHex: 0x3FBF84)
    static let amber = Color(lightHex: 0xDBA544, darkHex: 0xDBA544)
}

/// Il logo senza sfondo, disegnato nelle coordinate dell'icona (1024 pt, finestra 770×560).
struct BucktrailLogo: View {
    var frame: BucktrailMarkFrame = .final
    var width: CGFloat = 130

    private static let trail: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 168, y: 770))
        p.addCurve(to: CGPoint(x: 350, y: 617), control1: CGPoint(x: 250, y: 700), control2: CGPoint(x: 310, y: 625))
        p.addCurve(to: CGPoint(x: 468, y: 642), control1: CGPoint(x: 395, y: 608), control2: CGPoint(x: 420, y: 660))
        p.addCurve(to: CGPoint(x: 625, y: 525), control1: CGPoint(x: 525, y: 620), control2: CGPoint(x: 550, y: 535))
        p.addCurve(to: CGPoint(x: 690, y: 480), control1: CGPoint(x: 655, y: 521), control2: CGPoint(x: 665, y: 505))
        p.addLine(to: CGPoint(x: 842, y: 328))
        return p
    }()

    private static let arrow: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 886, y: 286))
        p.addLine(to: CGPoint(x: 869, y: 358))
        p.addLine(to: CGPoint(x: 811, y: 302))
        p.closeSubpath()
        return p
    }()

    private static let revealCenter = CGPoint(x: 790, y: 368)
    private static let barStyle = StrokeStyle(lineWidth: 80, lineCap: .round, lineJoin: .round)
    private static let lineStyle = StrokeStyle(lineWidth: 28, lineCap: .round, lineJoin: .round)

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 770
            var c = ctx
            c.scaleBy(x: s, y: s)
            c.translateBy(x: -140, y: -260)
            draw(&c)
        }
        .frame(width: width, height: width * 560 / 770)
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext) {
        let f = frame
        // Barre: livello a parte, così la linea può «scavare» lo spazio vuoto che la circonda.
        ctx.drawLayer { layer in
            for i in 0..<2 {
                var l = layer
                grow(&l, scale: f.barScale[i], opacity: f.barOpacity[i])
                let rect = i == 0 ? CGRect(x: 230, y: 540, width: 140, height: 260)
                                  : CGRect(x: 442, y: 420, width: 140, height: 380)
                l.fill(Path(roundedRect: rect, cornerRadius: 42), with: .color(BucktrailPalette.bar))
            }
            // Terza barra: nasce come le altre; al contatto con la freccia si colora di verde e ambra
            // con un'onda che parte dal punto di contatto.
            var b = layer
            grow(&b, scale: f.barScale[2], opacity: f.barOpacity[2])
            b.clip(to: Path(roundedRect: CGRect(x: 653, y: 300, width: 141, height: 500), cornerRadius: 42))
            b.fill(Path(CGRect(x: 640, y: 290, width: 170, height: 520)), with: .color(BucktrailPalette.bar))
            if f.reveal > 0 {
                let r = f.reveal * 470
                let c = Self.revealCenter
                let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                var rv = b
                rv.clip(to: circle)
                rv.fill(Path(CGRect(x: 640, y: 290, width: 170, height: 520)), with: .color(BucktrailPalette.amber))
                var poly = Path()
                poly.move(to: CGPoint(x: 640, y: 290)); poly.addLine(to: CGPoint(x: 810, y: 290))
                poly.addLine(to: CGPoint(x: 810, y: 348)); poly.addLine(to: CGPoint(x: 640, y: 518))
                poly.closeSubpath()
                rv.fill(poly, with: .color(BucktrailPalette.green))
                if f.reveal < 1 {
                    b.stroke(circle, with: .color(BucktrailPalette.green.opacity(0.7 * (1 - f.reveal))),
                             style: StrokeStyle(lineWidth: 7))
                }
            }
            if f.line > 0.003 {
                var k = layer
                k.blendMode = .destinationOut
                k.stroke(Self.trail.trimmedPath(from: 0, to: f.line), with: .color(.black), style: Self.barStyle)
            }
        }
        // Linea che sale: dal rosso all'ambra al verde.
        if f.line > 0.003 {
            ctx.stroke(
                Self.trail.trimmedPath(from: 0, to: f.line),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: BucktrailPalette.red, location: 0),
                        .init(color: BucktrailPalette.mid, location: 0.5),
                        .init(color: BucktrailPalette.green, location: 1)
                    ]),
                    startPoint: CGPoint(x: 168, y: 770), endPoint: CGPoint(x: 842, y: 328)),
                style: Self.lineStyle)
        }
        // Freccia: compare alla fine, con un piccolo rimbalzo.
        if f.arrowOpacity > 0 {
            var a = ctx
            a.opacity = f.arrowOpacity
            a.translateBy(x: 840, y: 330)
            a.scaleBy(x: f.arrowScale, y: f.arrowScale)
            a.translateBy(x: -840, y: -330)
            a.fill(Self.arrow, with: .color(BucktrailPalette.green))
            a.stroke(Self.arrow, with: .color(BucktrailPalette.green),
                     style: StrokeStyle(lineWidth: 8, lineJoin: .round))
        }
    }

    /// Crescita dal basso (la base delle barre sta a y = 800).
    private func grow(_ l: inout GraphicsContext, scale: Double, opacity: Double) {
        l.opacity = opacity
        l.translateBy(x: 0, y: 800)
        l.scaleBy(x: 1, y: max(scale, 0.001))
        l.translateBy(x: 0, y: -800)
    }
}

// MARK: Logo + scritta

/// Logo con la scritta «Bucktrail» sotto (Space Grotesk Bold, come il titolo dell'app).
/// Nel fotogramma finale è identico in tutte le schermate in cui compare.
struct BucktrailBrandMark: View {
    var frame: BucktrailMarkFrame = .final
    var logoWidth: CGFloat = 130
    var showsWordmark = true

    var body: some View {
        VStack(spacing: 20) {
            BucktrailLogo(frame: frame, width: logoWidth)
                .offset(y: frame.shift)
            if showsWordmark {
                Text("Bucktrail")
                    .font(DS.Typo.wordmark)
                    .tracking(4.2 * (1 - frame.wordmark) - 0.52)
                    .foregroundStyle(DS.ink)
                    .opacity(frame.wordmark)
                    .offset(y: 12 * (1 - frame.wordmark))
                    .blur(radius: 6 * (1 - frame.wordmark))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bucktrail")
    }
}

// MARK: Schermata di apertura

/// Animazione a tutto schermo: sta sopra a tutto, anche prima del Face ID e del login.
/// Un tocco la porta subito alla fine; poi si dissolve nella schermata successiva.
struct BucktrailOpeningView: View {
    @ObservedObject private var gate = OpeningGate.shared

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = gate.elapsedMs(at: timeline.date)
            let fadeStart = BucktrailMarkFrame.end + BucktrailMarkFrame.hold
            let alpha = 1 - min(1, max(0, (t - fadeStart) / BucktrailMarkFrame.fade))
            ZStack {
                DS.paper.ignoresSafeArea()
                BucktrailBrandMark(frame: .at(t))
            }
            .opacity(alpha)
        }
        .contentShape(Rectangle())
        .onTapGesture { gate.skip() }
        .onAppear { gate.begin() }
        .accessibilityAddTraits(.isModal)
    }
}
