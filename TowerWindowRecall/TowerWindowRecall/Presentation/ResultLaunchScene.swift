import SwiftUI

struct ResultLaunchScene: View {
    let floorCount: Int
    let progress: Double
    let seatsFloor: Bool

    static let duration: Duration = .milliseconds(1650)
    private static let durationSeconds = CGFloat(duration / .seconds(1))
    // The existing floor-settle cue fires 430 ms after a floor is earned.
    private static let launchTime: CGFloat = 0.43

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let scale = min(size.width / 280, size.height / 176)
            let bounds = CGRect(x: -size.width / scale / 2, y: 176 - size.height / scale,
                                width: size.width / scale, height: size.height / scale)
            var scene = context
            scene.translateBy(x: size.width / 2, y: size.height - 176 * scale)
            scene.scaleBy(x: scale, y: scale)

            let time = CGFloat(progress.isFinite ? min(1, max(0, progress)) : 1) * Self.durationSeconds
            let count = min(4, max(0, floorCount))
            drawBackdrop(in: scene, bounds: bounds)
            let floorWidth = CGFloat([116, 116, 108, 94, 80][count])
            let baseWidth = floorWidth * 1.27
            let base = CGRect(x: -baseWidth / 2, y: 169 - baseWidth * 552 / 1200,
                              width: baseWidth, height: baseWidth * 552 / 1200)
            let shadow = CGRect(x: base.minX, y: 156, width: baseWidth, height: 11)
            scene.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(0.33)))
            scene.draw(scene.resolve(Image(decorative: "wr_foundation_platform")), in: base)
            guard count > 0 else { return }

            let floorImage = scene.resolve(Image(decorative: "wr_loader_floor"))
            let tileScale = floorWidth / 720
            let tileHeight = tileScale * 245
            var top = CGRect(x: -floorWidth / 2, y: base.minY + base.height * 0.46 - tileHeight,
                             width: floorWidth, height: tileHeight)
            for floor in 0..<count {
                if floor > 0 { top.origin.y -= tileHeight * 0.78 }
                let isTop = floor == count - 1
                let tile = isTop && seatsFloor ? top.offsetBy(dx: 0, dy: Self.floorOffset(at: time)) : top
                scene.draw(floorImage, in: tile)
                var glass = scene
                glass.translateBy(x: tile.minX, y: tile.minY)
                glass.scaleBy(x: tileScale, y: tileScale)
                // Light the glass alone so the door frames and mullions retain their depth.
                let charge = max(0, 1 - abs(time - Self.launchTime) / 0.22)
                glass.opacity = isTop ? 0.75 + 0.23 * Double(charge) : 0.68
                glass.fill(Self.windowPanes, with: .linearGradient(
                    Gradient(colors: [.white, Palette.gold, .orange]),
                    startPoint: CGPoint(x: 0, y: 104), endPoint: CGPoint(x: 0, y: 181)))
            }
            drawSalvo(in: scene, top: top, time: time)
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func drawBackdrop(in scene: GraphicsContext, bounds: CGRect) {
        let midnight = Color(red: 0.023, green: 0.065, blue: 0.13)
        let steel = Color(red: 0.055, green: 0.17, blue: 0.25)
        scene.fill(Path(bounds), with: .linearGradient(Gradient(colors: [midnight, steel]),
                   startPoint: CGPoint(x: 0, y: bounds.minY), endPoint: CGPoint(x: 0, y: bounds.maxY)))
        scene.fill(Path(bounds), with: .radialGradient(Gradient(colors: [Palette.sky.opacity(0.16), .clear]),
                   center: CGPoint(x: 0, y: 116), startRadius: 0, endRadius: 120))
        var grid = Path()
        var graduations = Path()
        let baseline = CGFloat(164)
        for column in Int(floor(bounds.minX / 18))...Int(ceil(bounds.maxX / 18)) {
            let x = CGFloat(column) * 18
            grid.move(to: CGPoint(x: x, y: bounds.minY))
            grid.addLine(to: CGPoint(x: x, y: baseline))
            graduations.move(to: CGPoint(x: x, y: baseline))
            graduations.addLine(to: CGPoint(x: x, y: baseline + (column.isMultiple(of: 4) ? 5 : 2)))
        }
        for y in stride(from: baseline, through: bounds.minY, by: -18) {
            grid.move(to: CGPoint(x: bounds.minX, y: y))
            grid.addLine(to: CGPoint(x: bounds.maxX, y: y))
        }
        graduations.move(to: CGPoint(x: bounds.minX, y: baseline))
        graduations.addLine(to: CGPoint(x: bounds.maxX, y: baseline))
        scene.stroke(grid, with: .color(Palette.sky.opacity(0.12)), lineWidth: 0.6)
        scene.stroke(graduations, with: .color(Palette.sky.opacity(0.40)), lineWidth: 0.8)
    }

    // Positions in the floor sprite's original 720 × 245 coordinate system.
    private static let windows = [
        CGRect(x: 146, y: 113, width: 52, height: 61),
        CGRect(x: 300, y: 109, width: 74, height: 66),
        CGRect(x: 478, y: 113, width: 49, height: 61)
    ]

    private static let windowPanes: Path = {
        var panes = Path()
        for window in windows {
            let divideY = window.maxY - 34
            for side in [-1, 1] {
                let innerX = window.midX + CGFloat(side) * 3
                let outerX = side < 0 ? window.minX : window.maxX
                panes.move(to: CGPoint(x: innerX, y: window.minY))
                panes.addQuadCurve(to: CGPoint(x: outerX, y: divideY - 2),
                                   control: CGPoint(x: outerX, y: window.minY + 1))
                panes.addLine(to: CGPoint(x: innerX, y: divideY - 2))
                panes.closeSubpath()
                panes.addRect(CGRect(x: min(innerX, outerX), y: divideY + 3,
                                     width: abs(innerX - outerX), height: window.maxY - divideY - 3))
            }
        }
        return panes
    }()

    private static func floorOffset(at time: CGFloat) -> CGFloat {
        guard time < launchTime else { return 0 }
        let descent = time / launchTime
        return -13 * (1 - descent * descent)
    }

    private func drawSalvo(in scene: GraphicsContext, top: CGRect, time: CGFloat) {
        let burst: CGFloat = 0.79
        let flight = burst - Self.launchTime
        guard time >= Self.launchTime, time < Self.durationSeconds else { return }
        let target = CGPoint(x: 0, y: max(42, top.minY - 25))
        if time <= burst {
            // At launch the floor is seated, so its final window geometry is the fixed origin.
            let elapsed = time - Self.launchTime
            for window in Self.windows {
                let origin = CGPoint(x: top.minX + top.width * window.midX / 720,
                                     y: top.minY + top.height * window.midY / 245)
                let velocity = CGVector(dx: (target.x - origin.x) / flight,
                                        dy: (target.y - origin.y) / flight - Self.gravity * flight / 2)
                let head = Self.flightPoint(from: origin, velocity: velocity, at: elapsed)
                drawTrail(in: scene, from: origin, velocity: velocity, time: elapsed,
                          length: 0.075, color: Palette.gold, width: 1.7)
                scene.fill(Path(ellipseIn: CGRect(x: head.x - 1.6, y: head.y - 1.6, width: 3.2, height: 3.2)),
                           with: .color(.white))
            }
            return
        }
        let elapsed = time - burst
        let flash = max(0, 1 - elapsed / 0.20)
        if flash > 0 {
            let halo = CGRect(x: target.x - 22, y: target.y - 22, width: 44, height: 44)
            scene.fill(Path(ellipseIn: halo), with: .radialGradient(
                Gradient(colors: [.white.opacity(Double(flash)), Palette.gold.opacity(0.32 * Double(flash)), .clear]),
                center: target, startRadius: 0, endRadius: 22))
        }
        for spark in Self.sparks where elapsed < spark.lifetime {
            let fade = min(1, (spark.lifetime - elapsed) / 0.27)
            let head = Self.flightPoint(from: target, velocity: spark.velocity, at: elapsed)
            let tint = spark.color.opacity(Double(fade))
            drawTrail(in: scene, from: target, velocity: spark.velocity, time: elapsed,
                      length: 0.068, color: tint.opacity(0.65), width: spark.isStar ? 1.8 : 1)
            var stamp = scene
            stamp.translateBy(x: head.x, y: head.y)
            stamp.rotate(by: .radians(Double(elapsed * spark.spin)))
            let radius = spark.radius * (0.50 + 0.50 * fade)
            stamp.scaleBy(x: radius, y: radius)
            if spark.isStar {
                stamp.fill(Self.star, with: .color(tint))
                stamp.stroke(Self.star, with: .color(.white.opacity(Double(fade) * 0.7)), lineWidth: 0.12)
            } else {
                stamp.fill(Self.ember, with: .color(tint))
            }
        }
    }

    private static let gravity: CGFloat = 122

    private static func flightPoint(from origin: CGPoint, velocity: CGVector, at time: CGFloat) -> CGPoint {
        CGPoint(x: origin.x + velocity.dx * time, y: origin.y + (velocity.dy + 0.5 * gravity * time) * time)
    }

    private func drawTrail(in scene: GraphicsContext, from origin: CGPoint, velocity: CGVector,
                           time: CGFloat, length: CGFloat, color: Color, width: CGFloat) {
        guard time > 0 else { return }
        let start = max(0, time - length)
        let tail = Self.flightPoint(from: origin, velocity: velocity, at: start)
        let head = Self.flightPoint(from: origin, velocity: velocity, at: time)
        let halfStep = (time - start) / 2
        let control = CGPoint(x: tail.x + halfStep * velocity.dx,
                              y: tail.y + halfStep * (velocity.dy + Self.gravity * start))
        var trail = Path()
        trail.move(to: tail)
        trail.addQuadCurve(to: head, control: control)
        scene.stroke(trail, with: .linearGradient(Gradient(colors: [color.opacity(0), color]),
                     startPoint: tail, endPoint: head), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private struct Spark {
        let isStar: Bool
        let velocity: CGVector
        let lifetime, radius, spin: CGFloat
        let color: Color
    }

    private static let sparks: [Spark] = (0..<20).map { index in
        let isStar = index.isMultiple(of: 4)
        let starIndex = index / 4
        let bearing = isStar ? CGFloat(starIndex) * 2 * .pi / 5 - .pi / 2 : CGFloat(index) * 2.39996
        let intensity = CGFloat(70 + (index * 17) % 40)
        let palette: [Color] = [Palette.gold, Palette.cream, Palette.sky, .white]
        let radius: CGFloat = isStar ? 5.4 + CGFloat(starIndex % 3) * 0.3 : 1.25
        let velocity = CGVector(dx: 1.15 * intensity * cos(bearing), dy: 0.58 * intensity * sin(bearing) - 25)
        let color = isStar ? palette[starIndex % palette.count] : palette[index % palette.count]
        return Spark(isStar: isStar, velocity: velocity, lifetime: 0.65 + CGFloat((index * 3) % 9) * 0.028,
                     radius: radius, spin: index.isMultiple(of: 2) ? 2.7 : -3.4, color: color)
    }

    private static let ember = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))

    private static let star: Path = {
        var shape = Path()
        for spoke in 0..<10 {
            let angle = CGFloat(spoke) * .pi / 5 - .pi / 2
            let radius: CGFloat = spoke.isMultiple(of: 2) ? 1 : 0.44
            let point = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if spoke == 0 { shape.move(to: point) } else { shape.addLine(to: point) }
        }
        shape.closeSubpath()
        return shape
    }()
}
