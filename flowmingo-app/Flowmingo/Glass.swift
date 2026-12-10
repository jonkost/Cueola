import SwiftUI

/// Apple's Liquid Glass, the material iPadOS 26 and macOS 26 draw their own
/// controls with. Flowmingo follows the same rules as Outrangutan: everyday
/// controls are clear glass, the one main action (Play) is solid color, and a
/// big button's corners are a quarter of its height, never a capsule. On
/// older systems the same views draw a plain tinted fill.
extension View {
    @ViewBuilder
    func glassSurface<S: Shape>(tint: Color? = nil, interactive: Bool = false, in shape: S) -> some View {
        if #available(iOS 26, macOS 26, *) {
            self.glassEffect(GlassLook.glass(tint: tint, interactive: interactive), in: shape)
        } else {
            self.background((tint ?? Color.primary).opacity(tint == nil ? 0.1 : 0.35), in: shape)
        }
    }
}

enum GlassLook {
    @available(iOS 26, macOS 26, *)
    static func glass(tint: Color?, interactive: Bool) -> Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }

    /// Flowmingo's pink, from the app icon.
    static let flamingo = Color(red: 0.93, green: 0.29, blue: 0.60)
    /// The roll color: Play, and the picture's rim while it rolls.
    static let roll = Color(red: 0.19, green: 0.78, blue: 0.35)
    /// The website's tally yellow: the talent can see it.
    static let air = Color(red: 1.0, green: 0.8, blue: 0.0)
}

/// Groups glass views that sit near each other, so the system can blend and
/// morph them as one. Plain grouping on older systems.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26, macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

/// The operator screen's backdrop: near black, with a soft glow of the app's
/// pink under the controls, so the glass has something to catch.
struct FlowmingoBackdrop: View {
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [GlassLook.flamingo.opacity(0.32), GlassLook.flamingo.opacity(0)],
                           center: UnitPoint(x: 0.5, y: 1.1), startRadius: 0, endRadius: 900)
            RadialGradient(colors: [Color(red: 0.45, green: 0.16, blue: 0.55).opacity(0.22), .clear],
                           center: UnitPoint(x: 1.0, y: 0.0), startRadius: 0, endRadius: 700)
        }
        .ignoresSafeArea()
    }
}
