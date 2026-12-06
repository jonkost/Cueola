import SwiftUI
import FlowmingoCore

/// One of the fifteen controls. Every one is the same size (Jon's rule:
/// buttons that belong together are the same size).
struct ControlButton: View {
    let control: Control
    let store: PrompterStore
    let height: Double
    var onAsk: (Prompter.Ask) -> Void = { _ in }

    @State private var holding = false

    var body: some View {
        let face = store.face(control)
        let lit: ControlFace.Lit = face.held ? .on : face.lit
        Group {
            if control.isHold {
                label(face, lit: lit)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if !holding { holding = true; store.press(control, down: true) }
                        }
                        .onEnded { _ in
                            holding = false
                            store.press(control, down: false)
                        })
            } else if control.isReadout {
                label(face, lit: lit)
            } else {
                Button {
                    if let ask = store.press(control) { onAsk(ask) }
                } label: {
                    label(face, lit: lit)
                }
                .buttonStyle(ControlButtonStyle(lit: lit, rolling: control == .play && store.rolling))
            }
        }
        .help(control.does + (control.key.isEmpty ? "" : "  Key: \(control.key)"))
        .accessibilityLabel(face.label)
        .accessibilityHint(control.does)
    }

    private func label(_ face: ControlFace, lit: ControlFace.Lit) -> some View {
        VStack(spacing: 6) {
            if control.isReadout {
                Text(face.value)
                    .font(.system(size: height * 0.34, weight: .semibold).monospacedDigit())
                    .contentTransition(.numericText())
            } else {
                Image(systemName: face.symbol)
                    .font(.system(size: height * 0.28, weight: .medium))
                    .frame(height: height * 0.36)
            }
            Text(face.label)
                .font(.system(size: max(11, height * 0.16), weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(Rectangle())
        .modifier(HoldFace(active: control.isHold || control.isReadout, lit: lit, pressed: holding))
    }
}

/// Colors for a lit control. `on` (a mode that is on) is the system blue;
/// `air` (the talent can see it) is yellow, the website's tally color.
enum ControlColors {
    static func fill(_ lit: ControlFace.Lit, pressed: Bool, rolling: Bool = false) -> Color {
        switch lit {
        case .air: return Color(red: 1.0, green: 0.8, blue: 0.0).opacity(pressed ? 0.8 : 1)
        case .on: return Color.accentColor.opacity(pressed ? 0.35 : 0.25)
        case .off:
            if rolling { return Color.green.opacity(pressed ? 0.35 : 0.25) }
            return Color.primary.opacity(pressed ? 0.16 : 0.08)
        }
    }

    static func ink(_ lit: ControlFace.Lit, rolling: Bool = false) -> Color {
        switch lit {
        case .air: return .black
        case .on: return .accentColor
        case .off: return rolling ? .green : .primary
        }
    }

    static let corner = 12.0
}

struct ControlButtonStyle: ButtonStyle {
    let lit: ControlFace.Lit
    var rolling = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(ControlColors.ink(lit, rolling: rolling))
            .background(ControlColors.fill(lit, pressed: configuration.isPressed, rolling: rolling),
                        in: RoundedRectangle(cornerRadius: ControlColors.corner, style: .continuous))
    }
}

/// The hold buttons and the Speed readout are not Buttons (a Button cannot
/// tell when a finger lets go), so they paint the same face by hand.
private struct HoldFace: ViewModifier {
    let active: Bool
    let lit: ControlFace.Lit
    let pressed: Bool

    func body(content: Content) -> some View {
        if active {
            content
                .foregroundStyle(ControlColors.ink(lit))
                .background(ControlColors.fill(lit, pressed: pressed),
                            in: RoundedRectangle(cornerRadius: ControlColors.corner, style: .continuous))
        } else {
            content
        }
    }
}
