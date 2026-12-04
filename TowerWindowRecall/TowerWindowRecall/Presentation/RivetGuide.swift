import Observation
import SwiftUI

private struct RivetTarget {
    let bounds: Anchor<CGRect>
    let silhouette: AnyView
    var clip: Anchor<CGRect>?
}

private struct RivetTargets: PreferenceKey {
    static var defaultValue: [RivetStep: RivetTarget] { [:] }

    static func reduce(value: inout [RivetStep: RivetTarget],
                       nextValue: () -> [RivetStep: RivetTarget]) {
        value.merge(nextValue()) { _, latest in latest }
    }
}

private struct RivetPulse: Equatable {
    let step: RivetStep?
    let scale: CGFloat
    let brightness: Double

    static let resting = Self(step: nil, scale: 1, brightness: 0)
}

private extension EnvironmentValues {
    @Entry var rivetPulse = RivetPulse.resting
    @Entry var rivetHintsEnabled = true
}

/// Rivet shares the round HUD's instruction slot, so a change of advice never covers a window.
struct RivetRoundCue: View {
    let session: GameSession
    @Environment(\.rivetHintsEnabled) private var hintsEnabled

    var body: some View {
        HStack(spacing: 6) {
            if hintsEnabled { RivetPortrait(size: 26) }
            Text(message)
                .font(.yardBody(.caption))
                .foregroundStyle(Palette.cream)
                .fixedSize(horizontal: false, vertical: true)
        }
        .allowsHitTesting(false)
    }

    private var message: String {
        let pattern = session.pattern
        switch session.phase {
        case .ready, .preparing:
            if !hintsEnabled { return pattern.rule.instruction }
            switch pattern.rule {
            case .recall: return "Scan one floor at a time."
            case .sequence: return "A window can flash more than once."
            case .focus: return "Track gold circles. Ignore blue diamonds."
            }
        case .studying:
            if pattern.guided {
                if pattern.rule != .sequence { return "Tap Hide Pattern when you’re ready." }
                return session.studyStep + 1 == pattern.signalCount
                    ? "Last signal. Tap Start Recall when ready."
                    : "Tap Next Signal at your own pace."
            }
            switch pattern.rule {
            case .recall: return "Remember each golden window."
            case .sequence: return "Follow the lights in order."
            case .focus: return "Gold circles count. Ignore blue diamonds."
            }
        case .recalling:
            if pattern.rule == .sequence {
                return session.sequenceFull ? "Sequence full. Undo to change." : "Tap the windows in the same order."
            }
            if hintsEnabled, session.selectedCount == pattern.signalCount { return "Ready? Tap Check to place your answer." }
            return pattern.rule == .focus ? "Mark only the gold-circle windows." : "Light the windows you remember."
        default:
            return "Your answer is being saved."
        }
    }
}

struct RivetResultCue: View {
    let result: AttemptResult
    @Environment(\.rivetHintsEnabled) private var hintsEnabled

    var body: some View {
        if hintsEnabled {
            HStack(alignment: .center, spacing: 9) {
                RivetPortrait(size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rivet").font(.yardDisplay(.subheadline)).foregroundStyle(Palette.gold)
                    Text(message).font(.yardBody(.footnote)).foregroundStyle(Palette.cream)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .allowsHitTesting(false)
        }
    }

    private var message: String {
        if !result.success {
            if result.rule == .sequence,
               let index = zip(result.pattern.sequence, result.answer.sequence).enumerated().first(where: { $0.element.0 != $0.element.1 })?.offset {
                return "In Review, look at step \(index + 1) to see where the order changed."
            }
            if result.extraCells.isEmpty { return "Open Review to find the windows you missed." }
            return "Compare your marks with the original windows in Review."
        }
        switch result.mode {
        case .campaign:
            if result.levelID == "L30" { return "Open the skyline to see your completed tower." }
            return result.starsAwarded < 3 ? "Replay with full stability to earn three stars." : "The next floor is ready on your map."
        case .daily: return "You can revisit today’s blueprint in History."
        case .practice: return "Try another pattern with the same settings."
        case .endless: return "Continue to build from floor \(result.height + 1)."
        }
    }
}

private struct RivetPortrait: View {
    let size: CGFloat
    var body: some View {
        Image(decorative: "wr_rivet")
            .resizable().scaledToFit().frame(width: size, height: size)
    }
}

private struct RivetEmphasis: ViewModifier {
    let step: RivetStep
    let isSilhouette: Bool
    @Environment(\.rivetPulse) private var pulse
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let active = pulse.step == step
        content
            .brightness(active && !isSilhouette ? pulse.brightness : 0)
            .scaleEffect(active ? pulse.scale : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: active)
    }
}

extension View {
    @ViewBuilder func rivetTarget<S: View>(_ step: RivetStep?, @ViewBuilder silhouette: () -> S) -> some View {
        if let step {
            let stencil = AnyView(silhouette())
            modifier(RivetEmphasis(step: step, isSilhouette: false))
                .background {
                    // Measure the resting layout, independently of the visual pulse.
                    Color.clear.anchorPreference(key: RivetTargets.self, value: .bounds) {
                        [step: RivetTarget(bounds: $0, silhouette: stencil)]
                    }
                    .allowsHitTesting(false).accessibilityHidden(true)
                }
        } else {
            self
        }
    }

    func rivetClipsTargets() -> some View {
        transformAnchorPreference(key: RivetTargets.self, value: .bounds) { targets, clip in
            targets = targets.mapValues { target in
                var clipped = target
                clipped.clip = clip
                return clipped
            }
        }
    }

    func rivetTour(step: RivetStep?, app: GameAppModel, message: String) -> some View {
        modifier(RivetTour(step: step, app: app, message: message))
    }

    /// The app window owns the scrim so navigation and safe-area edges share one shade.
    func rivetTourHost(app: GameAppModel) -> some View {
        modifier(RivetHost(app: app))
    }
}

private struct RivetPlacement: Equatable {
    let message: String
    let bounds: CGRect
    let clip: CGRect
    let viewport: CGRect
}

@MainActor @Observable
private final class RivetSpotlight {
    struct Tip {
        let owner: UUID
        let step: RivetStep
        var placement: RivetPlacement
        var silhouette: AnyView
        let startedAt: Date
    }

    var tip: Tip?

    func clear(owner: UUID) {
        if tip?.owner == owner { tip = nil }
    }
}

private struct RivetTour: ViewModifier {
    let step: RivetStep?
    let app: GameAppModel
    let message: String
    @Environment(RivetSpotlight.self) private var spotlight
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(RivetTargets.self) { targets in
            GeometryReader { proxy in
                if scenePhase == .active, let step, app.shouldPresentRivetStep(step), let target = targets[step] {
                    let viewport = proxy.frame(in: .global)
                    let bounds = proxy[target.bounds].offsetBy(dx: viewport.minX, dy: viewport.minY)
                    let clip = target.clip.map { proxy[$0].offsetBy(dx: viewport.minX, dy: viewport.minY) } ?? viewport
                    let placement = RivetPlacement(message: message, bounds: bounds,
                                                   clip: clip.intersection(viewport), viewport: viewport)
                    RivetReporter(spotlight: spotlight, step: step, placement: placement, silhouette: target.silhouette)
                        .id(step)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Resolves anchors inside their own navigation/scroll hierarchy before handing off to the window.
private struct RivetReporter: View {
    let spotlight: RivetSpotlight
    let step: RivetStep
    let placement: RivetPlacement
    let silhouette: AnyView
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var owner = UUID()
    @State private var ready = false

    private var visiblePlacement: RivetPlacement? {
        let visible = placement.bounds.intersection(placement.clip)
        return ready && visible.width >= 24 && visible.height >= 20 ? placement : nil
    }

    var body: some View {
        Color.clear
            .task {
                do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
                guard !Task.isCancelled else { return }
                ready = true
            }
            .onChange(of: visiblePlacement, initial: true) { _, visible in
                guard let visible else {
                    spotlight.clear(owner: owner)
                    return
                }
                if var tip = spotlight.tip, tip.owner == owner {
                    tip.placement = visible
                    tip.silhouette = silhouette
                    spotlight.tip = tip
                } else {
                    let tip = RivetSpotlight.Tip(owner: owner, step: step, placement: visible,
                                                 silhouette: silhouette, startedAt: .now)
                    withAnimation(.easeOut(duration: reduceMotion ? 0.15 : 0.32)) { spotlight.tip = tip }
                }
            }
            .onDisappear {
                ready = false
                spotlight.clear(owner: owner)
            }
    }
}

private struct RivetHost: ViewModifier {
    let app: GameAppModel
    @State private var spotlight = RivetSpotlight()
    @State private var lastHapticStep: RivetStep?
    @Environment(\.isYardAlertPresented) private var isYardAlertPresented
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let activeTip = scenePhase == .active && !isYardAlertPresented ? spotlight.tip : nil
        let screen = content
            .environment(spotlight)
            .environment(\.rivetHintsEnabled, app.archive.settings.rivetHints)
            .overlay {
                if let tip = activeTip {
                    GeometryReader { window in
                        overlay(tip, in: window.frame(in: .global))
                    }
                    .ignoresSafeArea(.container, edges: .all)
                    .transition(.opacity)
                }
            }
        // A single clock gives the real control and its cutout the very same scale.
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: activeTip == nil || reduceMotion)) { frame in
            screen.environment(\.rivetPulse, pulse(for: activeTip, at: frame.date))
        }
        .onChange(of: spotlight.tip?.owner) { _, owner in
            guard owner != nil, let tip = spotlight.tip, tip.step != lastHapticStep,
                  scenePhase == .active, !isYardAlertPresented else { return }
            lastHapticStep = tip.step
            AudioFeedback.shared.haptic(.alert)
        }
    }

    private func pulse(for tip: RivetSpotlight.Tip?, at date: Date) -> RivetPulse {
        guard let tip else { return .resting }
        if reduceMotion { return RivetPulse(step: tip.step, scale: 1, brightness: 0.055) }
        let elapsed = max(0, date.timeIntervalSince(tip.startedAt))
        let cycle = (1 - cos(elapsed * 2 * .pi / 1.6)) / 2
        let growth: CGFloat = tip.step == .recall ? 0.035 : 0.06
        return RivetPulse(step: tip.step, scale: 1 + growth * CGFloat(cycle),
                          brightness: 0.025 + 0.055 * cycle)
    }

    private func overlay(_ tip: RivetSpotlight.Tip, in window: CGRect) -> some View {
        let local = { (rect: CGRect) in rect.offsetBy(dx: -window.minX, dy: -window.minY) }
        let bounds = local(tip.placement.bounds)
        let clip = local(tip.placement.clip)
        let viewport = local(tip.placement.viewport.intersection(window))
        let target = bounds.intersection(clip)
        let inset: CGFloat = 12
        let above = target.minY - viewport.minY
        let below = viewport.maxY - target.maxY
        let placeAbove = above >= below
        let maxRoom = max(1, viewport.height - 2 * inset)
        let minRoom: CGFloat = typeSize.isAccessibilitySize ? 260 : 154
        let room = min(maxRoom, max(minRoom, max(above, below) - 2 * inset))
        let width = min(366, max(1, viewport.width - 2 * inset))
        let centerX = min(max(target.midX, viewport.minX + inset + width / 2), viewport.maxX - inset - width / 2)
        let centerY = placeAbove
            ? max(viewport.minY + inset + room / 2, target.minY - inset - room / 2)
            : min(viewport.maxY - inset - room / 2, target.maxY + inset + room / 2)

        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.62)
                // Subtract only the painted pixels. Transparent corners retain the full shade.
                tip.silhouette
                    .frame(width: bounds.width, height: bounds.height)
                    .modifier(RivetEmphasis(step: tip.step, isSilhouette: true))
                    .position(x: bounds.midX - clip.minX, y: bounds.midY - clip.minY)
                    .frame(width: clip.width, height: clip.height)
                    .clipped()
                    .position(x: clip.midX, y: clip.midY)
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
            .allowsHitTesting(false).accessibilityHidden(true)

            RivetCard(message: tip.placement.message, onSkip: { dismiss(tip, skipTour: true) },
                      onContinue: { dismiss(tip, skipTour: false) })
                .frame(width: width)
                .frame(height: room, alignment: placeAbove ? .bottom : .top)
                .position(x: centerX, y: centerY)
                .transition(reduceMotion ? .opacity : .offset(y: placeAbove ? 10 : -10).combined(with: .opacity))
        }
        .frame(width: window.width, height: window.height)
    }

    private func dismiss(_ tip: RivetSpotlight.Tip, skipTour: Bool) {
        guard spotlight.tip?.owner == tip.owner else { return }
        withAnimation(.easeOut(duration: reduceMotion ? 0.12 : 0.23)) {
            spotlight.clear(owner: tip.owner)
        }
        if skipTour { app.skipRivetTour() } else { app.finishRivetStep(tip.step) }
    }
}

private struct RivetCard: View {
    let message: String
    let onSkip: () -> Void
    let onContinue: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var readsMessage: Bool
    @State private var arrived = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .vertical) {
                introduction.fixedSize(horizontal: false, vertical: true)
                ScrollView { introduction }.scrollBounceBehavior(.basedOnSize)
            }
            actions.fixedSize(horizontal: false, vertical: true).layoutPriority(1)
        }
        .padding(12)
        .arcadePanel()
        .shadow(color: Palette.navy.opacity(0.26), radius: 8, y: 4)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.7)) { arrived = true }
            readsMessage = true
        }
    }

    private var introduction: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(decorative: "wr_rivet")
                .resizable().scaledToFit().frame(width: 56, height: 56)
                .rotationEffect(.degrees(reduceMotion || arrived ? 0 : -10), anchor: .bottom)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Rivet").font(.yardDisplay(.headline)).foregroundStyle(Palette.cream)
                Text(message)
                    .font(.yardBody(.subheadline))
                    .foregroundStyle(Palette.cream)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityFocused($readsMessage)
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                AudioFeedback.shared.buttonTap()
                onSkip()
            } label: {
                Text("Skip tour")
                    .foregroundStyle(Palette.cream)
                    .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityHint("Skips the remaining tour cards")
            Spacer(minLength: 0)
            Button {
                AudioFeedback.shared.buttonTap()
                onContinue()
            } label: {
                Text("Continue")
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ConstructionButtonStyle(secondary: false, rivetStep: nil))
            .accessibilityHint("Closes this tip")
            .accessibilityIdentifier("rivet.continue")
        }
        .font(.yardBody(.subheadline).weight(.semibold))
        .buttonStyle(.plain)
    }
}
