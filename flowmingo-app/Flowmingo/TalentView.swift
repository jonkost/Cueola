import SwiftUI
import FlowmingoCore

/// What the talent reads. Laid out on a canvas 1920 points wide and scaled
/// to the screen it is on, so a monitor, the iPad and the operator's little
/// picture all wrap the words at the same places.
struct TalentView: View {
    static let canvasWidth = 1920.0

    let store: PrompterStore
    let role: PrompterStore.TalentRole

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / Self.canvasWidth
            let readY = geo.size.height * store.readLine
            ZStack(alignment: .topLeading) {
                Color.black
                // The words are far taller than the screen. Pin their top to
                // the screen's top, then move them; the screen clips the rest.
                ScriptColumn(store: store, role: role, scale: s, width: geo.size.width)
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(FollowPosition(store: store, scale: s, readY: readY))
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                ReadLineMarker(scale: s, readY: readY, width: geo.size.width)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                TalentOverlays(store: store, scale: s)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .scaleEffect(x: store.mirror ? -1 : 1, y: 1)
        }
        .background(Color.black)
    }
}

/// Moves the words so the read line sits on the prompter's position. Only
/// this redraws every frame; the words inside are laid out once.
private struct FollowPosition: ViewModifier {
    let store: PrompterStore
    let scale: Double
    let readY: Double

    func body(content: Content) -> some View {
        content.offset(y: readY - store.position * scale)
    }
}

/// Where each row starts, measured on the screen.
private struct ScriptLayout: Equatable {
    var tops: [Int: Double] = [:]
    var height: Double = 0
}

private struct ScriptLayoutKey: PreferenceKey {
    static let defaultValue = ScriptLayout()
    static func reduce(value: inout ScriptLayout, nextValue: () -> ScriptLayout) {
        let next = nextValue()
        value.tops.merge(next.tops) { $1 }
        value.height = max(value.height, next.height)
    }
}

private struct ScriptColumn: View {
    let store: PrompterStore
    let role: PrompterStore.TalentRole
    let scale: Double
    let width: Double

    var body: some View {
        let rows = store.rows
        let size = store.textSize
        VStack(alignment: .leading, spacing: 90 * scale) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                VStack(alignment: .leading, spacing: 14 * scale) {
                    if !row.title.isEmpty {
                        Text(row.title)
                            .font(.system(size: 34 * scale, weight: .bold))
                            .tracking(2 * scale)
                            .foregroundStyle(Color(red: 0.35, green: 0.8, blue: 1.0))
                    }
                    Text(TalentText.styled(row.text, size: size * scale))
                        .lineSpacing(size * 0.16 * scale)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .background(GeometryReader { g in
                    Color.clear.preference(key: ScriptLayoutKey.self,
                                           value: ScriptLayout(tops: [index: g.frame(in: .named("script")).minY]))
                })
            }
        }
        .padding(.leading, 170 * scale)
        .padding(.trailing, 120 * scale)
        .frame(width: width, alignment: .leading)
        .background(GeometryReader { g in
            Color.clear.preference(key: ScriptLayoutKey.self, value: ScriptLayout(height: g.size.height))
        })
        .coordinateSpace(.named("script"))
        .onPreferenceChange(ScriptLayoutKey.self) { layout in
            report(layout, size: size)
        }
    }

    private func report(_ layout: ScriptLayout, size: Double) {
        guard scale > 0 else { return }
        let tops = layout.tops.keys.sorted().map { layout.tops[$0]! / scale }
        // The last line can come up to the read line, no further.
        let end = max(0, layout.height / scale - size * 1.2)
        MainActor.assumeIsolated {
            store.layout(rowTops: tops, end: end, from: role)
        }
    }
}

/// The words, with directions in [square brackets] smaller and dimmer: the
/// talent sees them but does not read them aloud.
enum TalentText {
    static func styled(_ text: String, size: Double) -> AttributedString {
        var out = AttributedString()
        var chunk = ""
        var inside = false
        func flush() {
            guard !chunk.isEmpty else { return }
            var part = AttributedString(chunk)
            if inside {
                part.font = .system(size: size * 0.62, weight: .medium).italic()
                part.foregroundColor = Color(white: 0.62)
            } else {
                part.font = .system(size: size, weight: .semibold)
            }
            out += part
            chunk = ""
        }
        for ch in text {
            if ch == "[" { flush(); inside = true }
            chunk.append(ch)
            if ch == "]" { flush(); inside = false }
        }
        flush()
        return out
    }
}

private struct ReadLineMarker: View {
    let scale: Double
    let readY: Double
    let width: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: width, height: max(1, 3 * scale))
                .offset(y: readY - 1.5 * scale)
            Image(systemName: "arrowtriangle.right.fill")
                .font(.system(size: 64 * scale))
                .foregroundStyle(Color(red: 1.0, green: 0.8, blue: 0.0))
                .offset(x: 52 * scale, y: readY - 38 * scale)
        }
        .allowsHitTesting(false)
    }
}

/// The clock, the wrap countdown, the message and the Standby slate.
private struct TalentOverlays: View {
    let store: PrompterStore
    let scale: Double

    var body: some View {
        ZStack {
            if store.slateOn {
                Color.black
                Text("STANDBY")
                    .font(.system(size: 220 * scale, weight: .heavy))
                    .tracking(12 * scale)
                    .foregroundStyle(.white)
            }
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if store.wrapEnds != nil || store.clockOn {
                        TimelineView(.periodic(from: .now, by: 0.25)) { context in
                            corner(now: context.date)
                        }
                    }
                }
                .padding(40 * scale)
                Spacer()
                if let words = store.message {
                    Text(words)
                        .font(.system(size: 76 * scale, weight: .bold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 56 * scale)
                        .padding(.vertical, 30 * scale)
                        .background(Color(red: 1.0, green: 0.8, blue: 0.0),
                                    in: RoundedRectangle(cornerRadius: 28 * scale, style: .continuous))
                        .padding(.horizontal, 80 * scale)
                        .padding(.bottom, 60 * scale)
                }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func corner(now: Date) -> some View {
        if let left = store.wrapEnds.map({ max(0, $0.timeIntervalSince(now)) }) {
            let urgent = left <= 30
            Text("WRAP  " + Prompter.minutesSeconds(left))
                .font(.system(size: 72 * scale, weight: .heavy).monospacedDigit())
                .foregroundStyle(urgent ? .white : .black)
                .padding(.horizontal, 36 * scale)
                .padding(.vertical, 16 * scale)
                .background(urgent ? Color.red : Color(red: 1.0, green: 0.8, blue: 0.0),
                            in: RoundedRectangle(cornerRadius: 22 * scale, style: .continuous))
        } else {
            Text(now, format: .dateTime.hour().minute().second())
                .font(.system(size: 64 * scale, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 32 * scale)
                .padding(.vertical, 14 * scale)
                .background(Color.white.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 22 * scale, style: .continuous))
        }
    }
}
