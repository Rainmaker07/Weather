import SwiftUI
import UIKit

/// The weather behind the Today screen: a still picture with moving rain, snow, clouds or lightning.
struct Backdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    var style: BackdropStyle
    var current: Forecast.Current?
    var allowsMotion = true

    var body: some View {
        if style != .plain, let current {
            BackdropLayers(look: .init(style: style, scene: WeatherScene(code: current.code, isDay: current.isDay),
                                       moves: allowsMotion && !reduceMotion && !savesPower && !Self.isStill))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                    .receive(on: DispatchQueue.main)) { _ in
                    savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
                }
        } else {
            LinearGradient(colors: Palette.sky(current), startPoint: .top, endPoint: .bottom)
        }
    }

    /// For the build's screenshots: -still YES
    private static let isStill: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "still")
        #else
        false
        #endif
    }()
}

private struct BackdropLayers: UIViewRepresentable {
    var look: BackdropView.Look

    func makeUIView(context: Context) -> BackdropView { BackdropView() }
    func updateUIView(_ view: BackdropView, context: Context) { view.look = look }
}

/// Everything here is drawn once. Core Animation then moves the layers, outside the app's own process.
final class BackdropView: UIView {
    struct Look: Equatable {
        var style: BackdropStyle
        var scene: WeatherScene
        var moves: Bool
    }

    var look: Look? {
        didSet {
            guard look != oldValue, let look else { return }
            let name = look.scene.picture(look.style)
            if name == pictureName { build(); return }
            pictureName = name
            picture = nil  // Until the new one is there, what is on screen stays as it is.
            loading?.cancel()
            loading = Task { [weak self] in
                // Decoded off the main thread, so that scrolling doesn't stutter.
                let picture = await UIImage(named: name)?.byPreparingForDisplay()
                guard let self, !Task.isCancelled else { return }
                self.picture = picture
                self.build()
            }
        }
    }

    private var pictureName: String?
    private var picture: UIImage?
    private var loading: Task<Void, Never>?
    private var builtSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = UIColor(Palette.ink)
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != builtSize { build() }
    }

    private func build() {
        guard let look, let picture, bounds.width > 0, bounds.height > 0 else { return }
        builtSize = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }

        let scene = look.scene
        if look.style == .sky { addDriftingSky(picture) } else { addPicture(picture) }
        if scene.needsDarkening {
            let night = CALayer()
            night.frame = bounds
            night.backgroundColor = UIColor(red: 0.03, green: 0.05, blue: 0.14, alpha: 0.6).cgColor
            layer.addSublayer(night)
        }
        if look.style == .sky {
            if scene.isDay, scene.kind == .clear || scene.kind == .partly { addSunlight(strong: scene.kind == .clear) }
            if scene.kind == .storm { addLightning() }
        }

        switch (scene.kind, look.style) {
        case (.rain, .sky), (.rain, .hills), (.storm, .sky), (.storm, .hills):
            let angle = scene.kind == .storm ? 0.28 : 0.15
            addFalling(.rain(near: false, light: scene.isLight), angle: angle, duration: 2.1)
            addFalling(.rain(near: true, light: scene.isLight), angle: angle, duration: 1.3)
        case (.rain, .window), (.storm, .window):
            addRunningDrops()
        case (.rain, .lines), (.storm, .lines):
            addRipples(count: scene.isLight ? 14 : 26)
        case (.snow, _):
            let stars = look.style == .lines
            addFalling(.snow(near: false, light: scene.isLight, stars: stars), angle: 0.05, duration: 36, sway: 10)
            addFalling(.snow(near: true, light: scene.isLight, stars: stars), angle: 0.05, duration: 22, sway: 18)
        default: break
        }
        addShade(strong: scene.isBright)
    }

    // MARK: Pictures

    /// Fills the width or the height, and keeps the top in place.
    private func addPicture(_ picture: UIImage) {
        let scale = max(bounds.width / picture.size.width, bounds.height / picture.size.height)
        let size = CGSize(width: picture.size.width * scale, height: picture.size.height * scale)
        let still = CALayer()
        still.contents = picture.cgImage
        still.frame = CGRect(x: (bounds.width - size.width) / 2, y: 0, width: size.width, height: size.height)
        layer.addSublayer(still)
    }

    /// The picture's sides meet, so two of them in a row can go round for ever.
    private func addDriftingSky(_ picture: UIImage) {
        let width = max(bounds.height * picture.size.width / picture.size.height, bounds.width)
        let sky = CALayer()
        for i in 0..<2 {
            let part = CALayer()
            part.contents = picture.cgImage
            // Half a point of overlap hides the seam.
            part.frame = CGRect(x: CGFloat(i) * width, y: 0, width: width + 0.5, height: bounds.height)
            sky.addSublayer(part)
        }
        layer.addSublayer(sky)
        let isWild = look?.scene.kind == .storm
        repeatForever(sky, "transform.translation.x", [0, -width], duration: Double(width) / (isWild ? 9 : 4), rate: 30)
    }

    private func addSunlight(strong: Bool) {
        let sun = CAGradientLayer()
        sun.type = .radial
        let light = UIColor(red: 1, green: 0.965, blue: 0.84, alpha: 1), a: CGFloat = strong ? 0.95 : 0.7
        sun.colors = [a, a * 0.35, 0].map { light.withAlphaComponent($0).cgColor }
        sun.locations = [0, 0.35, 1]
        sun.startPoint = CGPoint(x: 0.5, y: 0.5)
        sun.endPoint = CGPoint(x: 1, y: 1)
        let radius = bounds.width * 0.85
        sun.frame = CGRect(x: bounds.width * 0.8 - radius, y: bounds.height * 0.12 - radius, width: radius * 2, height: radius * 2)
        layer.addSublayer(sun)
    }

    /// Darkens the top a little, where the text stands on the picture itself.
    private func addShade(strong: Bool) {
        let shade = CAGradientLayer()
        shade.frame = bounds
        shade.colors = (strong ? [0.42, 0.30, 0] : [0.22, 0.12, 0]).map { UIColor.black.withAlphaComponent($0).cgColor }
        shade.locations = [0, 0.35, 0.65]
        layer.addSublayer(shade)
    }

    // MARK: Movement

    /// `rate` is how many pictures a second are enough: fewer cost less power.
    private func repeatForever(_ layer: CALayer, _ path: String, _ values: [Any], times: [Double]? = nil,
                               duration: Double, offset: Double = 0, rate: Float = 60) {
        guard look?.moves == true else { return }
        let animation = CAKeyframeAnimation(keyPath: path)
        animation.values = values
        animation.keyTimes = times?.map { NSNumber(value: $0) }
        animation.duration = duration
        animation.timeOffset = offset
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false  // Else it would be gone after a visit to the Home Screen.
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: rate, preferred: rate)
        layer.add(animation, forKey: path)
    }

    private func addFalling(_ sheet: Sheet, angle: CGFloat, duration: Double, sway: CGFloat = 0) {
        // Turned by `angle`, so it has to be wider and taller than the screen.
        let size = CGSize(width: (bounds.width + bounds.height * sin(angle) + 2 * sway).rounded(.up),
                          height: (bounds.height + bounds.width * sin(angle)).rounded(.up))
        let image = Sheet.image(sheet, size: size)
        let turned = CALayer()
        turned.bounds = CGRect(origin: .zero, size: size)
        turned.position = CGPoint(x: bounds.midX, y: bounds.midY)
        turned.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        let swaying = CALayer(), falling = CALayer()
        for i in 0..<2 {
            let part = CALayer()
            part.contents = image.cgImage
            part.frame = CGRect(x: 0, y: CGFloat(-i) * size.height, width: size.width, height: size.height)
            falling.addSublayer(part)
        }
        swaying.addSublayer(falling)
        turned.addSublayer(swaying)
        layer.addSublayer(turned)
        repeatForever(falling, "transform.translation.y", [0, size.height], duration: duration, rate: sway > 0 ? 30 : 60)
        if sway > 0 {
            let steps = (0...16).map { sway * sin(CGFloat($0) / 8 * .pi) }
            repeatForever(swaying, "transform.translation.x", steps, duration: duration / 3, rate: 30)
        }
    }

    private func addRunningDrops() {
        guard let drop = UIImage(named: "window-drop") else { return }
        var random = SeededRandom(seed: 11)
        for i in 0..<5 {
            let x = bounds.width * (CGFloat(i) + CGFloat.random(in: 0.2...0.8, using: &random)) / 5
            let y = bounds.height * CGFloat.random(in: 0.35...0.8, using: &random)
            let runner = CALayer()
            runner.contents = drop.cgImage
            runner.bounds = CGRect(origin: .zero, size: drop.size)
            runner.position = CGPoint(x: x, y: y)
            layer.addSublayer(runner)
            // Runs, sticks, and runs on.
            let duration = Double.random(in: 11...19, using: &random)
            let stops = [-0.1, 0.12, 0.15, 0.42, 0.46, 0.8, 1.2].map { bounds.height * $0 }
            repeatForever(runner, "position.y", stops, times: [0, 0.18, 0.4, 0.55, 0.75, 0.88, 1],
                          duration: duration, offset: Double.random(in: 0...duration, using: &random))
        }
    }

    private func addRipples(count: Int) {
        var random = SeededRandom(seed: 3)
        for _ in 0..<count {
            let spot = CGPoint(x: bounds.width * .random(in: 0...1, using: &random),
                               y: bounds.height * .random(in: 0...1, using: &random))
            let duration = Double.random(in: 2.6...4.4, using: &random), start = Double.random(in: 0...4, using: &random)
            for ring in 1...3 {
                let radius = CGFloat(ring) * 9
                let circle = CAShapeLayer()
                circle.path = UIBezierPath(ovalIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)).cgPath
                circle.position = spot
                circle.fillColor = nil
                circle.strokeColor = UIColor(red: 0.82, green: 0.98, blue: 0.98, alpha: 1).cgColor
                circle.lineWidth = 1.1
                circle.opacity = 0.6 / Float(ring)
                layer.addSublayer(circle)
                repeatForever(circle, "transform.scale", [0.05, 1.25], duration: duration, offset: start, rate: 30)
                repeatForever(circle, "opacity", [0, 0.65 / Double(ring), 0], times: [0, 0.15, 1],
                              duration: duration, offset: start, rate: 30)
            }
        }
    }

    /// One soft flash every nine seconds: well below what could trouble people sensitive to flicker.
    private func addLightning() {
        let flash = CALayer()
        flash.frame = bounds
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.colors = [0.55, 0.19, 0].map { UIColor(red: 0.75, green: 0.71, blue: 1, alpha: $0).cgColor }
        glow.locations = [0, 0.35, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        let centre = CGPoint(x: bounds.width * 0.77, y: bounds.height * 0.42)
        glow.frame = CGRect(x: centre.x - 260, y: centre.y - 260, width: 520, height: 520)
        flash.addSublayer(glow)

        var random = SeededRandom(seed: 31)
        let main = UIBezierPath(), side = UIBezierPath()
        var point = CGPoint(x: centre.x, y: bounds.height * 0.36)
        let end = bounds.height * 0.64
        func step(_ p: inout CGPoint) {
            p.x += .random(in: -13...11, using: &random)
            p.y += .random(in: 9...25, using: &random)
        }
        main.move(to: point)
        while point.y < end {
            step(&point)
            main.addLine(to: point)
            if CGFloat.random(in: 0...1, using: &random) < 0.25 {
                var branch = point
                side.move(to: branch)
                let slope = CGFloat.random(in: -12...12, using: &random)
                for _ in 0..<5 {
                    step(&branch)
                    branch.x += slope
                    side.addLine(to: branch)
                }
            }
        }
        for (path, width) in [(side, 1.1), (main, 2.4)] {
            for (factor, alpha) in [(7.0, 0.10), (3.0, 0.25), (1.0, 0.95)] {
                let line = CAShapeLayer()
                line.path = path.cgPath
                line.fillColor = nil
                line.strokeColor = UIColor(red: 0.9, green: 0.9, blue: 1, alpha: alpha).cgColor
                line.lineWidth = width * factor
                line.lineJoin = .round
                flash.addSublayer(line)
            }
        }
        layer.addSublayer(flash)
        repeatForever(flash, "opacity", [0, 0, 1, 0.75, 0, 0], times: [0, 0.3, 0.32, 0.36, 0.5, 1], duration: 9, rate: 30)
    }
}

/// A picture full of streaks or flakes. Its top and bottom meet.
private enum Sheet: Hashable {
    case rain(near: Bool, light: Bool)
    case snow(near: Bool, light: Bool, stars: Bool)

    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ sheet: Sheet, size: CGSize) -> UIImage {
        let key = "\(sheet) \(size)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.preferredRange = .standard  // Else iPhones may keep twice the bytes for colours that aren't there.
        let image = UIGraphicsImageRenderer(size: size, format: format).image { sheet.draw($0.cgContext, size) }
        cache.setObject(image, forKey: key)
        return image
    }

    private func draw(_ context: CGContext, _ size: CGSize) {
        var random = SeededRandom(seed: 5)
        let area = size.width * size.height / 280_000
        context.setLineCap(.round)
        switch self {
        case .rain(let near, let light):
            for _ in 0..<Int(area * (near ? 85 : 130) * (light ? 0.45 : 1)) {
                let depth = CGFloat.random(in: near ? 0.5...1 : 0.1...0.5, using: &random)
                let length = (10 + depth * 28) * (light ? 0.75 : 1)
                let x = CGFloat.random(in: 0...size.width, using: &random), y = CGFloat.random(in: 0...size.height, using: &random)
                context.setLineWidth(0.6 + depth * 1.1)
                // Fades towards the top, in three pieces.
                for top in y + length > size.height ? [y, y - size.height] : [y] {
                    for piece in 0..<3 {
                        let part = CGFloat(piece)
                        context.setStrokeColor(UIColor(red: 0.82, green: 0.89, blue: 0.96,
                                                       alpha: 0.6 * (0.3 + depth * 0.7) * (part + 1) / 3).cgColor)
                        context.setLineCap(piece == 2 ? .round : .butt)
                        context.move(to: CGPoint(x: x, y: top + length * part / 3))
                        context.addLine(to: CGPoint(x: x, y: top + length * (part + 1) / 3))
                        context.strokePath()
                    }
                }
            }
        case .snow(let near, let light, let stars):
            for _ in 0..<Int(area * (near ? 45 : 120) * (light ? 0.5 : 1) * (stars ? 0.4 : 1)) {
                let radius = CGFloat.random(in: near ? 2...4.8 : 0.9...1.9, using: &random) * (stars ? 1.4 : 1)
                let x = CGFloat.random(in: 0...size.width, using: &random), y = CGFloat.random(in: 0...size.height, using: &random)
                for middle in [y - size.height, y, y + size.height] where middle > -radius && middle < size.height + radius {
                    if stars {
                        context.setStrokeColor(UIColor.white.withAlphaComponent(0.75).cgColor)
                        context.setLineWidth(1)
                        for arm in 0..<3 {
                            let angle = CGFloat(arm) * .pi / 3 + x
                            let dx = radius * cos(angle), dy = radius * sin(angle)
                            context.move(to: CGPoint(x: x - dx, y: middle - dy))
                            context.addLine(to: CGPoint(x: x + dx, y: middle + dy))
                        }
                        context.strokePath()
                    } else {
                        // Near flakes are out of focus: rings of ever less white.
                        for ring in 0..<4 {
                            let r = radius * (1 - CGFloat(ring) * 0.2)
                            context.setFillColor(UIColor.white.withAlphaComponent(near ? 0.2 : 0.33).cgColor)
                            context.fillEllipse(in: CGRect(x: x - r, y: middle - r, width: 2 * r, height: 2 * r))
                        }
                    }
                }
            }
        }
    }
}

/// The same numbers every time, so that the picture doesn't jump when it is drawn again.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {  // SplitMix64
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
