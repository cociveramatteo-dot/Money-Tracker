import SwiftUI

// MARK: - Unified Host Modifier (Tour Spotlight + Chapter Picker + Done Modal + Pin Maps)

extension View {
    /// Ospita gli overlay del Giro guidato e delle Mappe a pallini (S-91i).
    /// Va applicato una volta sul root (`ContentView`) e una volta dentro ogni foglio che ospita tappe/mappe.
    func guideHost(_ host: GuideTourHost) -> some View {
        modifier(GuideHostModifier(host: host))
    }
}

private struct GuideHostModifier: ViewModifier {
    let host: GuideTourHost
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var guide: GuideStore { .shared }

    private var hasActiveOverlay: Bool {
        if let step = guide.currentStep, step.host == host { return true }
        if host == .root && (guide.isTourActive || guide.isSummaryPending) { return true }
        if let mapID = guide.activeMap, mapID.host == host { return true }
        if host == .root && (guide.isShowingChapterPicker || guide.completedChapterSummary != nil) { return true }
        return false
    }

    private var needsPlainVeil: Bool {
        if guide.isSummaryPending || guide.completedChapterSummary != nil { return true }
        guard let step = guide.currentStep else { return false }
        return step.host != .root
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if hasActiveOverlay {
                    GeometryReader { proxy in
                        let anchors = GuideAnchorRegistry.shared.records
                        ZStack {
                        // 0. Velo continuo sul root: foglio in apertura, tappa dentro un foglio, «Fatto» in arrivo.
                        if host == .root {
                            Rectangle()
                                .fill(GuideVeil.color)
                                .ignoresSafeArea()
                                .contentShape(Rectangle())
                                .onTapGesture {}
                                .opacity(needsPlainVeil ? 1 : 0)
                                .allowsHitTesting(needsPlainVeil)
                                .accessibilityHidden(true)
                                .transaction { $0.animation = nil }
                        }

                        // 1. Live Tour Spotlight (if active step belongs to this host)
                        if let step = guide.currentStep, step.host == host {
                            let steps = guide.currentChapterSteps
                            let index = guide.currentStepIndex
                            TourSpotlightLayer(
                                step: step,
                                stepNumber: index + 1,
                                totalSteps: max(1, steps.count),
                                isLastStep: index + 1 >= steps.count,
                                host: host,
                                anchors: anchors,
                                proxy: proxy,
                                onSkip: {
                                    guide.cancelTour(setDemoMode: { demoModeEnabled = $0 })
                                },
                                onNext: {
                                    guide.advanceStep()
                                },
                                onBack: index > 0 ? { guide.previousStep() } : nil,
                                onMissingAnchor: {
                                    guide.skipMissingAnchorIfNeeded(stepID: step.id)
                                }
                            )
                            .zIndex(100)
                        }

                        // 2. Live Numbered Pin Map (if active map belongs to this host)
                        if let mapID = guide.activeMap, mapID.host == host {
                            let mapDef = GuideCatalog.map(for: mapID)
                            GuideMapOverlayLayer(
                                map: mapDef,
                                host: host,
                                anchors: anchors,
                                proxy: proxy,
                                highlightedPin: Binding(
                                    get: { guide.highlightedMapPin },
                                    set: { guide.highlightedMapPin = $0 }
                                ),
                                onSwitchSibling: mapID.siblingMap.map { sibling in
                                    { guide.switchMap(to: sibling) }
                                },
                                onClose: { guide.closeMap() }
                            )
                            .zIndex(110)
                        }

                        // 3. Chapter Picker Sheet (root only, matching Giro1.png)
                        if host == .root && guide.isShowingChapterPicker {
                            GuideChapterPickerOverlay(
                                completedChapters: guide.completedChapters,
                                onSelect: { chapter in
                                    guide.startChapter(
                                        chapter,
                                        demoModeEnabled: demoModeEnabled,
                                        setDemoMode: { demoModeEnabled = $0 }
                                    )
                                },
                                onDismiss: {
                                    guide.cancelTour(setDemoMode: { demoModeEnabled = $0 })
                                }
                            )
                            .zIndex(120)
                        }

                        // 4. Chapter Done Modal (root only, matching Giro2.png)
                        if host == .root, let finishedChapter = guide.completedChapterSummary {
                            GuideChapterDoneOverlay(
                                chapter: finishedChapter,
                                onNextChapter: finishedChapter.nextChapter.map { next in
                                    {
                                        guide.startChapter(
                                            next,
                                            demoModeEnabled: demoModeEnabled,
                                            setDemoMode: { demoModeEnabled = $0 }
                                        )
                                    }
                                },
                                onReturnToUserData: {
                                    guide.exitTourToUserData(setDemoMode: { demoModeEnabled = $0 })
                                }
                            )
                            .zIndex(130)
                            .transition(.opacity)
                        }
                        }
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .animation(reduceMotion ? .none : .smooth(duration: 0.3), value: guide.completedChapterSummary)
                    }
                    .transition(.opacity)
                }
            }
            // Mappe, tour, scelta capitolo e riepilogo compaiono e spariscono con una dissolvenza.
            .animation(reduceMotion ? .none : .smooth(duration: 0.3), value: hasActiveOverlay)
    }
}

enum GuideVeil {
    static var color: Color { Color(lightHex: 0x121614, darkHex: 0x050706).opacity(0.64) }
}

// MARK: - Tour Spotlight Layer (Even-Odd Veil + Mint Ring + Smart Bubble)

private struct TourSpotlightLayer: View {
    let step: GuideTourStep
    let stepNumber: Int
    let totalSteps: Int
    let isLastStep: Bool
    let host: GuideTourHost
    let anchors: [GuideAnchorID: GuideAnchorRecord]
    let proxy: GeometryProxy
    let onSkip: () -> Void
    let onNext: () -> Void
    var onBack: (() -> Void)? = nil
    let onMissingAnchor: () -> Void

    @State private var bubbleSize: CGSize = CGSize(width: 330, height: 190)
    /// Contenuto del fumetto: cambia solo dopo che quello precedente è sfumato via.
    @State private var shown: ShownStep? = nil
    /// Vero quando la tappa è assestata: buco, anello e fumetto compaiono insieme, già al loro posto.
    @State private var revealed = false
    /// Ultimo buco mostrato: durante l'uscita resta fermo mentre la pagina sotto si muove.
    @State private var frozenHole: Hole? = nil
    /// Stessa schermata della tappa prima: il riflettore non sparisce, scivola sul nuovo elemento.
    @State private var gliding = false

    private struct ShownStep {
        let step: GuideTourStep
        let number: Int
        let total: Int
        let isLast: Bool
        let canGoBack: Bool
    }

    private struct Hole: Equatable {
        let rect: CGRect
        let radius: CGFloat
    }
    private var keyboardOverlap: CGFloat {
        guard let top = GuideStore.shared.keyboardTopGlobal else { return 0 }
        return max(0, proxy.frame(in: .global).maxY - top)
    }
    @AccessibilityFocusState private var bubbleFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var veilColor: Color { GuideVeil.color }

    private func resolvedHole(for anchor: GuideAnchorID) -> Hole? {
        guard let entry = anchors[anchor] else { return nil }
        let hostGlobal = proxy.frame(in: .global)
        let raw = CGRect(
            x: entry.globalRect.minX - hostGlobal.minX,
            y: entry.globalRect.minY - hostGlobal.minY,
            width: entry.globalRect.width,
            height: entry.globalRect.height
        )
        guard raw.width > 1, raw.height > 1 else { return nil }
        let pad = entry.padding
        var rect = raw.insetBy(dx: -pad, dy: -pad)
        // Mantieni il buco dentro la larghezza dello schermo con margine pulito
        let minX = max(4, rect.minX)
        let maxX = min(proxy.size.width - 4, rect.maxX)
        let minY = max(4, rect.minY)
        let maxY = min(proxy.size.height - 4, rect.maxY)
        guard maxX > minX + 4, maxY > minY + 4 else { return nil }
        rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        return Hole(rect: rect, radius: entry.cornerRadius + min(pad, 4))
    }

    private var bubbleWidth: CGFloat {
        let sideMargin: CGFloat = dynamicTypeSize.isAccessibilitySize ? 12 : 20
        let maxAllowed = max(240, proxy.size.width - sideMargin * 2)
        return dynamicTypeSize.isAccessibilitySize ? maxAllowed : min(342, maxAllowed)
    }

    var body: some View {
        let size = proxy.size
        let current = shown?.step.id == step.id && !GuideStore.shared.isLeavingStep
        let live = current ? shown.flatMap { resolvedHole(for: $0.step.anchor) } : nil
        let visible = current && revealed
        let hole = visible ? live : frozenHole
        let holeRect = hole?.rect ?? CGRect(x: -300, y: -300, width: 0, height: 0)
        let holeRadius = hole?.radius ?? 0

        ZStack(alignment: .topLeading) {
            // 1. Velo sempre uguale; il buco si apre e si chiude con un tappo dello stesso colore,
            // così fra una tappa e l'altra lo schermo non lampeggia.
            SpotlightVeilShape(hole: holeRect, cornerRadius: holeRadius)
                .fill(veilColor, style: FillStyle(eoFill: true))
                .allowsHitTesting(false)
            RoundedRectangle(cornerRadius: holeRadius, style: .circular)
                .fill(veilColor)
                .frame(width: holeRect.width, height: holeRect.height)
                .position(x: holeRect.midX, y: holeRect.midY)
                .animation(holeFade(visible, current: current)) { $0.opacity((visible && live != nil) || gliding ? 0 : 1) }
                .allowsHitTesting(false)
            // Anello verde Sentiero intorno al buco (come Giro1..5.png)
            RoundedRectangle(cornerRadius: holeRadius, style: .continuous)
                .strokeBorder(DS.heroAccent, lineWidth: 2)
                .frame(width: holeRect.width, height: holeRect.height)
                .position(x: holeRect.midX, y: holeRect.midY)
                .animation(holeFade(visible, current: current)) { $0.opacity((visible && live != nil) || gliding ? 1 : 0) }
                .allowsHitTesting(false)

            // Hit-testing selettivo: con un gesto «prova» i 4 quadranti attorno al buco assorbono i tocchi
            // e l'interno resta libero; in ogni altro caso (anche in transizione) è tutto bloccato.
            if visible, let live, step.allowHoleInteraction {
                quadrantBlockers(around: live.rect, in: size)
            } else {
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: size.width, height: size.height)
                    .onTapGesture {}
            }

            // 2. Bolla esplicativa posizionata in modo intelligente (mai tagliata, mai sotto tab bar / notch)
            if let shown {
                let target = current ? live : frozenHole
                let placement = computeBubblePlacement(
                    hole: target?.rect ?? CGRect(x: size.width / 2, y: 0, width: 0, height: 0),
                    preferred: shown.step.preferredPlacement,
                    in: size
                )
                bubbleView(shown, arrowEdge: target == nil ? .none : placement.arrowEdge, arrowOffsetX: placement.arrowOffsetX, maxHeight: placement.maxHeight)
                    .frame(width: bubbleWidth)
                    .onGeometryChange(for: CGSize.self) { geo in
                        geo.size
                    } action: { newSize in
                        if abs(newSize.height - bubbleSize.height) > 1 || abs(newSize.width - bubbleSize.width) > 1 {
                            bubbleSize = newSize
                        }
                    }
                    .compositingGroup()
                    .id(shown.step.id)
                    .position(x: placement.centerX, y: placement.centerY)
                    .animation(fade(visible)) { $0.opacity(visible && keyboardOverlap <= 40 ? 1 : 0) }
                    .allowsHitTesting(visible && keyboardOverlap <= 40)
                    .accessibilityHidden(!visible)
                    .accessibilityFocused($bubbleFocused)
                // Tastiera aperta (tappa «prova»): la bolla lascia posto; Avanti resta sopra la tastiera.
                if visible && keyboardOverlap > 40 {
                    Button {
                        Self.dismissKeyboard()
                    } label: {
                        Text(GuideL10n.string("guide_next", fallback: "Avanti"))
                            .font(DS.Typo.secondary.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(Color(lightHex: 0x121614, darkHex: 0x121614)))
                    }
                    .buttonStyle(.plain)
                    .position(x: size.width - 70, y: size.height - keyboardOverlap - 34)
                    .accessibilityIdentifier("guide_keyboard_next")
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            onSkip()
        }
        .onChange(of: live) { _, newHole in
            if visible, let newHole { frozenHole = newHole }
        }
        .onChange(of: visible) { _, isVisible in
            if isVisible, let live { frozenHole = live }
        }
        .task(id: step.id) {
            await present()
        }
    }

    /// Si anima solo la trasparenza: buco, anello e fumetto compaiono già al loro posto, senza «volare».
    private func fade(_ visible: Bool) -> Animation? {
        reduceMotion ? nil : .smooth(duration: visible ? 0.28 : 0.16)
    }

    /// Quando si lascia la tappa (gesto o «Avanti») la pagina cambia sotto il buco: buco e anello spariscono subito.
    private func holeFade(_ visible: Bool, current: Bool) -> Animation? {
        current ? fade(visible) : nil
    }

    /// Uscita della tappa precedente, attesa che pagina ed elemento siano fermi, poi entrata.
    private func present() async {
        let next = ShownStep(step: step, number: stepNumber, total: totalSteps, isLast: isLastStep, canGoBack: onBack != nil)
        let hadContent = shown != nil
        let glide = hadContent && frozenHole != nil && GuideStore.shared.staysOnPage && !reduceMotion
        gliding = glide
        revealed = false
        if hadContent {
            try? await Task.sleep(for: .milliseconds(glide ? 90 : 140))
            guard !Task.isCancelled else { return }
        }
        shown = next

        var waited = 0
        var stableSamples = 0
        var lastRect: CGRect? = nil
        while waited < 2600 {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            waited += 40
            guard GuideStore.shared.navigatedStepID == next.step.id else { continue }
            let rect = GuideAnchorRegistry.shared.records[next.step.anchor]?.globalRect
            if let rect, rect == lastRect { stableSamples += 1 } else { stableSamples = 0 }
            lastRect = rect
            if stableSamples >= 3 { break }
        }
        // Sicurezza: se l'ancora non compare (es. dati demo modificati), salta la tappa senza crash.
        if GuideAnchorRegistry.shared.records[next.step.anchor] == nil {
            gliding = false
            onMissingAnchor()
            return
        }
        if glide {
            withAnimation(Motion.move) { revealed = true }
        } else {
            revealed = true
        }

        // Annuncio VoiceOver + focus sulla bolla
        try? await Task.sleep(for: .milliseconds(glide ? 340 : 200))
        guard !Task.isCancelled else { return }
        gliding = false
        bubbleFocused = true
        let title = GuideL10n.string(next.step.titleKey, fallback: next.step.titleFallback)
        let announcement = GuideL10n.format(
            "guide_step_announcement",
            fallback: "Passo %lld di %lld: %@",
            Int64(next.number),
            Int64(next.total),
            title
        )
        UIAccessibility.post(notification: .announcement, argument: announcement)
    }

    private static func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    @ViewBuilder
    private func quadrantBlockers(around hole: CGRect, in size: CGSize) -> some View {
        // Top
        if hole.minY > 0 {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: size.width, height: hole.minY)
                .position(x: size.width / 2, y: hole.minY / 2)
                .onTapGesture { Self.dismissKeyboard() }
        }
        // Bottom
        if size.height - hole.maxY > 0 {
            let h = size.height - hole.maxY
            Color.clear
                .contentShape(Rectangle())
                .frame(width: size.width, height: h)
                .position(x: size.width / 2, y: hole.maxY + h / 2)
                .onTapGesture { Self.dismissKeyboard() }
        }
        // Left
        if hole.minX > 0 {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: hole.minX, height: hole.height)
                .position(x: hole.minX / 2, y: hole.midY)
                .onTapGesture { Self.dismissKeyboard() }
        }
        // Right
        if size.width - hole.maxX > 0 {
            let w = size.width - hole.maxX
            Color.clear
                .contentShape(Rectangle())
                .frame(width: w, height: hole.height)
                .position(x: hole.maxX + w / 2, y: hole.midY)
                .onTapGesture { Self.dismissKeyboard() }
        }
    }

    private enum ArrowEdge {
        case top
        case bottom
        case none
    }

    private struct BubblePlacementResult {
        let centerX: CGFloat
        let centerY: CGFloat
        let arrowEdge: ArrowEdge
        let arrowOffsetX: CGFloat
        let maxHeight: CGFloat
    }

    private func computeBubblePlacement(hole: CGRect, preferred: GuideBubblePlacement, in size: CGSize) -> BubblePlacementResult {
        let topLimit: CGFloat = 10
        // Sul root, tieni sempre la bolla sopra la FloatingTabBar (~92pt)
        let bottomLimit: CGFloat = size.height - (host == .root ? 96 : 16)
        let gap: CGFloat = 16
        let availableTotal = max(140, bottomLimit - topLimit)
        let estHeight = min(max(bubbleSize.height, 140), availableTotal)

        let spaceBelow = bottomLimit - (hole.maxY + gap)
        let spaceAbove = (hole.minY - gap) - topLimit

        let placeBelow: Bool
        switch preferred {
        case .below:
            placeBelow = spaceBelow >= estHeight || spaceBelow >= spaceAbove
        case .above:
            placeBelow = !(spaceAbove >= estHeight || spaceAbove >= spaceBelow)
        case .auto:
            placeBelow = spaceBelow >= spaceAbove
        }

        let centerX = size.width / 2
        let bubbleLeft = centerX - bubbleWidth / 2
        let rawArrowX = hole.midX - bubbleLeft
        let clampedArrowX = min(max(rawArrowX, 28), bubbleWidth - 28)

        let minScrollableBubble: CGFloat = 150
        if placeBelow && spaceBelow >= minScrollableBubble {
            let h = min(estHeight, spaceBelow)
            let y = hole.maxY + gap + h / 2
            return BubblePlacementResult(
                centerX: centerX,
                centerY: y,
                arrowEdge: .top,
                arrowOffsetX: clampedArrowX,
                maxHeight: spaceBelow
            )
        } else if !placeBelow && spaceAbove >= minScrollableBubble {
            let h = min(estHeight, spaceAbove)
            let y = hole.minY - gap - h / 2
            return BubblePlacementResult(
                centerX: centerX,
                centerY: y,
                arrowEdge: .bottom,
                arrowOffsetX: clampedArrowX,
                maxHeight: spaceAbove
            )
        } else {
            // Spazio ridotto (es. testo AX-XL): clamp sicuro dentro [topLimit, bottomLimit] così la bolla non viene MAI tagliata.
            let idealY = placeBelow
                ? min(bottomLimit - estHeight / 2, hole.maxY + gap + estHeight / 2)
                : max(topLimit + estHeight / 2, hole.minY - gap - estHeight / 2)
            let clampedY = min(max(idealY, topLimit + estHeight / 2), bottomLimit - estHeight / 2)
            let edge: ArrowEdge = {
                if clampedY - estHeight / 2 >= hole.maxY + 4 { return .top }
                if clampedY + estHeight / 2 <= hole.minY - 4 { return .bottom }
                return .none
            }()
            return BubblePlacementResult(
                centerX: centerX,
                centerY: clampedY,
                arrowEdge: edge,
                arrowOffsetX: clampedArrowX,
                maxHeight: availableTotal
            )
        }
    }

    @ViewBuilder
    private func bubbleView(_ shown: ShownStep, arrowEdge: ArrowEdge, arrowOffsetX: CGFloat, maxHeight: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            // Freccia triangolare/romboidale centrata sull'elemento
            if arrowEdge == .top {
                RoundedRectangle(cornerRadius: 3)
                    .fill(DS.surface)
                    .frame(width: 14, height: 14)
                    .rotationEffect(.degrees(45))
                    .offset(x: arrowOffsetX - 7, y: -6)
                    .accessibilityHidden(true)
            } else if arrowEdge == .bottom {
                RoundedRectangle(cornerRadius: 3)
                    .fill(DS.surface)
                    .frame(width: 14, height: 14)
                    .rotationEffect(.degrees(45))
                    .offset(x: arrowOffsetX - 7, y: bubbleSize.height - 8)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(GuideL10n.string(shown.step.chapter.shortLabelKey, fallback: shown.step.chapter.shortLabelFallback))
                    .font(.system(size: 11.5, weight: .bold))
                    .tracking(0.4)
                    .textCase(.uppercase)
                    .foregroundStyle(DS.accent)
                    .fixedSize(horizontal: false, vertical: true)

                Text(GuideL10n.string(shown.step.titleKey, fallback: shown.step.titleFallback))
                    .font(DS.Typo.sectionTitle)
                    .foregroundStyle(DS.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)

                Text(GuideL10n.string(shown.step.bodyKey, fallback: shown.step.bodyFallback))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)

                if let gestureKey = shown.step.gestureKey, let gestureFallback = shown.step.gestureFallback {
                    HStack(spacing: 7) {
                        Image(systemName: "hand.point.up.left.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text(GuideL10n.string(gestureKey, fallback: gestureFallback))
                            .font(DS.Typo.caption.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 10)
                }

                // Footer: puntini + Salta + Avanti/Fine
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        progressDots(shown)
                        Spacer(minLength: 8)
                        actionButtons(shown)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        progressDots(shown)
                        HStack {
                            Spacer()
                            actionButtons(shown)
                        }
                    }
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(DS.fog.opacity(0.7), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.28), radius: 20, y: 8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide_tour_bubble_\(shown.step.id)")
    }

    private func progressDots(_ shown: ShownStep) -> some View {
        let totalSteps = shown.total
        let stepNumber = shown.number
        return HStack(spacing: 4) {
            ForEach(1...totalSteps, id: \.self) { idx in
                Capsule()
                    .fill(idx == stepNumber ? DS.ink : DS.fog)
                    .frame(width: idx == stepNumber ? 16 : 6, height: 6)
            }
        }
        .accessibilityLabel(
            GuideL10n.format("guide_step_progress_a11y", fallback: "Passo %lld di %lld", Int64(stepNumber), Int64(totalSteps))
        )
    }

    private func actionButtons(_ shown: ShownStep) -> some View {
        HStack(spacing: 8) {
            if shown.canGoBack, let onBack {
                Button {
                    haptic(.soft)
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(GuideL10n.string("guide_back", fallback: "Indietro"))
                .accessibilityIdentifier("guide_tour_back")
            }
            Button {
                haptic(.soft)
                onSkip()
            } label: {
                Text(GuideL10n.string("guide_skip", fallback: "Salta"))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.smoke)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("guide_tour_skip")

            Button {
                haptic(.soft)
                onNext()
            } label: {
                Text(shown.isLast
                     ? GuideL10n.string("guide_finish", fallback: "Fine")
                     : GuideL10n.string("guide_next", fallback: "Avanti"))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.paper)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 40)
                    .background(DS.ink, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(shown.isLast ? "guide_tour_finish" : "guide_tour_next")
        }
    }
}

private struct SpotlightVeilShape: Shape {
    var hole: CGRect
    var cornerRadius: CGFloat

    var animatableData: AnimatablePair<CGRect.AnimatableData, CGFloat> {
        get { AnimatablePair(hole.animatableData, cornerRadius) }
        set { hole.animatableData = newValue.first; cornerRadius = newValue.second }
    }

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        // Esteso ben oltre i bordi per coprire notch/status bar e home indicator senza sfalsare le coordinate
        path.addRect(rect.insetBy(dx: -200, dy: -200))
        path.addRoundedRect(in: hole, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        return path
    }
}

// MARK: - Chapter Picker Bottom Sheet (Giro1.png panel 1)

private struct GuideChapterPickerOverlay: View {
    let completedChapters: Set<GuideChapterID>
    let onSelect: (GuideChapterID) -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(lightHex: 0x121614, darkHex: 0x050706).opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 0) {
                Capsule()
                    .fill(DS.fog)
                    .frame(width: 40, height: 5)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .padding(.bottom, 12)

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(GuideL10n.string("guide_tour_title", fallback: "Giro guidato"))
                            .font(DS.Typo.wordmark)
                            .tracking(-0.4)
                            .foregroundStyle(DS.ink)
                        Text(GuideL10n.string("guide_tour_picker_subtitle", fallback: "Usa dati di esempio: non tocca i tuoi. Scegli da dove partire."))
                            .font(DS.Typo.secondary)
                            .foregroundStyle(DS.smoke)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button {
                        haptic(.soft)
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DS.smoke)
                            .frame(width: 36, height: 36)
                            .background(DS.fog.opacity(0.6), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(GuideL10n.string("Chiudi", fallback: "Chiudi"))
                    .accessibilityIdentifier("guide_chapter_picker_close")
                }

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(GuideChapterID.allCases) { chapter in
                            chapterRow(chapter)
                        }
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 420)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
            .background(
                UnevenRoundedRectangle(
                    topLeadingRadius: 30,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 30
                )
                .fill(DS.paper)
                .ignoresSafeArea(edges: .bottom)
            )
            .shadow(color: Color.black.opacity(0.25), radius: 24, y: -6)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide_chapter_picker")
    }

    private func chapterRow(_ chapter: GuideChapterID) -> some View {
        let stepsCount = GuideCatalog.steps(for: chapter).count
        let isDone = completedChapters.contains(chapter)
        let isRec = chapter.isRecommended && !isDone

        return Button {
            haptic(.soft)
            onSelect(chapter)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isDone ? DS.accent : (isRec ? DS.accent : DS.accentSoft))
                        .frame(width: 30, height: 30)
                    if isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(DS.onAccent)
                    } else {
                        Text("\(chapter.number)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(isRec ? DS.onAccent : DS.accent)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(GuideL10n.string(chapter.titleKey, fallback: chapter.titleFallback))
                            .font(DS.Typo.rowName.weight(.bold))
                            .foregroundStyle(DS.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if isRec {
                            Text(GuideL10n.string("guide_recommended_badge", fallback: "CONSIGLIATO"))
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(DS.accent)
                                .fixedSize()
                        }
                    }
                    let subtitle = chapter == .basics
                        ? GuideL10n.format("guide_chapter_steps_1min", fallback: "%lld tappe · 1 minuto", Int64(stepsCount))
                        : GuideL10n.format("guide_chapter_steps_count", fallback: "%lld tappe", Int64(stepsCount))
                    Text(subtitle)
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.smoke)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isRec ? DS.accent : DS.divider, lineWidth: isRec ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("guide_chapter_\(chapter.rawValue)")
    }
}

// MARK: - Chapter Done Modal (Giro2.png panel 1)

private struct GuideChapterDoneOverlay: View {
    let chapter: GuideChapterID
    let onNextChapter: (() -> Void)?
    let onReturnToUserData: () -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(DS.accentSoft)
                        .frame(width: 54, height: 54)
                    Image(systemName: "checkmark")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(DS.accent)
                }
                .accessibilityHidden(true)

                Text(GuideL10n.string(chapter.doneTitleKey, fallback: chapter.doneTitleFallback))
                    .font(DS.Typo.wordmark)
                    .foregroundStyle(DS.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                Text(GuideL10n.string(chapter.doneBodyKey, fallback: chapter.doneBodyFallback))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                VStack(spacing: 10) {
                    if let next = chapter.nextChapter, let onNextChapter {
                        Button {
                            haptic(.soft)
                            onNextChapter()
                        } label: {
                            Text(GuideL10n.format(
                                "guide_next_chapter_cta",
                                fallback: "Prossimo: %@",
                                GuideL10n.string(next.titleKey, fallback: next.titleFallback)
                            ))
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.paper)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DS.ink, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guide_done_nextChapter")
                    }

                    Button {
                        haptic(.soft)
                        onReturnToUserData()
                    } label: {
                        Text(GuideL10n.string("guide_return_to_data", fallback: "Torna ai tuoi dati"))
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(DS.fog, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_done_returnData")
                }
                .padding(.top, 20)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 26)
            .frame(maxWidth: 340)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(DS.fog.opacity(0.6), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.3), radius: 24, y: 10)
            .padding(.horizontal, 24)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide_chapter_done_\(chapter.rawValue)")
    }
}

// MARK: - Live Numbered Pin Map Overlay (Mappe1..5.png)

private struct GuideMapOverlayLayer: View {
    let map: GuideMapDefinition
    let host: GuideTourHost
    let anchors: [GuideAnchorID: GuideAnchorRecord]
    let proxy: GeometryProxy
    @Binding var highlightedPin: Int?
    let onSwitchSibling: (() -> Void)?
    let onClose: () -> Void

    @State private var legendCollapsed: Bool = false
    @State private var legendHeight: CGFloat = 250
    /// Elementi presenti sullo schermo vero: solo i loro pallini compaiono, numerati di seguito.
    @State private var presentAnchors: Set<GuideAnchorID>? = nil

    private var pins: [GuideMapPin] {
        guard let presentAnchors else { return [] }
        return map.pins.filter { presentAnchors.contains($0.anchor) }.enumerated().map { index, pin in
            GuideMapPin(number: index + 1, anchor: pin.anchor, placement: pin.placement, titleKey: pin.titleKey, titleFallback: pin.titleFallback, bodyKey: pin.bodyKey, bodyFallback: pin.bodyFallback)
        }
    }

    private func collectPresentAnchors() async {
        presentAnchors = nil
        // Impostazioni: righe fisse, anche quelle non ancora scorse in vista.
        if host == .settingsSheet {
            presentAnchors = Set(map.pins.map(\.anchor))
            return
        }
        // I pallini escono appena la schermata è ferma (tre letture uguali), non dopo un'attesa fissa.
        // Si aspetta lo scorrimento solo se il suo bersaglio non è già tutto in vista.
        let wanted = Set(map.pins.map(\.anchor))
        var last: [GuideAnchorID: CGRect] = [:]
        var stable = 0
        for sample in 0..<20 {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            let now = GuideAnchorRegistry.shared.records
                .filter { wanted.contains($0.key) && $0.value.globalRect.width > 1 && $0.value.globalRect.height > 1 }
                .mapValues(\.globalRect)
            stable = !now.isEmpty && now == last ? stable + 1 : 0
            last = now
            let inPlace = map.scrollTarget.map { target in
                now[target].map { $0.minY >= 0 && $0.maxY <= proxy.size.height } ?? false
            } ?? true
            if stable >= 2 && (inPlace || sample >= 11) { break }
        }
        presentAnchors = Set(last.keys)
    }

    var body: some View {
        let size = proxy.size
        // Stessa logica di «Primi passi»: aperta sopra la tab bar a bordo (12), chiusa in pillola alta 58
        // a sinistra del «+» (senza «+» in Statistiche: da bordo a bordo). In Impostazioni sempre da bordo a bordo.
        let isRoot = host == .root
        let legendBottomPad: CGFloat = isRoot ? TabBarMetrics.reservedHeight + 4 : 12
        let legendLeading: CGFloat = (isRoot && legendCollapsed) ? 22 : 12
        let legendTrailing: CGFloat = (isRoot && legendCollapsed) ? TabBarMetrics.margin : 12
        let legendTopY = size.height - legendBottomPad - legendHeight
        ZStack(alignment: .bottom) {
            // Pallini numerati ancorati alle posizioni REALI delle view (solo sopra la legenda)
            ZStack(alignment: .topLeading) {
                ForEach(pins) { pin in
                    if let pos = pinPosition(for: pin, in: size, maxY: legendTopY - 14) {
                        let isHighlighted = highlightedPin == pin.number
                        Button {
                            haptic(.soft)
                            highlightedPin = (highlightedPin == pin.number) ? nil : pin.number
                            if legendCollapsed { legendCollapsed = false }
                        } label: {
                            Text("\(pin.number)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(DS.onAccent)
                                .frame(width: isHighlighted ? 30 : 24, height: isHighlighted ? 30 : 24)
                                .background(DS.accent, in: Circle())
                                .overlay(Circle().strokeBorder(DS.surface, lineWidth: 2.5))
                                .shadow(color: Color.black.opacity(0.32), radius: 5, y: 2)
                        }
                        .buttonStyle(.plain)
                        .modifier(PinFromElement(index: pin.number - 1, travel: travel(of: pin, to: pos)))
                        .position(pos)
                        .accessibilityLabel(
                            "\(pin.number). \(GuideL10n.string(pin.titleKey, fallback: pin.titleFallback)): \(GuideL10n.string(pin.bodyKey, fallback: pin.bodyFallback))"
                        )
                        .accessibilityIdentifier("guide_map_pin_\(pin.number)")
                    }
                }
            }
            .frame(width: size.width, height: size.height)

            // Scheda legenda collassabile in basso
            legendCard(maxHeight: size.height * 0.37)
                .onGeometryChange(for: CGFloat.self) { geo in
                    geo.size.height
                } action: { newHeight in
                    if abs(newHeight - legendHeight) > 1 {
                        legendHeight = newHeight
                    }
                }
                .padding(.leading, legendLeading)
                .padding(.trailing, legendTrailing)
                .padding(.bottom, legendBottomPad)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: legendCollapsed)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide_map_overlay_\(map.id.rawValue)")
        .task(id: map.id) { await collectPresentAnchors() }
    }

    /// Dal centro dell'elemento che spiega fino al posto del pallino.
    private func travel(of pin: GuideMapPin, to pos: CGPoint) -> CGSize {
        guard let entry = anchors[pin.anchor] else { return .zero }
        let host = proxy.frame(in: .global)
        return CGSize(width: entry.globalRect.midX - host.minX - pos.x,
                      height: entry.globalRect.midY - host.minY - pos.y)
    }

    private func pinPosition(for pin: GuideMapPin, in size: CGSize, maxY: CGFloat) -> CGPoint? {
        guard let entry = anchors[pin.anchor] else { return nil }
        let hostGlobal = proxy.frame(in: .global)
        let rect = CGRect(
            x: entry.globalRect.minX - hostGlobal.minX,
            y: entry.globalRect.minY - hostGlobal.minY,
            width: entry.globalRect.width,
            height: entry.globalRect.height
        )
        guard rect.width > 1, rect.height > 1 else { return nil }

        // Barra e «+» stanno sotto la legenda, che non li copre.
        let belowLegend = pin.anchor == .tabBar || pin.anchor == .fabButton
        let maxY = belowLegend ? size.height : maxY
        // Nascondi pallini fuori viewport verticale o coperti dalla legenda
        guard rect.maxY > 0 && rect.minY < maxY else { return nil }

        let raw: CGPoint
        switch pin.placement {
        case .center:
            raw = CGPoint(x: rect.midX, y: rect.midY)
        case .topTrailing:
            raw = CGPoint(x: rect.maxX - 4, y: rect.minY + 4)
        case .trailingCenter:
            raw = CGPoint(x: rect.maxX - 10, y: rect.midY)
        case .leadingCenter:
            raw = CGPoint(x: rect.minX + 10, y: rect.midY)
        case .topLeading:
            raw = CGPoint(x: rect.minX + 8, y: rect.minY + 6)
        case .bottomTrailing:
            raw = CGPoint(x: rect.maxX - 8, y: rect.maxY - 6)
        case .edgeTopTrailing:
            raw = CGPoint(x: rect.maxX - 14, y: rect.minY - 3)
        }

        // Se il punto cade sotto il bordo superiore della legenda, non mostrarlo mezzo tagliato
        guard raw.y <= maxY else { return nil }

        // Clamp per tenere sempre il pallino interamente dentro lo schermo
        let x = min(max(raw.x, 18), size.width - 18)
        let y = min(max(raw.y, 18), maxY)
        return CGPoint(x: x, y: y)
    }

    private func legendCard(maxHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        legendCollapsed.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(GuideL10n.string(map.titleKey, fallback: map.titleFallback))
                            .font(DS.Typo.rowName.weight(.bold))
                            .foregroundStyle(DS.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Image(systemName: legendCollapsed ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DS.smoke)
                    }
                    .frame(minHeight: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("guide_map_toggle")

                Spacer(minLength: 4)

                if !legendCollapsed, let onSwitchSibling, let page = map.id.pageIndexInPair {
                    Button {
                        haptic(.soft)
                        onSwitchSibling()
                    } label: {
                        Text("\(page)/2 · \(page == 1 ? "→" : "←")")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.accent)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(DS.accentSoft, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_map_switchPage")
                }

                Button {
                    haptic(.soft)
                    onClose()
                } label: {
                    Text(GuideL10n.string("Chiudi", fallback: "Chiudi"))
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.paper)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(DS.ink, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("guide_map_close")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if !legendCollapsed {
                ThinDivider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(pins) { pin in
                            let isHighlighted = highlightedPin == pin.number
                            Button {
                                haptic(.soft)
                                highlightedPin = isHighlighted ? nil : pin.number
                                GuideStore.shared.requestScroll(to: pin.anchor)
                            } label: {
                                HStack(alignment: .top, spacing: 11) {
                                    Text("\(pin.number)")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundStyle(DS.onAccent)
                                        .frame(width: 24, height: 24)
                                        .background(DS.accent, in: Circle())
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(GuideL10n.string(pin.titleKey, fallback: pin.titleFallback))
                                            .font(DS.Typo.secondary.weight(.bold))
                                            .foregroundStyle(DS.ink)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text(GuideL10n.string(pin.bodyKey, fallback: pin.bodyFallback))
                                            .font(DS.Typo.caption)
                                            .foregroundStyle(DS.smoke)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 7)
                                .background(isHighlighted ? DS.accentSoft.opacity(0.5) : Color.clear)
                            }
                            .buttonStyle(.plain)

                            if pin.number < pins.count {
                                ThinDivider().padding(.leading, 51)
                            }
                        }

                        if let noteKey = map.noteKey, let noteFallback = map.noteFallback {
                            Text(GuideL10n.string(noteKey, fallback: noteFallback))
                                .font(DS.Typo.caption)
                                .foregroundStyle(DS.smoke)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: max(120, maxHeight - 60))
            }
        }
        .frame(height: legendCollapsed ? 58 : nil)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.fog, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.18), radius: 18, y: 4)
    }
}

/// I punti del «?» nascono uno dopo l'altro, ciascuno dal proprio elemento.
private struct PinFromElement: ViewModifier {
    let index: Int
    let travel: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = Motion.isOff

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown ? 1 : 0.3)
            .offset(shown ? .zero : travel)
            .opacity(shown ? 1 : 0)
            .onAppear {
                guard !shown else { return }
                if reduceMotion { shown = true; return }
                withAnimation(.smooth(duration: 0.34).delay(Double(min(index, 8)) * 0.045)) { shown = true }
            }
    }
}
