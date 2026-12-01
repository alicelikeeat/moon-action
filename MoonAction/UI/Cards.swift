import UIKit

/// Minimal card faces: dark glass-like base, a thin colored edge, a single SF Symbol glyph.
@MainActor
enum CardArt {
    private static var cache: [String: UIImage] = [:]

    struct Style {
        let color: UIColor
        let symbol: String
        let fallback: String
        let labelKey: String
    }

    static func style(_ card: Card) -> Style {
        switch card.kind {
        case .strike: return Style(color: Theme.strike, symbol: "figure.boxing", fallback: "hand.raised.fill", labelKey: "kind.strike")
        case .blast: return Style(color: Theme.blast, symbol: "dot.radiowaves.right", fallback: "smallcircle.filled.circle", labelKey: "kind.blast")
        case .special: return Style(color: Theme.special, symbol: "sparkles", fallback: "sparkles", labelKey: "kind.special")
        case .ultimate: return Style(color: Theme.ultimate, symbol: "flame.fill", fallback: "flame.fill", labelKey: "kind.ultimate")
        case .eclipse: return Style(color: Theme.accent, symbol: "moon.fill", fallback: "moon.fill", labelKey: "kind.team")
        case .effect:
            switch card.effect {
            case .heal: return Style(color: Theme.effect, symbol: "cross.fill", fallback: "cross.fill", labelKey: "kind.heal")
            case .barrier: return Style(color: UIColor(hex: 0x8FD0FF), symbol: "shield.fill", fallback: "shield.fill", labelKey: "kind.barrier")
            case .powerUp: return Style(color: UIColor(hex: 0xFF9F6B), symbol: "arrow.up.forward", fallback: "arrow.up", labelKey: "kind.power")
            case .energy: return Style(color: Theme.energy, symbol: "bolt.fill", fallback: "bolt.fill", labelKey: "kind.energy")
            case .curse: return Style(color: UIColor(hex: 0xD49BFF), symbol: "eye.fill", fallback: "eye.fill", labelKey: "kind.curse")
            case .none: return Style(color: .gray, symbol: "questionmark", fallback: "questionmark", labelKey: "")
            }
        }
    }

    /// Sphere geometry inside a card-sized image (shared with `CardView` for the hint ring).
    static func sphereRect(in size: CGSize) -> CGRect {
        let d = size.width * 0.9
        return CGRect(x: (size.width - d) / 2, y: size.width * 0.05, width: d, height: d)
    }

    /// The card face is a glossy sphere in the kind's colour (KFC-button style): radial body, dark terminator,
    /// specular cap, glass rim and the kind glyph in white. Transparent around it; the name sits below.
    static func image(_ card: Card, size: CGSize = CGSize(width: 90, height: 126)) -> UIImage {
        let key = "\(card.id)-\(Int(size.width))-sphere"
        if let c = cache[key] { return c }
        let st = style(card)
        let premium = card.kind == .ultimate || card.kind == .eclipse
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let c = ctx.cgContext
            let r = sphereRect(in: size)
            let cs = CGColorSpaceCreateDeviceRGB()
            // glow
            c.saveGState()
            c.setShadow(offset: CGSize(width: 0, height: 3), blur: r.width * 0.18, color: st.color.withAlphaComponent(0.7).cgColor)
            c.setFillColor(st.color.cgColor)
            c.fillEllipse(in: r)
            c.restoreGState()
            c.saveGState()
            c.addEllipse(in: r)
            c.clip()
            let body = CGGradient(colorsSpace: cs, colors: [st.color.lighter(0.35).cgColor, st.color.cgColor,
                                                            st.color.darker(0.45).cgColor] as CFArray, locations: [0, 0.55, 1])!
            let lc = CGPoint(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.3)
            c.drawRadialGradient(body, startCenter: lc, startRadius: 0, endCenter: CGPoint(x: r.midX, y: r.midY),
                                 endRadius: r.width * 0.62, options: [.drawsAfterEndLocation])
            // bounce light from below
            let bounce = CGGradient(colorsSpace: cs, colors: [st.color.lighter(0.25).withAlphaComponent(0.55).cgColor,
                                                              st.color.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
            let bc = CGPoint(x: r.midX, y: r.maxY + r.height * 0.05)
            c.drawRadialGradient(bounce, startCenter: bc, startRadius: 0, endCenter: bc, endRadius: r.width * 0.45, options: [])
            c.restoreGState()
            // specular cap
            let cap = CGRect(x: r.midX - r.width * 0.28, y: r.minY + r.height * 0.07, width: r.width * 0.56, height: r.height * 0.32)
            c.saveGState()
            c.addEllipse(in: cap)
            c.clip()
            let spec = CGGradient(colorsSpace: cs, colors: [UIColor.white.withAlphaComponent(0.85).cgColor,
                                                            UIColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(spec, start: CGPoint(x: cap.midX, y: cap.minY), end: CGPoint(x: cap.midX, y: cap.maxY), options: [])
            c.restoreGState()
            // rim
            let rimW: CGFloat = premium ? 2 : 1.2
            c.setStrokeColor((premium ? Theme.accent : UIColor.white.withAlphaComponent(0.55)).cgColor)
            c.setLineWidth(rimW)
            c.strokeEllipse(in: r.insetBy(dx: rimW / 2, dy: rimW / 2))
            // glyph
            let sym = UIImage(systemName: st.symbol) != nil ? st.symbol : st.fallback
            if let glyph = UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: r.width * 0.3, weight: .bold))?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                c.setShadow(offset: CGSize(width: 0, height: 1), blur: 2, color: UIColor.black.withAlphaComponent(0.5).cgColor)
                glyph.draw(at: CGPoint(x: r.midX - glyph.size.width / 2, y: r.midY - glyph.size.height / 2))
            }
        }
        cache[key] = img
        return img
    }
}

/// A hand card: a glossy sphere in the kind colour, cost badge, name below; tap to play.
final class CardView: UIControl {
    private let art = UIImageView()
    private let name = UILabel()
    private let kind = UILabel()
    private let badge = UIView()
    private let cost = UILabel()
    private let dim = UIView()
    private let hintBorder = UIView()
    private let linkIcon = UIImageView(image: UIImage(systemName: "link", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)))
    private let chaseTag = UILabel()
    private var hintKey = ""
    private(set) var card: Card?
    private var key = ""
    var onPlay: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 4)

        art.contentMode = .scaleToFill
        art.clipsToBounds = false
        addSubview(art)

        kind.font = Glass.font(8, .semibold)
        kind.textAlignment = .center
        addSubview(kind)

        name.font = Glass.font(11, .semibold)
        name.textColor = .white
        name.numberOfLines = 2
        name.textAlignment = .center
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.7
        addSubview(name)

        badge.backgroundColor = UIColor(hex: 0x0E1018).withAlphaComponent(0.75)
        badge.layer.cornerRadius = 10
        badge.layer.borderWidth = 1
        addSubview(badge)
        cost.font = Glass.mono(11, .bold)
        cost.textColor = .white
        cost.textAlignment = .center
        addSubview(cost)

        dim.backgroundColor = .clear
        dim.isHidden = true
        addSubview(dim)
        hintBorder.isUserInteractionEnabled = false

        hintBorder.layer.borderWidth = 2
        hintBorder.layer.borderColor = Theme.energy.cgColor
        hintBorder.isHidden = true
        addSubview(hintBorder)
        linkIcon.tintColor = Theme.ink
        linkIcon.backgroundColor = Theme.energy
        linkIcon.contentMode = .center
        linkIcon.layer.cornerRadius = 8
        linkIcon.clipsToBounds = true
        linkIcon.isHidden = true
        addSubview(linkIcon)
        chaseTag.font = Glass.font(9, .bold)
        chaseTag.textColor = Theme.ink
        chaseTag.backgroundColor = Theme.accent
        chaseTag.textAlignment = .center
        chaseTag.layer.cornerRadius = 7
        chaseTag.clipsToBounds = true
        chaseTag.isHidden = true
        addSubview(chaseTag)
        for v in [art, name, kind, badge, cost, dim, linkIcon, chaseTag] {
            v.isUserInteractionEnabled = false
            v.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            art.leadingAnchor.constraint(equalTo: leadingAnchor),
            art.trailingAnchor.constraint(equalTo: trailingAnchor),
            art.topAnchor.constraint(equalTo: topAnchor),
            art.bottomAnchor.constraint(equalTo: bottomAnchor),
            dim.leadingAnchor.constraint(equalTo: leadingAnchor),
            dim.trailingAnchor.constraint(equalTo: trailingAnchor),
            dim.topAnchor.constraint(equalTo: topAnchor),
            dim.bottomAnchor.constraint(equalTo: bottomAnchor),
            name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            name.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            name.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
            kind.centerXAnchor.constraint(equalTo: centerXAnchor),
            kind.bottomAnchor.constraint(equalTo: name.topAnchor, constant: -1),
            badge.widthAnchor.constraint(equalToConstant: 20),
            badge.heightAnchor.constraint(equalToConstant: 20),
            badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            badge.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            cost.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            cost.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            linkIcon.widthAnchor.constraint(equalToConstant: 16),
            linkIcon.heightAnchor.constraint(equalToConstant: 16),
            linkIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            linkIcon.topAnchor.constraint(equalTo: topAnchor, constant: 7),
            chaseTag.heightAnchor.constraint(equalToConstant: 14),
            chaseTag.widthAnchor.constraint(greaterThanOrEqualToConstant: 32),
            chaseTag.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            chaseTag.topAnchor.constraint(equalTo: topAnchor, constant: 8),
        ])
        addTarget(self, action: #selector(down), for: .touchDown)
        addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let r = CardArt.sphereRect(in: bounds.size).insetBy(dx: -3, dy: -3)
        hintBorder.frame = r
        hintBorder.layer.cornerRadius = r.width / 2
    }

    @objc private func down() {
        UIView.animate(withDuration: 0.08) { self.art.transform = CGAffineTransform(scaleX: 0.95, y: 0.95) }
        onPlay?()
    }

    @objc private func up() {
        UIView.animate(withDuration: 0.12) { self.art.transform = .identity }
    }

    func show(_ card: Card?, affordable: Bool, animateIn: Bool = true) {
        let k = "\(card?.id ?? "-")|\(affordable)"
        guard k != key else { return }
        let changed = key.split(separator: "|").first.map(String.init) != (card?.id ?? "-")
        key = k
        self.card = card
        guard let card else {
            art.image = nil
            art.backgroundColor = nil
            name.text = nil
            kind.text = nil
            badge.isHidden = true
            cost.isHidden = true
            art.alpha = 1
            layer.removeAnimation(forKey: "glow")
            return
        }
        let st = CardArt.style(card)
        art.backgroundColor = nil
        art.image = CardArt.image(card)
        name.text = card.name.s
        kind.textColor = st.color
        Glass.setCaption(kind, L(st.labelKey))
        let free = card.kind == .ultimate || card.kind == .eclipse
        badge.isHidden = free
        cost.isHidden = free
        badge.layer.borderColor = st.color.withAlphaComponent(0.8).cgColor
        cost.text = "\(card.cost)"
        let restAlpha: CGFloat = affordable ? 1 : 0.42
        art.alpha = restAlpha
        name.alpha = affordable ? 1 : 0.6
        if free {
            layer.shadowColor = Theme.accent.cgColor
            layer.shadowOpacity = 0.8
            let a = CABasicAnimation(keyPath: "shadowRadius")
            a.fromValue = 4
            a.toValue = 12
            a.duration = 0.7
            a.autoreverses = true
            a.repeatCount = .infinity
            layer.add(a, forKey: "glow")
        } else {
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.35
            layer.removeAnimation(forKey: "glow")
        }
        if changed && animateIn {
            art.alpha = 0
            transform = restTransform.translatedBy(x: 30, y: 0)
            UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0) {
                self.art.alpha = restAlpha
                self.transform = self.restTransform
            }
        }
    }

    /// Chain / chase hints. Chain = colored border + link glyph; chase = text tag (takes priority).
    /// Both live on the right edge so the cost badge (top-left) stays readable.
    func setHint(chain: Bool, chase: Bool) {
        let k = "\(chain)|\(chase)"
        guard k != hintKey else { return }
        hintKey = k
        hintBorder.isHidden = !(chain || chase)
        hintBorder.layer.borderColor = (chase ? Theme.accent : Theme.energy).cgColor
        chaseTag.isHidden = !chase
        chaseTag.text = " " + L("card.chase") + " "
        linkIcon.isHidden = !chain || chase
    }

    /// Resting transform (fan tilt), restored after draw animations.
    var restTransform: CGAffineTransform = .identity {
        didSet { transform = restTransform }
    }

    /// Fly-off animation when the card is played.
    func playAnimation() {
        guard let snap = art.snapshotView(afterScreenUpdates: false), let sv = superview else { return }
        snap.frame = convert(art.frame, to: sv)
        sv.addSubview(snap)
        UIView.animate(withDuration: 0.32, delay: 0, options: [.curveEaseOut]) {
            snap.transform = CGAffineTransform(translationX: 0, y: -90).scaledBy(x: 1.15, y: 1.15)
            snap.alpha = 0
        } completion: { _ in snap.removeFromSuperview() }
    }
}
