import SwiftUI
import FlowmingoCore
#if os(macOS)
import AppKit
#endif

/// What the talent reads, drawn to the website's talent screen: the same
/// themes, text size, line height, widths, read line, row headings, clock,
/// question card, wrap, slates and NEXT and HOLDING chips.
///
/// Laid out on a canvas 1920 points wide (the website's pixels on a 1080p
/// monitor) and scaled to the screen it is on, so a monitor, the iPad and
/// the operator's picture break lines alike.
struct TalentView: View {
    static let canvasWidth = 1920.0

    let store: PrompterStore
    let role: PrompterStore.TalentRole

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / Self.canvasWidth
            let canvasHeight = geo.size.height / max(s, 0.0001)
            let readY = geo.size.height * store.readLine
            let theme = store.theme
            ZStack(alignment: .topLeading) {
                theme.backdrop
                // The words are far taller than the screen. Pin their top to
                // the screen's top, then move them; the screen clips the rest.
                ScriptColumn(store: store, role: role, scale: s, width: geo.size.width, theme: theme)
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(FollowPosition(store: store, scale: s, readY: readY))
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                ReadLine(scale: s, readY: readY, width: geo.size.width, color: theme.accent, thick: theme.thickLine)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                TalentOverlays(store: store, theme: theme)
                    .frame(width: Self.canvasWidth, height: canvasHeight)
                    .scaleEffect(s, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .scaleEffect(x: store.mirror ? -1 : 1, y: 1)
            .modifier(HandScroll(store: store, scale: s))
        }
        .background(store.theme.bg)
    }
}

/// The website's nine talent themes, with the same colors.
struct TalentTheme: Equatable {
    var name: String
    var label: String
    var bg: Color
    var text: Color
    var accent: Color
    /// The website paints a few themes with a soft glow from a top corner.
    var glow: (center: UnitPoint, colors: [Color])?
    var light: Bool { name == "white" }
    var thickLine: Bool { ["koala", "flamingo", "outrangutan"].contains(name) }

    static func == (a: TalentTheme, b: TalentTheme) -> Bool { a.name == b.name }

    static let all: [TalentTheme] = [
        TalentTheme(name: "warm", label: "Honey", bg: Color(hex: 0x0C0A03), text: Color(hex: 0xFDF6E3), accent: Color(hex: 0xFFC400)),
        TalentTheme(name: "cool", label: "Glacier", bg: Color(hex: 0x08090F), text: Color(hex: 0xD6E8F0), accent: Color(hex: 0x7EB8C8)),
        TalentTheme(name: "white", label: "Polar Bear", bg: .white, text: .black, accent: Color(hex: 0xE50000)),
        TalentTheme(name: "green", label: "Eucalyptus", bg: Color(hex: 0x040D05), text: Color(hex: 0xE8F5D5), accent: Color(hex: 0x7DDB33)),
        TalentTheme(name: "koala", label: "Koala", bg: Color(hex: 0x1F1F1E), text: .white, accent: .white,
                    glow: (UnitPoint(x: 0.18, y: 0), [Color(hex: 0x0F2722), Color(hex: 0x0A1622), Color(hex: 0x070A12)])),
        TalentTheme(name: "panda", label: "Planda Bear", bg: .black, text: .white, accent: .white),
        TalentTheme(name: "flamingo", label: "Flowmingo", bg: Color(hex: 0x330512), text: .white, accent: Color(hex: 0xDE4B9A),
                    glow: (UnitPoint(x: 0.82, y: 0), [Color(hex: 0x2A0F24), Color(hex: 0x160A1C), Color(hex: 0x080611)])),
        TalentTheme(name: "outrangutan", label: "Outrangutan", bg: Color(hex: 0x0C0906), text: .white, accent: Color(hex: 0xFF6A00)),
        TalentTheme(name: "prepbear", label: "PrepBear", bg: Color(hex: 0x080912), text: .white, accent: Color(hex: 0xEECA57)),
    ]

    static func named(_ name: String) -> TalentTheme { all.first { $0.name == name } ?? all[1] }

    /// The overlays' glass: the theme's own background, see-through.
    var overlayFill: Color { light ? Color(hex: 0xEDEDED) : bg.opacity(0.94) }
    var overlayInk: Color { light ? .black : text }

    @ViewBuilder var backdrop: some View {
        if let glow {
            Rectangle().fill(EllipticalGradient(stops: [
                .init(color: glow.colors[0], location: 0),
                .init(color: glow.colors[1], location: 0.45),
                .init(color: glow.colors[2], location: 1),
            ], center: glow.center, startRadiusFraction: 0, endRadiusFraction: 1.1))
        } else if name == "outrangutan" {
            ZStack { bg; accent.opacity(0.04) }
        } else {
            bg
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    static let ptRed = Color(hex: 0xF05252)
    static let ptYellow = Color(hex: 0xF5C842)
    static let ptGreen = Color(hex: 0x3DD590)
}

extension Look.Align {
    var text: TextAlignment { self == .left ? .leading : self == .right ? .trailing : .center }
    var frame: Alignment { self == .left ? .leading : self == .right ? .trailing : .center }
    var horizontal: HorizontalAlignment { self == .left ? .leading : self == .right ? .trailing : .center }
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

/// Where each row starts, where it lands for a cue, and the STOP lines,
/// measured on the screen.
private struct ScriptLayout: Equatable {
    var tops: [Int: Double] = [:]
    var lands: [Int: Double] = [:]
    var stops: [String: Double] = [:]
    var height: Double = 0
}

private struct ScriptLayoutKey: PreferenceKey {
    static let defaultValue = ScriptLayout()
    static func reduce(value: inout ScriptLayout, nextValue: () -> ScriptLayout) {
        let next = nextValue()
        value.tops.merge(next.tops) { $1 }
        value.lands.merge(next.lands) { $1 }
        value.stops.merge(next.stops) { $1 }
        value.height = max(value.height, next.height)
    }
}

/// Reports where a piece of the script is, in the script's own space.
private struct Measure: ViewModifier {
    let make: (CGRect) -> ScriptLayout
    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            Color.clear.preference(key: ScriptLayoutKey.self, value: make(g.frame(in: .named("script"))))
        })
    }
}

private struct ScriptColumn: View {
    let store: PrompterStore
    let role: PrompterStore.TalentRole
    let scale: Double
    let width: Double
    let theme: TalentTheme

    var body: some View {
        let rows = store.rows
        let look = store.look
        let size = look.size * scale
        let live = store.liveRow
        VStack(alignment: look.align.horizontal, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                RowView(row: row, index: index, size: size, theme: theme, align: look.align,
                        live: live != nil && row.number == live)
                    .modifier(Measure { ScriptLayout(tops: [index: $0.minY]) })
            }
            // Room under the last row, so it can reach the read line.
            Color.clear.frame(height: size * 2)
        }
        .frame(width: look.columnWidth * scale)
        .frame(width: width)
        .background(GeometryReader { g in
            Color.clear.preference(key: ScriptLayoutKey.self, value: ScriptLayout(height: g.size.height))
        })
        .coordinateSpace(.named("script"))
        .onPreferenceChange(ScriptLayoutKey.self) { layout in
            report(layout, extra: size * 2)
        }
    }

    private func report(_ layout: ScriptLayout, extra: Double) {
        guard scale > 0 else { return }
        let keys = layout.tops.keys.sorted()
        let tops = keys.map { layout.tops[$0]! / scale }
        let lands = keys.map { (layout.lands[$0] ?? layout.tops[$0]!) / scale }
        let stops = layout.stops.values.map { $0 / scale }.sorted()
        // The last line can come up to the read line, no further.
        let end = max(0, (layout.height - extra) / scale - store.look.linePitch * 0.5)
        MainActor.assumeIsolated {
            store.layout(rowTops: tops, landTops: lands, stopTops: stops, end: end, from: role)
        }
    }
}

/// One rundown row: its heading ("1  OPEN"), then its words. A cue lands
/// the middle of the row's first line on the read line.
private struct RowView: View {
    let row: ScriptRow
    let index: Int
    let size: Double
    let theme: TalentTheme
    let align: Look.Align
    let live: Bool

    var body: some View {
        let lines = Formatting.lines(row.text)
        VStack(alignment: align.horizontal, spacing: 0) {
            if row.number != nil || !row.name.isEmpty {
                RowHeading(row: row, size: size, theme: theme, live: live)
                    .frame(maxWidth: .infinity, alignment: align.frame)
                    .modifier(Measure { r in lines.isEmpty ? ScriptLayout(lands: [index: r.midY]) : ScriptLayout() })
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { n, line in
                LineView(line: line, size: size, theme: theme, align: align, index: index, n: n)
                    .modifier(Measure { r in
                        n == 0 ? ScriptLayout(lands: [index: r.minY + size * Look.lineHeight / 2]) : ScriptLayout()
                    })
            }
        }
        .padding(.bottom, size * (lines.isEmpty ? 0.5 : 1))
    }
}

/// The row heading: its number in a pill, then its name, small and in
/// capitals. The row on air has its number in the accent color.
private struct RowHeading: View {
    let row: ScriptRow
    let size: Double
    let theme: TalentTheme
    let live: Bool

    var body: some View {
        let small = max(13, size * 0.34)
        HStack(spacing: small * 0.5) {
            if let n = row.number {
                Text("\(n)")
                    .font(.system(size: small, weight: .bold).monospacedDigit())
                    .foregroundStyle(live ? theme.bg : theme.text)
                    .frame(minWidth: small * 1.1)
                    .padding(.horizontal, small * 0.5)
                    .padding(.vertical, small * 0.12)
                    .background(live ? theme.accent : theme.text.opacity(0.14), in: Capsule())
            }
            if !row.name.isEmpty {
                Text(row.name.uppercased())
                    .font(.system(size: small, weight: .bold))
                    .tracking(small * 0.08)
                    .foregroundStyle(theme.text)
            }
        }
        .lineLimit(2)
        .opacity(live ? 1 : 0.9)
        .padding(.bottom, small * 0.5)
    }
}

private struct LineView: View {
    let line: ScriptLine
    let size: Double
    let theme: TalentTheme
    let align: Look.Align
    let index: Int
    let n: Int

    var body: some View {
        switch line {
        case .speaker(let who):
            Text(who)
                .font(.system(size: size * 0.42, weight: .heavy))
                .tracking(size * 0.042)
                .foregroundStyle(theme.light ? .white : theme.bg)
                .padding(.horizontal, size * 0.29)
                .padding(.vertical, size * 0.09)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: size * 0.19, style: .continuous))
                .padding(.vertical, size * 0.2)
                .frame(maxWidth: .infinity, alignment: align.frame)
        case .words(let runs, let gap):
            WordsText(runs: runs, size: size, theme: theme, align: align)
                .padding(.top, gap ? size * 0.775 : 0)
        case .stop(let label, let before, let after):
            VStack(spacing: 0) {
                if !before.isEmpty { WordsText(runs: before, size: size, theme: theme, align: align) }
                StopLine(label: label, size: size)
                    .padding(.vertical, size * 0.3)
                    .modifier(Measure { ScriptLayout(stops: ["\(index)-\(n)": $0.midY]) })
                if !after.isEmpty { WordsText(runs: after, size: size, theme: theme, align: align) }
            }
        }
    }
}

/// Words with their punches and notes, at the website's line height.
private struct WordsText: View {
    let runs: [Run]
    let size: Double
    let theme: TalentTheme
    let align: Look.Align

    var body: some View {
        // A note on a line of its own is a yellow box, like the website.
        if runs.count == 1, runs[0].kind == .note {
            NoteBox(text: runs[0].text, size: size)
                .frame(maxWidth: .infinity, alignment: align.frame)
        } else {
            runs.reduce(Text("")) { text, run in text + piece(run) }
                .font(.system(size: size, weight: .semibold))
                .lineSpacing(size * (Look.lineHeight - 1.2))
                .padding(.vertical, size * (Look.lineHeight - 1.2) / 2)
                .multilineTextAlignment(align.text)
                .foregroundStyle(theme.text)
                .frame(maxWidth: .infinity, alignment: align.frame)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func piece(_ run: Run) -> Text {
        switch run.kind {
        case .plain:
            return Text(run.text)
        case .punch:
            return Text(run.text)
                .fontWeight(.heavy)
                .underline(true, color: theme.accent)
                .foregroundColor(theme.accent)
        case .note:
            // Inside a line a box cannot wrap with the words; the note keeps
            // its yellow and its smaller size.
            return Text(" \(run.text) ")
                .font(.system(size: size * 0.6, weight: .bold))
                .foregroundColor(Color.ptYellow)
        }
    }
}

private struct NoteBox: View {
    let text: String
    let size: Double

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.6, weight: .bold))
            .tracking(size * 0.024)
            .multilineTextAlignment(.center)
            .foregroundStyle(.black)
            .padding(.horizontal, size * 0.36)
            .padding(.vertical, size * 0.12)
            .background(Color.ptYellow, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .padding(.vertical, size * 0.2)
    }
}

/// A red line with STOP in the middle.
private struct StopLine: View {
    let label: String
    let size: Double

    var body: some View {
        let small = size * 0.38
        HStack(spacing: small * 0.7) {
            Capsule().fill(Color.ptRed).frame(height: small * 0.2)
            Text(label)
                .font(.system(size: small, weight: .heavy))
                .tracking(small * 0.14)
                .foregroundStyle(Color.ptRed)
                .fixedSize()
            Capsule().fill(Color.ptRed).frame(height: small * 0.2)
        }
    }
}

/// The read line: a thin accent line that fades out at both ends, with a
/// small arrow at each edge, as on the website.
private struct ReadLine: View {
    let scale: Double
    let readY: Double
    let width: Double
    let color: Color
    let thick: Bool

    var body: some View {
        let h = (thick ? 3 : 2) * scale
        ZStack(alignment: .topLeading) {
            LinearGradient(stops: [
                .init(color: color.opacity(0), location: 0),
                .init(color: color, location: 0.18),
                .init(color: color, location: 0.82),
                .init(color: color.opacity(0), location: 1),
            ], startPoint: .leading, endPoint: .trailing)
            .frame(width: width, height: max(1, h))
            .opacity(0.75)
            .offset(y: readY - h / 2)
            Triangle(pointsRight: true)
                .fill(color)
                .frame(width: 13 * scale, height: 18 * scale)
                .offset(x: 14 * scale, y: readY - 9 * scale)
            Triangle(pointsRight: false)
                .fill(color)
                .frame(width: 13 * scale, height: 18 * scale)
                .offset(x: width - 27 * scale, y: readY - 9 * scale)
        }
        .allowsHitTesting(false)
    }
}

private struct Triangle: Shape {
    let pointsRight: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if pointsRight {
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        } else {
            p.move(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        }
        p.closeSubpath()
        return p
    }
}

/// Everything on top of the words, laid out in canvas points (the
/// website's pixels on a 1920 by 1080 screen): the clock top center, the
/// question card top right, Outrangutan's clip clock top left, the wrap
/// near the bottom, NEXT and HOLDING at the bottom corners, and the slates.
private struct TalentOverlays: View {
    let store: PrompterStore
    let theme: TalentTheme

    var body: some View {
        GeometryReader { geo in
            let vh = geo.size.height / 100
            let clock = store.clock
            ZStack(alignment: .top) {
                if clock.mode != .off {
                    TimelineView(.periodic(from: .now, by: 0.25)) { context in
                        ClockOverlay(clock: clock, now: context.date, vh: vh, theme: theme)
                    }
                    .frame(maxHeight: .infinity, alignment: clock.mode == .wrap ? .bottom : .top)
                    .padding(.top, 14)
                    .padding(.bottom, 64)
                }
                if let words = store.message {
                    QuestionCard(text: words, vh: vh, scale: clock.scale, theme: theme)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 26)
                        .padding(.trailing, 24)
                }
                // The operator may already have put the clip's countdown up as
                // the clock: then this one stays away, so there are not two.
                let clipCountdownUp = clock.mode == .countdown && clock.label.lowercased().hasPrefix("clip")
                if store.showPlaybackClock, !clipCountdownUp, let clip = store.playback {
                    TimelineView(.periodic(from: .now, by: 0.25)) { context in
                        ClipClock(clip: clip, now: context.date, vh: vh, theme: theme)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 26)
                    .padding(.leading, 24)
                }
                if store.look.rowInfo && clock.mode != .wrap {
                    ZStack {
                        if let held = store.heldRow {
                            RowChip(label: "Holding", row: held, theme: theme, labelColor: theme.accent)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        } else if let next = store.nextRow {
                            RowChip(label: "Next", row: next, theme: theme, labelColor: theme.overlayInk)
                                .opacity(0.72)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 72)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
                SlateCover(slate: store.slate, theme: theme, vh: vh, vw: geo.size.width / 100)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Time of day, a countdown, a timer, or the red wrap.
struct ClockOverlay: View {
    let clock: ClockState
    let now: Date
    let vh: Double
    let theme: TalentTheme

    var body: some View {
        let k = clock.scale
        let wrap = clock.mode == .wrap
        let left = clock.left(now: now)
        let expired = left == 0 && clock.mode != .timeofday
        let label = wrap ? "Wrap up" : clock.label.isEmpty ? "Time" : clock.label
        let labelSize = max(wrap ? 15 : 12, (wrap ? 2.6 : 2.1) * vh) * k
        VStack(spacing: 0) {
            Text(label.uppercased())
                .font(.system(size: labelSize, weight: .black))
                .tracking(labelSize * (wrap ? 0.1 : 0.16))
                .opacity(wrap ? 1 : 0.72)
            Group {
                if let left {
                    Text(Self.countdown(left))
                } else {
                    Text(now, format: .dateTime.hour().minute().second())
                }
            }
            .font(.system(size: max(wrap ? 36 : 30, (wrap ? 7 : 7.5) * vh) * k, weight: .black).monospacedDigit())
        }
        .lineLimit(1)
        .foregroundStyle(wrap || expired ? .white : theme.overlayInk)
        .padding(.horizontal, 14 + 8 * k)
        .padding(.vertical, 6 + 3 * k)
        .background(wrap ? Color(hex: 0xB31322, opacity: 0.88) : expired ? Color(hex: 0x72101A, opacity: 0.84) : theme.overlayFill,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// "01:59", or "1:02:05" past an hour, as on the website.
    static func countdown(_ s: Double) -> String {
        let t = Int(s.rounded(.up))
        let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }
}

/// A question or message for the talent: a yellow QUESTION tag over the
/// words, in capitals.
private struct QuestionCard: View {
    let text: String
    let vh: Double
    let scale: Double
    let theme: TalentTheme

    var body: some View {
        let tag = max(10, 1.4 * vh) * scale
        VStack(alignment: .leading, spacing: 6 * scale) {
            Text("QUESTION")
                .font(.system(size: tag, weight: .black))
                .tracking(tag * 0.14)
                .foregroundStyle(Color(hex: 0x121212))
                .padding(.horizontal, 8 * scale)
                .padding(.vertical, 2 * scale)
                .background(Color(hex: 0xFFD23C), in: Capsule())
            Text(text.uppercased())
                .font(.system(size: max(16, 3.4 * vh) * scale, weight: .black))
                .lineLimit(2)
                .foregroundStyle(theme.overlayInk)
        }
        .padding(.horizontal, 10 + 6 * scale)
        .padding(.vertical, 6 + 3 * scale)
        .frame(maxWidth: 653, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(theme.overlayFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Outrangutan's clock: the clip rolling now and how long it has left, so
/// the talent knows when to come back in. Yellow for the last ten seconds.
private struct ClipClock: View {
    let clip: PlaybackClock
    let now: Date
    let vh: Double
    let theme: TalentTheme

    var body: some View {
        let urgent = clip.urgent(now: now)
        let labelSize = max(12, 2.1 * vh)
        VStack(alignment: .leading, spacing: 0) {
            Text(clip.label)
                .font(.system(size: labelSize, weight: .black))
                .tracking(labelSize * 0.16)
                .opacity(0.72)
            Text(clip.phase == .hold ? "HOLD" : clip.left(now: now).map(ClockOverlay.countdown) ?? "--:--")
                .font(.system(size: max(30, 6 * vh), weight: .black).monospacedDigit())
            Text(clip.name.count > 34 ? clip.name.prefix(33) + "…" : clip.name)
                .font(.system(size: max(12, 1.8 * vh), weight: .bold))
                .lineLimit(1)
                .opacity(0.8)
        }
        .foregroundStyle(urgent ? .black : theme.overlayInk)
        .padding(.horizontal, 22)
        .padding(.vertical, 9)
        .background(urgent ? Color(hex: 0xFFD23C) : theme.overlayFill,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// "NEXT  Weather" or "HOLDING  Weather" at the bottom.
private struct RowChip: View {
    let label: String
    let row: ScriptRow
    let theme: TalentTheme
    let labelColor: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label.uppercased())
                .font(.system(size: 19, weight: .heavy))
                .tracking(19 * 0.08)
                .foregroundStyle(labelColor)
            Text(row.name.isEmpty ? "Row \(row.number ?? 0)" : row.name)
                .font(.system(size: 18, weight: .heavy))
                .tracking(18 * 0.08)
                .foregroundStyle(theme.overlayInk)
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.overlayFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Standby, technical difficulties, or color bars, over everything.
private struct SlateCover: View {
    let slate: Prompter.Slate
    let theme: TalentTheme
    let vh: Double
    let vw: Double

    var body: some View {
        switch slate {
        case .none:
            EmptyView()
        case .standby:
            cover(title: "Standby", line: "The script is loaded and ready", mark: false)
        case .tech:
            cover(title: "Technical Difficulties", line: "Please stand by", mark: true)
        case .bars:
            ColorBars(vh: vh, vw: vw)
        }
    }

    private func cover(title: String, line: String, mark: Bool) -> some View {
        let ink = Color(hex: 0xF0EAD6)
        let base = theme.light ? Color(hex: 0x07090F) : theme.bg
        let titleSize = min(92, max(38, 8.5 * vw))
        let lineSize = min(28, max(16, 3 * vw))
        return ZStack {
            base
            Rectangle().fill(RadialGradient(colors: [Color.black.opacity(0.4), .clear],
                                            center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 64 * vw))
            VStack(spacing: 18) {
                if mark {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(Color(hex: 0xF5B84A))
                        .frame(width: 104, height: 104)
                        .background(Color(hex: 0xF5B84A, opacity: 0.16), in: Circle())
                }
                Text(title)
                    .font(.system(size: titleSize, weight: .black))
                    .multilineTextAlignment(.center)
                Text(line.uppercased())
                    .font(.system(size: lineSize))
                    .tracking(lineSize * 0.14)
                    .opacity(0.74)
            }
            .foregroundStyle(ink)
            .frame(maxWidth: 780)
        }
    }
}

/// The website's generated NTSC color bars.
private struct ColorBars: View {
    let vh: Double
    let vw: Double

    static let top: [UInt32] = [0xC8C8C8, 0xC8C800, 0x00C8C8, 0x00C800, 0xC800C8, 0xC80000, 0x0000C8]
    static let mid: [UInt32] = [0x0000C8, 0x111111, 0xC800C8, 0x111111, 0x00C8C8, 0x111111, 0xC8C8C8]
    static let bottom: [(UInt32, Double)] = [(0x00214C, 15), (0xFFFFFF, 15), (0x32006B, 15), (0x111111, 15), (0x090909, 14),
                                             (0x030303, 7), (0x111111, 7), (0x1D1D1D, 7), (0x000000, 5)]

    var body: some View {
        let size = min(20, max(11, 1.8 * vw))
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) { ForEach(Self.top.indices, id: \.self) { Color(hex: Self.top[$0]) } }
                        .frame(height: h * 0.67)
                    HStack(spacing: 0) { ForEach(Self.mid.indices, id: \.self) { Color(hex: Self.mid[$0]) } }
                        .frame(height: h * 0.08)
                    HStack(spacing: 0) {
                        ForEach(Self.bottom.indices, id: \.self) { i in
                            Color(hex: Self.bottom[i].0).frame(width: w * Self.bottom[i].1 / 100)
                        }
                    }
                    .frame(height: h * 0.25)
                }
                HStack(spacing: 18) {
                    Text("NTSC COLOR BARS")
                    Text("FLOWMINGO").opacity(0.62)
                }
                .font(.system(size: size, weight: .black))
                .tracking(size * 0.16)
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.68))
                .padding(.bottom, min(42, max(18, 4 * vh)))
            }
        }
    }
}


/// A hand moves the script up and down at any time, rolling or not: drag it
/// with a finger, or use a mouse's scroll wheel or a trackpad. Drag up to go
/// forward, as on any scrolling page.
private struct HandScroll: ViewModifier {
    let store: PrompterStore
    let scale: Double
    @State private var last: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { drag in
                        let dy = drag.translation.height - last
                        last = drag.translation.height
                        store.nudge(by: -Double(dy) / max(scale, 0.0001))
                    }
                    .onEnded { _ in last = 0 }
            )
            #if os(macOS)
            .overlay(WheelCatcher { dy in store.nudge(by: -dy / max(scale, 0.0001)) })
            #endif
    }
}

#if os(macOS)
/// Catches only the scroll wheel and trackpad scrolls over the script; every
/// click goes on through to what is under it.
private struct WheelCatcher: NSViewRepresentable {
    let onScroll: (Double) -> Void

    final class Catcher: NSView {
        var onScroll: (Double) -> Void = { _ in }
        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .scrollWheel ? super.hitTest(point) : nil
        }
        override func scrollWheel(with event: NSEvent) {
            let lines = event.hasPreciseScrollingDeltas ? 1.0 : 12.0
            onScroll(Double(event.scrollingDeltaY) * lines)
        }
    }

    func makeNSView(context: Context) -> Catcher {
        let v = Catcher()
        v.onScroll = onScroll
        return v
    }

    func updateNSView(_ v: Catcher, context: Context) { v.onScroll = onScroll }
}
#endif
