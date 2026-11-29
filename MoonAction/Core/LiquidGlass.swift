import SwiftUI

/// Native iOS 26 Liquid Glass for SwiftUI views (falls back to a frosted material on older systems).
/// `tint` colours the glass (e.g. card kinds), `interactive` adds the native press response on buttons.
struct LiquidGlass<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive = false

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            // Dark glass over the 3D arena keeps white HUD text readable.
            content.glassEffect(glass, in: shape).environment(\.colorScheme, .dark)
        } else {
            content
                .background(.ultraThinMaterial.opacity(0.85), in: shape)
                .background((tint ?? .clear).opacity(0.35), in: shape)
                .overlay(shape.stroke(.white.opacity(0.16), lineWidth: 0.6))
        }
    }

    @available(iOS 26.0, *)
    private var glass: SwiftUI.Glass {
        var g = SwiftUI.Glass.regular
        if let tint { g = g.tint(tint.opacity(0.55)) }
        if interactive { g = g.interactive() }
        return g
    }
}

extension View {
    /// Liquid Glass in a rounded rectangle.
    func lg(_ radius: CGFloat = 16, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: interactive))
    }

    /// Liquid Glass capsule / circle.
    func lgCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: Capsule(), tint: tint, interactive: interactive))
    }

    func lgCircle(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: Circle(), tint: tint, interactive: interactive))
    }
}
