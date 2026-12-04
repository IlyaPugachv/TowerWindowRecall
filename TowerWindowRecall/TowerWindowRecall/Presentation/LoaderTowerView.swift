import SwiftUI

/// A looping construction scene driven independently of resource loading.
struct LoaderTowerView: View {
    static let designSize = CGSize(width: 320, height: 306)

    let animate: Bool
    @State private var startedAt = Date()

    private let anchor = CGPoint(x: 160, y: 61)
    private let floorSize = CGSize(width: 175, height: 60)
    private let floorCount = 3
    private let dropDuration = 0.73
    private let holdDuration = 0.69
    private let touchdown = 0.68

    var body: some View {
        GeometryReader { geometry in
            let fit = min(1.18, min(geometry.size.width / Self.designSize.width, geometry.size.height / Self.designSize.height))
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { frame in
                let cycleDuration = Double(floorCount) * dropDuration + holdDuration
                let time = max(0, frame.date.timeIntervalSince(startedAt)).truncatingRemainder(dividingBy: cycleDuration)
                let stillTime = Double(floorCount) * dropDuration
                scene(at: animate ? time : stillTime)
                    .frame(width: Self.designSize.width, height: Self.designSize.height)
                    .scaleEffect(fit)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .onChange(of: animate) { _, isAnimating in
            if isAnimating { startedAt = Date() }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func scene(at time: Double) -> some View {
        let constructionDuration = Double(floorCount) * dropDuration
        let index = min(floorCount - 1, Int(time / dropDuration))
        let step = clamp((time - Double(index) * dropDuration) / dropDuration)
        let progress = clamp(step / touchdown)
        let landed = step >= touchdown
        let landedCount = index + (landed ? 1 : 0)
        let settle = clamp((step - touchdown) / (1 - touchdown))
        let holdProgress = clamp((time - constructionDuration) / holdDuration)
        let towerOpacity = 1 - ease(clamp((holdProgress - 0.5) * 2))
        let floorX = anchor.x + CGFloat(sin(progress * .pi * 2) * (1 - progress) * 10)
        let floorY = mix(liftY(index), landingY(index), by: progress * progress)
        let slingHeight = floorSize.height / 2 + 11
        let loadedHookY = floorY - slingHeight
        let nextLiftY = liftY((index + 1) % floorCount) - slingHeight
        let hook = CGPoint(x: floorX, y: mix(loadedHookY, max(anchor.y + 13, nextLiftY), by: ease(settle)))

        return ZStack(alignment: .topLeading) {
            Ellipse()
                .fill(Palette.navy.opacity(0.35))
                .frame(width: 225, height: 18)
                .blur(radius: 5)
                .position(x: anchor.x, y: 294)

            Ellipse()
                .fill(Palette.navy.opacity(0.30))
                .frame(width: 49, height: 11)
                .blur(radius: 3)
                .position(x: 52, y: 291)

            Image(decorative: "wr_loading_crane_mast")
                .resizable().scaledToFit().frame(width: 78, height: 234)
                .position(x: 52, y: 181)

            Image(decorative: "wr_foundation_platform")
                .resizable().scaledToFit().frame(width: 247, height: 114)
                .position(x: anchor.x, y: 251)

            ForEach(0..<landedCount, id: \.self) { floor in
                let bounce = floor == index ? CGFloat(sin(settle * .pi) * 0.07) : 0
                floorTile
                    .scaleEffect(x: 1 + bounce * 0.4, y: 1 - bounce, anchor: .bottom)
                    .position(x: anchor.x, y: landingY(floor))
                    .opacity(towerOpacity)
            }

            Image(decorative: "wr_crane_jib")
                .resizable().scaledToFit().frame(width: 389, height: 105)
                .position(x: 133, y: 45)

            Path { rope in
                rope.move(to: anchor)
                rope.addLine(to: CGPoint(x: hook.x, y: hook.y - 7))
                if !landed {
                    let top = floorY - floorSize.height / 2 + 7
                    rope.move(to: CGPoint(x: hook.x, y: hook.y + 7))
                    rope.addLine(to: CGPoint(x: floorX - 49, y: top))
                    rope.move(to: CGPoint(x: hook.x, y: hook.y + 7))
                    rope.addLine(to: CGPoint(x: floorX + 49, y: top))
                }
            }
            .stroke(Palette.navy, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

            Image(decorative: "wr_crane_hook")
                .resizable().scaledToFit().frame(width: 20, height: 25)
                .position(hook)

            if !landed {
                floorTile
                    .rotationEffect(.degrees(sin(progress * .pi * 2) * (1 - progress) * 5))
                    .position(x: floorX, y: floorY)
                    .opacity(ease(clamp(step / 0.12)))
            }

            if landed && settle < 0.95 {
                sparks(at: CGPoint(x: anchor.x, y: landingY(index) + floorSize.height / 2 - 4),
                       progress: settle)
            }
        }
    }

    private var floorTile: some View {
        Image(decorative: "wr_loader_floor")
            .resizable().scaledToFit()
            .frame(width: floorSize.width, height: floorSize.height)
    }

    private func sparks(at point: CGPoint, progress: Double) -> some View {
        let distance = CGFloat(ease(progress))
        return ForEach(0..<6, id: \.self) { index in
            let side: CGFloat = index < 3 ? -1 : 1
            let ray = CGFloat(index % 3)
            Image(systemName: "sparkle")
                .font(.system(size: 9 + ray * 3, weight: .semibold))
                .foregroundStyle(index.isMultiple(of: 2) ? Palette.cream : Palette.gold)
                .shadow(color: Palette.gold.opacity(0.65), radius: 4)
                .position(x: point.x + side * (60 + ray * 7 + distance * 27),
                          y: point.y + (ray - 1) * 9 - distance * 27)
                .opacity(min(1, progress / 0.09) * (1 - progress))
        }
    }

    private func landingY(_ floor: Int) -> CGFloat { 218 - CGFloat(floor) * 40 }
    private func liftY(_ floor: Int) -> CGFloat { max(115, landingY(floor) - 65) }
    private func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
    private func ease(_ value: Double) -> Double { value * value * (3 - 2 * value) }

    private func mix(_ start: CGFloat, _ end: CGFloat, by progress: Double) -> CGFloat {
        start + (end - start) * CGFloat(progress)
    }
}
