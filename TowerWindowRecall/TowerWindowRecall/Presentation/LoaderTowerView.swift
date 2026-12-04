import SwiftUI

struct LoaderTowerPlayback {
    static let floorCount = 3
    static let floorDuration: Duration = .milliseconds(830)
    static let constructionDuration = floorDuration * floorCount
    private static let completedHold: Duration = .milliseconds(390)
    static let resetDuration: Duration = .milliseconds(390)
    static let resetStart = constructionDuration + completedHold
    private static let cycleDuration = resetStart + resetDuration

    let startedAt: ContinuousClock.Instant
    private var stoppedAt: ContinuousClock.Instant?

    init(startedAt: ContinuousClock.Instant = ContinuousClock().now) {
        self.startedAt = startedAt
    }

    func sceneTime(at now: ContinuousClock.Instant) -> Duration {
        let elapsed = max(.zero, startedAt.duration(to: min(now, stoppedAt ?? now)))
        let completedCycles = Int(elapsed / Self.cycleDuration)
        return elapsed - Self.cycleDuration * completedCycles
    }

    mutating func finishAfterCurrentMove(at now: ContinuousClock.Instant) -> ContinuousClock.Instant {
        if let stoppedAt { return stoppedAt }

        let time = sceneTime(at: now)
        let remaining: Duration
        if time < Self.constructionDuration {
            let placed = Int(time / Self.floorDuration)
            let currentMove = time - Self.floorDuration * placed
            remaining = currentMove == .zero ? .zero : Self.floorDuration - currentMove
        } else if time > Self.resetStart {
            remaining = Self.cycleDuration - time
        } else {
            remaining = .zero
        }

        let stop = now.advanced(by: remaining)
        stoppedAt = stop
        return stop
    }
}

/// A looping construction scene driven independently of resource loading.
struct LoaderTowerView: View {
    static let designSize = CGSize(width: 320, height: 354)

    @Binding var playback: LoaderTowerPlayback
    let animate: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let anchor = CGPoint(x: 160, y: 61)
    private let floorSize = CGSize(width: 175, height: 60)
    private var groundY: CGFloat { Self.designSize.height - 12 }
    private var slingHeight: CGFloat { floorSize.height / 2 + 11 }
    private let touchdown = 0.68

    var body: some View {
        GeometryReader { geometry in
            let fit = min(1.18, min(geometry.size.width / Self.designSize.width, geometry.size.height / Self.designSize.height))
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate || reduceMotion)) { _ in
                let time = reduceMotion ? LoaderTowerPlayback.constructionDuration : playback.sceneTime(at: ContinuousClock().now)
                scene(at: time)
                    .frame(width: Self.designSize.width, height: Self.designSize.height)
                    .scaleEffect(fit)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func scene(at time: Duration) -> some View {
        let floorCount = LoaderTowerPlayback.floorCount
        let floorsElapsed = time / LoaderTowerPlayback.floorDuration
        let index = min(floorCount - 1, Int(floorsElapsed))
        let step = clamp(floorsElapsed - Double(index))
        let progress = clamp(step / touchdown)
        let landed = step >= touchdown
        let landedCount = index + (landed ? 1 : 0)
        let settle = clamp((step - touchdown) / (1 - touchdown))
        let resetProgress = clamp((time - LoaderTowerPlayback.resetStart) / LoaderTowerPlayback.resetDuration)
        let towerOpacity = 1 - ease(resetProgress)
        let cargoOpacity = ease(clamp(step / 0.12))
        let floorX = anchor.x + CGFloat(sin(progress * .pi * 2) * (1 - progress) * 10)
        let floorY = mix(liftY(index), landingY(index), by: progress * progress)
        let loadedHookY = floorY - slingHeight
        // After the last delivery, keep the hook above the roof until the tower fades.
        let nextLift = liftY(min(index + 1, floorCount - 1)) - slingHeight
        let returnY = mix(loadedHookY, nextLift, by: ease(settle))
        let hook = CGPoint(x: floorX, y: mix(returnY, liftY(0) - slingHeight, by: ease(resetProgress)))
        let mastTop = anchor.y
        let mastBottom = groundY + 4
        let mastHeight = mastBottom - mastTop

        return ZStack(alignment: .topLeading) {
            Ellipse()
                .fill(Palette.navy.opacity(0.35))
                .frame(width: 225, height: 18)
                .blur(radius: 5)
                .position(x: anchor.x, y: groundY)

            Ellipse()
                .fill(Palette.navy.opacity(0.30))
                .frame(width: 49, height: 11)
                .blur(radius: 3)
                .position(x: 52, y: groundY - 3)

            Image(decorative: "wr_loading_crane_mast")
                .resizable().scaledToFit().frame(height: mastHeight)
                .position(x: 52, y: mastTop + mastHeight / 2)

            Image(decorative: "wr_foundation_platform")
                .resizable().scaledToFit().frame(width: 247, height: 114)
                .position(x: anchor.x, y: groundY - 43)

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
            }
            .stroke(Palette.navy, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

            if !landed {
                Path { sling in
                    let top = floorY - floorSize.height / 2 + 7
                    sling.move(to: CGPoint(x: floorX - 49, y: top))
                    sling.addLine(to: CGPoint(x: hook.x, y: hook.y + 7))
                    sling.addLine(to: CGPoint(x: floorX + 49, y: top))
                }
                .stroke(Palette.navy, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .opacity(cargoOpacity * (1 - ease(clamp((progress - 0.90) / 0.10))))
            }

            Image(decorative: "wr_crane_hook")
                .resizable().scaledToFit().frame(width: 20, height: 25)
                .position(hook)

            if !landed {
                floorTile
                    .rotationEffect(.degrees(sin(progress * .pi * 2) * (1 - progress) * 5))
                    .position(x: floorX, y: floorY)
                    .opacity(cargoOpacity)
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

    private func landingY(_ floor: Int) -> CGFloat { groundY - 76 - CGFloat(floor) * 40 }
    private func liftY(_ floor: Int) -> CGFloat { max(anchor.y + 13 + slingHeight, landingY(floor) - 65) }
    private func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
    private func ease(_ value: Double) -> Double { value * value * (3 - 2 * value) }

    private func mix(_ start: CGFloat, _ end: CGFloat, by progress: Double) -> CGFloat {
        start + (end - start) * CGFloat(progress)
    }
}
