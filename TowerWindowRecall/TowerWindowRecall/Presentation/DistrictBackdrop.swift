import SwiftUI
import UIKit
import QuartzCore

struct BackdropLoop {
    // An explicit, nonzero start keeps restored loops on the scene clock. Zero means "start now".
    static let epoch: CFTimeInterval = 1
    let layer: CALayer
    let key: String
    let animation: CAAnimation

    func install(refresh: Bool = false) {
        guard refresh || layer.animation(forKey: key) == nil else { return }
        animation.beginTime = Self.epoch
        animation.repeatCount = .infinity
        layer.add(animation, forKey: key)
    }
}

/// Core Animation moves the cached artwork independently of SwiftUI layout and input.
struct DistrictBackdrop: UIViewRepresentable {
    let asset: String
    let speed: Double
    let moving: Bool
    let yardDistrict: Int?

    func makeUIView(context: Context) -> DistrictBackdropView { DistrictBackdropView(frame: .zero) }

    func updateUIView(_ view: DistrictBackdropView, context: Context) {
        view.configure(asset: asset, speed: Float(speed), moving: moving, yardDistrict: yardDistrict)
    }
}

final class DistrictBackdropView: UIView {
    private let scene = CALayer()
    private let artwork = CALayer()
    private let yardLights = CALayer()
    private let dust = CALayer()
    private let motes = (0..<12).map { _ in CALayer() }
    private let horizontalTravel: CGFloat = 9
    private let verticalTravel: CGFloat = 5
    private var assetName: String?
    private var artworkSize: CGSize?
    private var yardDistrict: Int?
    private var layoutSize: CGSize = .zero
    private var requestedRate: Float = 0
    private var detailLoops: [BackdropLoop] = []
    private lazy var drift: BackdropLoop = {
        let orbit = CAKeyframeAnimation(keyPath: "position")
        orbit.path = CGPath(ellipseIn: CGRect(x: -horizontalTravel, y: -verticalTravel,
                                               width: horizontalTravel * 2, height: verticalTravel * 2),
                            transform: nil)
        orbit.isAdditive = true
        orbit.calculationMode = .paced
        orbit.timingFunction = CAMediaTimingFunction(name: .linear)
        orbit.duration = 32
        return BackdropLoop(layer: artwork, key: "districtDrift", animation: orbit)
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        scene.speed = 0
        scene.timeOffset = BackdropLoop.epoch
        layer.addSublayer(scene)
        scene.addSublayer(artwork)
        scene.addSublayer(dust)
        artwork.addSublayer(yardLights)
        artwork.contentsGravity = .resizeAspectFill
        artwork.masksToBounds = true
        artwork.minificationFilter = .trilinear

        for (index, mote) in motes.enumerated() {
            let diameter = CGFloat(3 + 2 * (index % 3))
            mote.bounds.size = CGSize(width: diameter, height: diameter)
            mote.cornerRadius = diameter / 2
            mote.backgroundColor = UIColor(red: 1, green: 0.95, blue: 0.84, alpha: 1).cgColor
            mote.opacity = 0
            dust.addSublayer(mote)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    func configure(asset: String, speed: Float, moving: Bool, yardDistrict: Int?) {
        if assetName != asset || self.yardDistrict != yardDistrict {
            let image = UIImage(named: asset)?.cgImage
            assetName = asset
            artwork.contents = image
            artworkSize = image.map { CGSize(width: CGFloat($0.width), height: CGFloat($0.height)) }
            self.yardDistrict = yardDistrict
            dust.isHidden = yardDistrict != nil
            layoutSize = .zero
            setNeedsLayout()
        }
        requestedRate = moving ? speed : 0
        updatePlaybackRate()
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if window != nil && window !== newWindow { setPlaybackRate(0) }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: UIScene.didActivateNotification, object: nil)
        if let windowScene = window?.windowScene {
            center.addObserver(self, selector: #selector(sceneDidActivate(_:)),
                               name: UIScene.didActivateNotification, object: windowScene)
        }
        updatePlaybackRate()
    }

    @objc private func sceneDidActivate(_ notification: Notification) {
        updatePlaybackRate(refresh: true)
    }

    private func updatePlaybackRate(refresh: Bool = false) {
        let rate = window == nil ? 0 : requestedRate
        let resuming = scene.speed == 0 && rate > 0
        setPlaybackRate(rate)
        if rate > 0 { installLoops(refresh: refresh || resuming) }
    }

    private func installLoops(refresh: Bool = false) {
        drift.install(refresh: refresh)
        detailLoops.forEach { $0.install(refresh: refresh) }
    }

    private func setPlaybackRate(_ rate: Float) {
        guard scene.speed != rate else { return }
        let parentTime = layer.convertTime(CACurrentMediaTime(), from: nil)
        let currentPhase = scene.speed == 0 ? scene.timeOffset : scene.convertTime(parentTime, from: layer)
        // Anchor the new clock to the current frame when freezing or resuming the scene.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scene.beginTime = parentTime
        scene.timeOffset = currentPhase
        scene.speed = rate
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        guard size != layoutSize, size.width > 0, size.height > 0 else { return }
        layoutSize = size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scene.frame = bounds
        artwork.frame = scene.bounds.insetBy(dx: -(horizontalTravel + 1), dy: -(verticalTravel + 1))
        yardLights.frame = artwork.bounds
        dust.frame = scene.bounds
        for loop in detailLoops { loop.layer.removeAnimation(forKey: loop.key) }
        detailLoops.removeAll(keepingCapacity: true)
        yardLights.sublayers?.forEach { $0.removeFromSuperlayer() }
        if let yardDistrict, let artworkSize {
            detailLoops = YardBackdropMotion.install(in: yardLights, imageSize: artworkSize, district: yardDistrict)
        } else {
            layoutMotes(in: size)
        }
        installLoops()
        CATransaction.commit()
    }

    private func layoutMotes(in size: CGSize) {
        for (index, mote) in motes.enumerated() {
            let x = size.width * (0.5 + 0.42 * sin(CGFloat(index) * 3.9))
            mote.position = CGPoint(x: x, y: size.height + 8)
            let rise = CABasicAnimation(keyPath: "position.y")
            rise.isAdditive = true
            rise.fromValue = 0
            rise.toValue = -(size.height + 16)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.4, 0.4, 0]
            fade.keyTimes = [0, 0.2, 0.8, 1]
            let loop = CAAnimationGroup()
            loop.duration = Double(18 + index)
            rise.duration = loop.duration
            fade.duration = loop.duration
            loop.animations = [rise, fade]
            loop.timeOffset = loop.duration * (Double(index) * 0.173).truncatingRemainder(dividingBy: 1)
            detailLoops.append(BackdropLoop(layer: mote, key: "dustDrift", animation: loop))
        }
    }
}
