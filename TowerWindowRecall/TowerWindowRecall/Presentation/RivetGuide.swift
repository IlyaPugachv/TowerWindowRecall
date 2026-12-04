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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let activeTip = scenePhase == .active ? spotlight.tip : nil
        let screen = content
            .environment(spotlight)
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
        .background(Palette.navy, in: RoundedRectangle(cornerRadius: 19))
        .overlay {
            RoundedRectangle(cornerRadius: 19).strokeBorder(Palette.gold, lineWidth: 2)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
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
                Text("Rivet").font(.caption.bold()).foregroundStyle(Palette.gold)
                Text(message)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityFocused($readsMessage)
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button(action: onSkip) {
                Text("Skip tour")
                    .foregroundStyle(Palette.cream)
                    .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityHint("Turns off all remaining Rivet tips")
            Spacer(minLength: 0)
            Button(action: onContinue) {
                Text("Continue")
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .foregroundStyle(Palette.navy).background(Palette.gold, in: Capsule())
            }
            .accessibilityHint("Closes this tip")
            .accessibilityIdentifier("rivet.continue")
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold))
        .buttonStyle(.plain)
    }
}
