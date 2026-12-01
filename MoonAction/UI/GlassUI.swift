import UIKit

/// Native iOS "Liquid Glass" helpers.
/// On iOS 26+ (built with the iOS 26 SDK) these use `UIGlassEffect` and the
/// `.glass()` / `.prominentGlass()` button configurations. Older systems fall
/// back to the closest native material (blur) so the app still runs on iOS 15+.
enum GlassStyle {
    case regular     // clear glass, white content
    case prominent   // glass tinted with the button's tint color
    case clear
    case primary     // gold accent, dark content
    case secondary   // dark smoked glass, white content
}

/// Design tokens for a calm, minimal look.
enum Theme {
    static let accent = UIColor(hex: 0xF2C46D)          // moon gold
    static let ink = UIColor(hex: 0x14161F)             // dark content on gold
    static let text = UIColor.white
    static let text2 = UIColor(white: 1, alpha: 0.62)
    static let text3 = UIColor(white: 1, alpha: 0.38)
    static let smoke = UIColor(white: 0.04, alpha: 0.42) // glass tint
    static let hp = UIColor(hex: 0x7EE2A8)
    static let hpEnemy = UIColor(hex: 0xFF7A70)
    static let energy = UIColor(hex: 0x7FD8FF)
    static let strike = UIColor(hex: 0xFF6B5B)
    static let blast = UIColor(hex: 0xF2C46D)
    static let special = UIColor(hex: 0x6FC3FF)
    static let ultimate = UIColor(hex: 0xC49BFF)
    static let effect = UIColor(hex: 0x7EE2A8)
}

@MainActor
enum Glass {
    static var isLiquidGlass: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .semibold, rounded: Bool = false) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        if rounded, let d = base.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: d, size: size) }
        return base
    }

    static func mono(_ size: CGFloat, _ weight: UIFont.Weight = .semibold) -> UIFont {
        UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    static func configuration(_ style: GlassStyle, tint: UIColor?) -> UIButton.Configuration {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            var c: UIButton.Configuration
            switch style {
            case .regular: c = .glass()
            case .clear: c = .clearGlass()
            case .prominent, .primary, .secondary: c = .prominentGlass()
            }
            c.baseForegroundColor = style == .primary ? Theme.ink : .white
            c.cornerStyle = .capsule
            return c
        }
        #endif
        var c = UIButton.Configuration.filled()
        c.baseForegroundColor = style == .primary ? Theme.ink : .white
        switch style {
        case .prominent, .primary:
            c.baseBackgroundColor = nil // follows tintColor
        case .regular, .clear, .secondary:
            c.baseBackgroundColor = UIColor(white: 0.05, alpha: 0.35)
            c.background.visualEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        }
        c.background.strokeColor = UIColor(white: 1, alpha: 0.18)
        c.background.strokeWidth = 0.5
        c.cornerStyle = .capsule
        return c
    }

    /// A glass button. `symbol` is an SF Symbol name.
    static func button(_ title: String? = nil, subtitle: String? = nil, symbol: String? = nil,
                       style: GlassStyle = .regular, tint: UIColor? = nil, fontSize: CGFloat = 16,
                       action: (() -> Void)? = nil) -> UIButton {
        var c = configuration(style, tint: tint)
        c.title = title
        c.subtitle = subtitle
        let f = font(fontSize, .semibold)
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a
            a.font = f
            return a
        }
        let sf = font(max(10, fontSize * 0.68), .medium)
        c.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a
            a.font = sf
            return a
        }
        c.titleAlignment = .center
        if let symbol {
            c.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: fontSize * 0.9, weight: .semibold))
            c.imagePadding = title == nil ? 0 : 7
        }
        c.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
        let b = UIButton(configuration: c)
        switch style {
        case .primary: b.tintColor = tint ?? Theme.accent
        case .secondary: b.tintColor = tint ?? Theme.smoke
        default: if let tint { b.tintColor = tint }
        }
        if let action {
            b.addAction(UIAction { _ in
                Sound.play(.ui)
                Haptics.select()
                action()
            }, for: .touchUpInside)
        }
        b.translatesAutoresizingMaskIntoConstraints = false
        return b
    }

    /// Adds press-and-hold callbacks to a control.
    static func hold(_ b: UIControl, down: @escaping () -> Void, up: @escaping () -> Void) {
        b.addAction(UIAction { _ in down() }, for: .touchDown)
        b.addAction(UIAction { _ in up() }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    /// A smoked glass surface (dark tint for legibility). Put content inside `contentView`.
    static func panel(radius: CGFloat, tint: UIColor? = nil, interactive: Bool = false) -> UIVisualEffectView {
        let t = tint ?? Theme.smoke
        let v: UIVisualEffectView
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let e = UIGlassEffect(style: .regular)
            e.isInteractive = interactive
            e.tintColor = t
            v = UIVisualEffectView(effect: e)
        } else {
            v = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
            v.contentView.backgroundColor = t
        }
        #else
        v = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        v.contentView.backgroundColor = t
        #endif
        v.layer.cornerRadius = radius
        v.layer.cornerCurve = .continuous
        v.clipsToBounds = true
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }

    static func label(_ text: String = "", size: CGFloat, weight: UIFont.Weight = .semibold,
                      color: UIColor = .white, align: NSTextAlignment = .center, mono: Bool = false) -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = mono ? Glass.mono(size, weight) : font(size, weight)
        l.textColor = color
        l.textAlignment = align
        l.adjustsFontSizeToFitWidth = true
        l.minimumScaleFactor = 0.6
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }

    /// Small uppercase caption with letter spacing.
    static func caption(_ text: String, size: CGFloat = 10, color: UIColor = Theme.text2) -> UILabel {
        let l = label("", size: size, weight: .semibold, color: color)
        setCaption(l, text)
        return l
    }

    static func setCaption(_ l: UILabel, _ text: String) {
        l.attributedText = NSAttributedString(string: L10n.isZH ? text : text.uppercased(), attributes: [.kern: L10n.isZH ? 1.0 : 1.6])
    }

    static func size(_ v: UIView, _ w: CGFloat, _ h: CGFloat) {
        v.widthAnchor.constraint(equalToConstant: w).isActive = true
        v.heightAnchor.constraint(equalToConstant: h).isActive = true
    }

    /// Updates a button's title/subtitle only when it changed (cheap per-frame use).
    static func setTitle(_ b: UIButton, _ title: String?, subtitle: String? = nil) {
        guard b.configuration?.title != title || b.configuration?.subtitle != subtitle else { return }
        b.configuration?.title = title
        b.configuration?.subtitle = subtitle
    }
}

/// Transparent container that lets touches fall through to the SpriteKit view
/// unless they hit one of its interactive subviews.
final class PassthroughView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

/// Liquid sphere gauge (UIKit twin of SwiftUI `LGSphereGauge`): a glass orb filled from the bottom with a coloured,
/// gently sloshing liquid; a pale "trail" liquid shows recent damage draining away. Replaces the old horizontal bars —
/// give it a square frame.
final class MeterView: UIView {
    private let track = Glass.panel(radius: 20)
    private let cavity = CALayer()
    private let liquidHost = CALayer()
    private let trailWave = CAShapeLayer()
    private let wave = CAShapeLayer()
    private let backWave = CAShapeLayer()
    private let gloss = CAGradientLayer()
    private let rim = CAShapeLayer()
    private let warnRing = CAShapeLayer()
    private var tint: UIColor = .white
    var fromRight = false
    private(set) var value: CGFloat = 1
    private var trailValue: CGFloat = 1

    var color: UIColor {
        get { tint }
        set { guard newValue != tint else { return }; tint = newValue; applyColor() }
    }

    init(color: UIColor, fromRight: Bool = false) {
        self.fromRight = fromRight
        super.init(frame: .zero)
        tint = color
        backgroundColor = .clear
        track.translatesAutoresizingMaskIntoConstraints = true
        track.isUserInteractionEnabled = false
        addSubview(track)
        cavity.backgroundColor = UIColor(white: 0, alpha: 0.35).cgColor
        layer.addSublayer(cavity)
        liquidHost.masksToBounds = true
        for l in [trailWave, backWave, wave] { liquidHost.addSublayer(l) }
        layer.addSublayer(liquidHost)
        gloss.colors = [UIColor.white.withAlphaComponent(0.75).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        layer.addSublayer(gloss)
        rim.fillColor = UIColor.clear.cgColor
        rim.strokeColor = UIColor.white.withAlphaComponent(0.45).cgColor
        layer.addSublayer(rim)
        warnRing.fillColor = UIColor.clear.cgColor
        warnRing.strokeColor = UIColor.systemRed.cgColor
        warnRing.opacity = 0
        layer.addSublayer(warnRing)
        layer.shadowOffset = .zero
        layer.shadowRadius = 6
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        applyColor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func applyColor() {
        wave.fillColor = tint.cgColor
        backWave.fillColor = tint.darker(0.35).withAlphaComponent(0.85).cgColor
        trailWave.fillColor = UIColor(white: 1, alpha: 0.4).cgColor
        layer.shadowColor = tint.cgColor
    }

    func set(_ v: CGFloat, immediate: Bool = false) {
        let nv = min(1, max(0, v))
        if abs(nv - value) < 0.001 && !immediate { return }
        if nv < value - 0.02 { slosh() }
        value = nv
        if immediate || trailValue < value { trailValue = value }
        layer.shadowOpacity = value >= 0.999 ? 0.8 : 0.35
        setNeedsLayout()
    }

    func tick(_ dt: CGFloat) {
        if trailValue > value {
            trailValue = max(value, trailValue - dt * 0.5)
            setNeedsLayout()
        }
    }

    /// Wave path two periods wide so a horizontal scroll loops seamlessly; filled down to the bottom.
    private func wavePath(width w: CGFloat, height h: CGFloat, level: CGFloat, amp: CGFloat, phase: CGFloat) -> CGPath {
        let p = UIBezierPath()
        let y0 = h * (1 - level)
        p.move(to: CGPoint(x: 0, y: h))
        let steps = 32
        for i in 0...steps {
            let x = CGFloat(i) / CGFloat(steps) * w * 2
            let y = y0 + sin(x / w * 2 * .pi * 2 + phase) * amp
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: w * 2, y: h))
        p.close()
        return p.cgPath
    }

    private func scroll(_ l: CALayer, width w: CGFloat, duration: CFTimeInterval, reverse: Bool) {
        guard l.animation(forKey: "flow") == nil else { return }
        let a = CABasicAnimation(keyPath: "transform.translation.x")
        a.fromValue = reverse ? -w : 0
        a.toValue = reverse ? 0 : -w
        a.duration = duration
        a.repeatCount = .infinity
        l.add(a, forKey: "flow")
    }

    private func slosh() {
        let a = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        a.values = [0, 0.12, -0.08, 0.04, 0]
        a.duration = 0.7
        liquidHost.add(a, forKey: "slosh")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let d = min(bounds.width, bounds.height)
        let b = CGRect(x: bounds.midX - d / 2, y: bounds.midY - d / 2, width: d, height: d)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        track.frame = b
        track.layer.cornerRadius = d / 2
        track.clipsToBounds = true
        let inset = max(1.5, d * 0.06)
        let inner = b.insetBy(dx: inset, dy: inset)
        cavity.frame = inner
        cavity.cornerRadius = inner.width / 2
        liquidHost.frame = inner
        liquidHost.cornerRadius = inner.width / 2
        let w = inner.width, h = inner.height
        let amp = max(0.8, h * 0.045)
        for (l, lv, ph) in [(trailWave, trailValue, CGFloat(0.6)), (backWave, value, CGFloat(1.9)), (wave, value, CGFloat(0))] {
            l.frame = CGRect(x: 0, y: 0, width: w * 2, height: h)
            l.path = lv <= 0.001 ? nil : wavePath(width: w, height: h, level: lv, amp: lv >= 0.999 ? 0 : amp, phase: ph)
        }
        scroll(wave, width: w, duration: 2.4, reverse: false)
        scroll(backWave, width: w, duration: 3.4, reverse: true)
        scroll(trailWave, width: w, duration: 3.0, reverse: false)
        gloss.frame = CGRect(x: b.midX - d * 0.27, y: b.minY + d * 0.09, width: d * 0.54, height: d * 0.3)
        gloss.cornerRadius = d * 0.15
        rim.frame = bounds
        rim.lineWidth = max(0.7, d * 0.025)
        rim.path = UIBezierPath(ovalIn: b.insetBy(dx: rim.lineWidth / 2, dy: rim.lineWidth / 2)).cgPath
        warnRing.frame = bounds
        warnRing.lineWidth = max(1, d * 0.05)
        warnRing.path = UIBezierPath(ovalIn: b.insetBy(dx: -warnRing.lineWidth, dy: -warnRing.lineWidth)).cgPath
        CATransaction.commit()
        let low = value > 0 && value < 0.25
        if low, warnRing.animation(forKey: "pulse") == nil {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0.15
            a.toValue = 0.9
            a.duration = 0.5
            a.autoreverses = true
            a.repeatCount = .infinity
            warnRing.add(a, forKey: "pulse")
        } else if !low {
            warnRing.removeAnimation(forKey: "pulse")
        }
    }
}

/// Circular progress ring around a round glass button, Control Center style: a faint glass track with a white arc.
final class RingView: UIView {
    private let shape = CAShapeLayer()
    private let trackLayer = CAShapeLayer()
    private var lastValue: CGFloat = -1
    var lineWidth: CGFloat = 4

    init(color: UIColor) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        trackLayer.fillColor = UIColor.clear.cgColor
        trackLayer.strokeColor = UIColor(white: 1, alpha: 0.18).cgColor
        layer.addSublayer(trackLayer)
        shape.fillColor = UIColor.clear.cgColor
        shape.strokeColor = UIColor(white: 1, alpha: 0.93).cgColor
        shape.lineCap = .round
        shape.shadowColor = UIColor.white.cgColor
        shape.shadowOpacity = 0.35
        shape.shadowRadius = 2
        shape.shadowOffset = .zero
        layer.addSublayer(shape)
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Kept for callers; the arc is white (colour-carrying gauges use spheres).
    var color: UIColor = .white

    func set(_ v: CGFloat) {
        let nv = min(1, max(0, v))
        guard abs(nv - lastValue) > 0.004 else { return }
        lastValue = nv
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        shape.frame = bounds
        shape.lineWidth = lineWidth
        trackLayer.frame = bounds
        trackLayer.lineWidth = lineWidth
        let r = min(bounds.width, bounds.height) / 2 - lineWidth / 2
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        trackLayer.path = UIBezierPath(arcCenter: c, radius: r, startAngle: 0, endAngle: 2 * .pi, clockwise: true).cgPath
        let p = UIBezierPath()
        if lastValue > 0 {
            p.addArc(withCenter: c, radius: r, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * max(0, lastValue), clockwise: true)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = p.cgPath
        CATransaction.commit()
    }
}

/// Glossy coloured sphere (UIKit): radial shading, specular highlight and a glass rim — used wherever UIKit UI must
/// show a colour (swatches, element dots).
final class SphereView: UIView {
    private let body = CAGradientLayer()
    private let shade = CAGradientLayer()
    private let highlight = CAGradientLayer()
    private let rim = CAShapeLayer()

    var color: UIColor {
        didSet { applyColor() }
    }

    init(color: UIColor) {
        self.color = color
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        body.type = .radial
        body.startPoint = CGPoint(x: 0.35, y: 0.3)
        body.endPoint = CGPoint(x: 1.1, y: 1.1)
        shade.colors = [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(0.28).cgColor]
        highlight.colors = [UIColor.white.withAlphaComponent(0.85).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        rim.fillColor = UIColor.clear.cgColor
        rim.strokeColor = UIColor.white.withAlphaComponent(0.55).cgColor
        for l in [body, shade, highlight] { layer.addSublayer(l) }
        layer.addSublayer(rim)
        layer.shadowOpacity = 0.5
        layer.shadowOffset = .zero
        applyColor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func applyColor() {
        body.colors = [color.lighter(0.15).cgColor, color.cgColor, color.darker(0.25).cgColor]
        layer.shadowColor = color.cgColor
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = bounds
        let d = min(b.width, b.height)
        let circle = UIBezierPath(ovalIn: b).cgPath
        for l in [body, shade] {
            l.frame = b
            let m = CAShapeLayer()
            m.path = circle
            l.mask = m
        }
        highlight.frame = CGRect(x: b.midX - d * 0.275, y: b.minY + d * 0.08, width: d * 0.55, height: d * 0.32)
        highlight.cornerRadius = d * 0.16
        rim.frame = b
        rim.lineWidth = max(0.8, d * 0.04)
        rim.path = UIBezierPath(ovalIn: b.insetBy(dx: rim.lineWidth / 2, dy: rim.lineWidth / 2)).cgPath
        layer.shadowRadius = d * 0.18
    }
}
