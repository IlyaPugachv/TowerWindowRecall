import UIKit
import QuartzCore

enum YardBackdropMotion {
    private static let sky = UIColor(red: 0.52, green: 0.84, blue: 1, alpha: 1)
    private static let amber = UIColor(red: 1, green: 0.70, blue: 0.29, alpha: 1)
    private static let water = UIColor(red: 0.27, green: 0.81, blue: 1, alpha: 1)

    // Positions are normalized to the painted district, before the screen crops it.
    private static let constructionLights: [[CGPoint]] = [
        [CGPoint(x: 0.94, y: 0.33), CGPoint(x: 0.87, y: 0.39), CGPoint(x: 0.07, y: 0.49), CGPoint(x: 0.94, y: 0.65)],
        [CGPoint(x: 0.21, y: 0.60), CGPoint(x: 0.25, y: 0.76), CGPoint(x: 0.71, y: 0.77), CGPoint(x: 0.89, y: 0.69)],
        [CGPoint(x: 0.11, y: 0.48), CGPoint(x: 0.07, y: 0.61), CGPoint(x: 0.24, y: 0.85), CGPoint(x: 0.93, y: 0.46)],
        [CGPoint(x: 0.94, y: 0.19), CGPoint(x: 0.90, y: 0.51), CGPoint(x: 0.11, y: 0.78), CGPoint(x: 0.94, y: 0.78)],
        [CGPoint(x: 0.11, y: 0.74), CGPoint(x: 0.49, y: 0.79), CGPoint(x: 0.91, y: 0.80), CGPoint(x: 0.48, y: 0.93)],
    ]
    private static let stars: [CGPoint] = [
        CGPoint(x: 0.26, y: 0.08), CGPoint(x: 0.75, y: 0.09), CGPoint(x: 0.38, y: 0.14),
        CGPoint(x: 0.69, y: 0.16), CGPoint(x: 0.22, y: 0.44), CGPoint(x: 0.76, y: 0.42),
        CGPoint(x: 0.38, y: 0.34), CGPoint(x: 0.62, y: 0.30),
    ]

    static func install(in layer: CALayer, imageSize: CGSize, district: Int) -> [BackdropLoop] {
        var loops: [BackdropLoop] = []
        let bounds = layer.bounds
        let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let image = CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                           width: size.width, height: size.height)

        for (index, point) in stars.enumerated() {
            let light = glow(sky, diameter: image.width * (index.isMultiple(of: 3) ? 0.020 : 0.013))
            light.position = position(point, in: image)
            layer.addSublayer(light)
            loops.append(pulse(light, peak: 0.68, duration: 4.6 + Double(index % 4) * 0.7, phase: Double(index) * 0.19))
        }

        for (index, point) in constructionLights[district - 1].enumerated() {
            let light = glow(amber, diameter: image.width * (index == 0 ? 0.067 : 0.048))
            light.position = position(point, in: image)
            layer.addSublayer(light)
            loops.append(pulse(light, peak: index == 0 ? 0.88 : 0.69,
                               duration: 3.2 + Double(index) * 0.7, phase: Double(index) * 0.21))
        }

        switch district {
        case 1: loops += installReflections(in: layer, image: image, from: 0.88)
        case 2: loops += installReflections(in: layer, image: image, from: 0.92)
        case 4: loops += installReflections(in: layer, image: image, from: 0.90)
        default: break
        }
        return loops
    }

    private static func position(_ point: CGPoint, in image: CGRect) -> CGPoint {
        CGPoint(x: image.minX + point.x * image.width, y: image.minY + point.y * image.height)
    }

    private static func glow(_ color: UIColor, diameter: CGFloat) -> CAGradientLayer {
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.bounds.size = CGSize(width: diameter, height: diameter)
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 0.5)
        glow.colors = [color.cgColor, color.withAlphaComponent(0.35).cgColor, color.withAlphaComponent(0).cgColor]
        glow.locations = [0, 0.35, 1]
        glow.opacity = 0
        return glow
    }

    private static func pulse(_ layer: CALayer, peak: Float, duration: CFTimeInterval, phase: Double) -> BackdropLoop {
        let animation = CAKeyframeAnimation(keyPath: "opacity")
        animation.values = [0, peak, peak * 0.28, 0]
        animation.keyTimes = [0, 0.29, 0.66, 1]
        animation.timingFunctions = easedSegments
        animation.duration = duration
        animation.timeOffset = duration * phase.truncatingRemainder(dividingBy: 1)
        return BackdropLoop(layer: layer, key: "lightPulse", animation: animation)
    }

    private static var easedSegments: [CAMediaTimingFunction] {
        Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 3)
    }

    private static func installReflections(in layer: CALayer, image: CGRect, from waterline: CGFloat) -> [BackdropLoop] {
        (0..<12).map { index in
            let depth = CGFloat(index) / 11
            let x = 0.50 + sin(CGFloat(index) * 2.4) * (0.25 + 0.12 * depth)
            let y = waterline + (0.985 - waterline) * depth
            let color = index.isMultiple(of: 3) ? amber : water
            let reflection = CAGradientLayer()
            reflection.bounds.size = CGSize(width: image.width * (0.035 + 0.10 * depth),
                                            height: image.width * (0.003 + 0.006 * depth))
            reflection.position = position(CGPoint(x: x, y: y), in: image)
            reflection.startPoint = CGPoint(x: 0, y: 0.5)
            reflection.endPoint = CGPoint(x: 1, y: 0.5)
            let clear = color.withAlphaComponent(0).cgColor
            reflection.colors = [clear, color.cgColor, clear]
            reflection.opacity = 0
            layer.addSublayer(reflection)

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.69, 0.42, 0]
            fade.keyTimes = [0, 0.27, 0.63, 1]
            fade.timingFunctions = easedSegments
            let drift = CABasicAnimation(keyPath: "position.x")
            let travel = image.width * (0.020 + 0.026 * depth)
            drift.isAdditive = true
            drift.fromValue = index.isMultiple(of: 2) ? -travel : travel
            drift.toValue = index.isMultiple(of: 2) ? travel : -travel
            let loop = CAAnimationGroup()
            loop.duration = 2.8 + Double(index % 5) * 0.64
            fade.duration = loop.duration
            drift.duration = loop.duration
            loop.animations = [fade, drift]
            loop.timeOffset = loop.duration * (Double(index) * 0.37).truncatingRemainder(dividingBy: 1)
            return BackdropLoop(layer: reflection, key: "waterReflection", animation: loop)
        }
    }
}
