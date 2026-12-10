import SwiftUI
import FlowmingoCore

/// One of the fifteen controls. Every one is the same size (Jon's rule:
/// buttons that belong together are the same size). Clear glass, with the
/// corners a quarter of the height; Play is solid green, a mode that is on
/// turns blue, and anything the talent can see turns tally yellow.
struct ControlButton: View {
    let control: Control
    let store: PrompterStore
    let height: Double
    /// Icon beside the word (short rows), not over it.
    var inline = false
    var onAsk: (Prompter.Ask) -> Void = { _ in }

    @State private var holding = false

    var body: some View {
        let face = store.face(control)
        let lit: ControlFace.Lit = face.held ? .on : face.lit
        Group {
            if control.isHold {
                label(face, lit: lit, pressed: holding)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !holding { holding = true; store.press(control, down: true) }
                        }
                        .onEnded { _ in
                            holding = false
                            store.press(control, down: false)
                        })
            } else if control.isReadout {
                label(face, lit: lit, pressed: false)
            } else {
                Button {
                    if let ask = store.press(control) { onAsk(ask) }
                } label: {
                    label(face, lit: lit, pressed: false)
                }
                .buttonStyle(PressStyle())
            }
        }
        .help(control.does + (control.key.isEmpty ? "" : "  Key: \(control.key)"))
        .accessibilityLabel(face.label)
        .accessibilityHint(control.does)
    }

    private func label(_ face: ControlFace, lit: ControlFace.Lit, pressed: Bool) -> some View {
        let paint = ControlPaint(control: control, lit: lit, rolling: store.rolling)
        let shape = RoundedRectangle(cornerRadius: ControlPaint.corner(height), style: .continuous)
        return Group {
            if inline { inlineFace(face, paint: paint) } else { stackedFace(face, paint: paint) }
        }
        .foregroundStyle(paint.ink)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(shape)
        .modifier(ControlSurface(paint: paint, shape: shape, pressed: pressed))
    }

    /// Icon beside the word, for the short upright rows.
    private func inlineFace(_ face: ControlFace, paint: ControlPaint) -> some View {
        HStack(spacing: 8) {
            if control.isReadout {
                Text(face.value)
                    .font(.system(size: height * 0.44, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
            } else {
                Image(systemName: face.symbol)
                    .font(.system(size: height * 0.34, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .contentTransition(.symbolEffect(.replace))
            }
            Text(face.label)
                .font(.system(size: max(12, height * 0.3), weight: .medium))
                .foregroundStyle(paint.solid ? AnyShapeStyle(paint.ink) : AnyShapeStyle(paint.ink.opacity(0.8)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 8)
    }

    /// Icon over the word.
    private func stackedFace(_ face: ControlFace, paint: ControlPaint) -> some View {
        VStack(spacing: height * 0.07) {
            if control.isReadout {
                Text(face.value)
                    .font(.system(size: height * 0.36, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
                    .frame(height: height * 0.4)
            } else {
                Image(systemName: face.symbol)
                    .font(.system(size: height * 0.27, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(height: height * 0.4)
            }
            Text(face.label)
                .font(.system(size: max(11, height * 0.155), weight: .medium))
                .foregroundStyle(paint.solid ? AnyShapeStyle(paint.ink) : AnyShapeStyle(paint.ink.opacity(0.8)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 4)
    }
}

/// How one control is painted right now.
struct ControlPaint {
    /// A solid button (Play, or something on air), not glass.
    var solid: Bool
    var fill: Color?
    var ink: Color

    init(control: Control, lit: ControlFace.Lit, rolling: Bool) {
        switch (control, lit) {
        case (_, .air):
            solid = true; fill = GlassLook.air; ink = .black
        case (.play, _):
            solid = true; fill = GlassLook.roll; ink = .white
        case (_, .on):
            solid = false; fill = .accentColor; ink = .white
        default:
            solid = false; fill = nil; ink = .primary
        }
        _ = rolling
    }

    /// A quarter of the height, like Apple's push button scaled up.
    static func corner(_ height: Double) -> Double { (height / 4).rounded() }
}

/// Glass for the everyday controls, solid color for Play and anything on air.
private struct ControlSurface: ViewModifier {
    let paint: ControlPaint
    let shape: RoundedRectangle
    let pressed: Bool

    func body(content: Content) -> some View {
        Group {
            if paint.solid, let fill = paint.fill {
                content.background(fill, in: shape)
            } else {
                content.glassSurface(tint: paint.fill, interactive: true, in: shape)
            }
        }
        .opacity(pressed ? 0.75 : 1)
        .scaleEffect(pressed ? 0.97 : 1)
        .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

/// A Button's press, drawn the same way as a held control's.
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// The corner every control uses, kept for the other screens.
enum ControlColors {
    static let corner = 16.0
}
