import SwiftUI
import CueolaCore

/// One open show: a line about it, then its rundown table. Read only in
/// step 1, and live: when anyone changes the show or the director takes a
/// row, the table changes here too.
struct RundownScreen: View {
    @State private var model: ShowModel

    init(code: String, cloud: CueolaCloud) {
        _model = State(initialValue: ShowModel(code: code, cloud: cloud))
    }

    var body: some View {
        Group {
            if let show = model.show, !model.gone {
                Group {
                    if show.rows.isEmpty {
                        ContentUnavailableView("No Rows Yet", systemImage: "tablecells",
                                               description: Text("This show's rundown is empty."))
                    } else {
                        RundownTable(show: show)
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        ShowSummary(show: show, status: model.status)
                        Divider()
                    }
                    .background(.background)
                }
                .navigationTitle(show.name.isEmpty ? "Untitled Show" : show.name)
            } else if model.gone {
                ContentUnavailableView("Can't Open \(model.code)", systemImage: "exclamationmark.triangle",
                                       description: Text(model.status ?? ""))
            } else {
                ProgressView(model.status ?? "Opening…")
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

/// Code, start, length, end, and what is on air.
struct ShowSummary: View {
    let show: Show
    let status: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                onAir
                fact("Code", show.code)
                fact("Start", Rundown.clock(show.start, offsetSeconds: 0))
                fact("Runs", Rundown.length(show.totalSeconds))
                fact("End", Rundown.clock(show.start, offsetSeconds: show.totalSeconds))
                if let status {
                    Label(status, systemImage: "wifi.exclamationmark")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        // A sideways scroller would take all the height it can get.
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var onAir: some View {
        if let i = show.liveIndex, let line = show.lines.first(where: { $0.index == i }) {
            HStack(spacing: 8) {
                Text("ON AIR")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.red, in: RoundedRectangle(cornerRadius: 5))
                Text("\(line.number.map { "\($0) · " } ?? "")\(line.row.name.isEmpty ? "Untitled row" : line.row.name)")
                    .font(.headline)
                    .lineLimit(1)
            }
        } else {
            HStack(spacing: 8) {
                Text("NOT LIVE")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
            }
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout.monospacedDigit().weight(.medium))
        }
    }
}

/// Column widths. The number and name stay pinned on the left; the time
/// and the six department columns scroll sideways when they do not fit.
struct TableMetrics {
    var number: CGFloat
    var name: CGFloat
    var time: CGFloat = 96
    var department: CGFloat

    init(width: CGFloat, compact: Bool) {
        number = compact ? 40 : 48
        name = compact ? 132 : 230
        let rest = width - number - name - time
        department = max(compact ? 200 : 210, (rest / CGFloat(Department.allCases.count)).rounded(.down))
    }

    var pinned: CGFloat { number + name }
    var total: CGFloat { pinned + time + department * CGFloat(Department.allCases.count) }
}

struct RundownTable: View {
    let show: Show
    @State private var scrollX: CGFloat = 0
    @State private var width: CGFloat = 1000
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var compact: Bool { sizeClass == .compact }
    #else
    private let compact = false
    #endif

    var body: some View {
        let m = TableMetrics(width: width, compact: compact)
        VStack(spacing: 0) {
            // The headings stay at the top and slide sideways with the table.
            // (Drawn over an empty strip so its full width never widens the page.)
            Color.clear
                .frame(height: 34)
                .overlay(alignment: .topLeading) { HeaderRow(m: m, scrollX: scrollX) }
                .clipped()
            ScrollView([.horizontal, .vertical]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(show.lines) { line in
                        RundownRow(line: line, m: m, pinX: scrollX, onAir: line.index == show.liveIndex)
                        Divider()
                    }
                }
                .frame(width: m.total, alignment: .leading)
                // How far the table has scrolled sideways, so the number and
                // name can stay put.
                .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .named("rundown")).minX } action: {
                    scrollX = max(0, $0)
                }
            }
            .coordinateSpace(name: "rundown")
            // A table that scrolls both ways and is shorter than the screen
            // would sit in the middle. It starts at the top left instead.
            .defaultScrollAnchor(.topLeading)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// The column headings: #, Name, Start / Dur, then each department.
struct HeaderRow: View {
    let m: TableMetrics
    let scrollX: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Start / Dur").padding(.leading, 8).frame(width: m.time, alignment: .leading)
                ForEach(Department.allCases) { d in
                    Label(d.label, systemImage: d.symbol)
                        .foregroundStyle(d.color)
                        .padding(.leading, 10)
                        .frame(width: m.department, alignment: .leading)
                }
            }
            .offset(x: -scrollX)
            .padding(.leading, m.pinned)
            .overlay(alignment: .leading) {
                HStack(spacing: 0) {
                    Text("#").frame(width: m.number)
                    Text("Name").frame(width: m.name, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .background(Self.fill)
                .background(.background)
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .frame(height: 34)
        .background(Self.fill)
        .background(.background)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// The heading band, solid so nothing shows through.
    static let fill = Color.secondary.opacity(0.14)
}

/// One line of the table: a segment heading, a hidden row, or a row with
/// its cues.
struct RundownRow: View {
    let line: Show.Line
    let m: TableMetrics
    let pinX: CGFloat
    let onAir: Bool

    var body: some View {
        if line.row.isSegment {
            segment
        } else if line.row.hidden {
            hidden
        } else {
            row
        }
    }

    // A heading across the whole table.
    private var segment: some View {
        HStack(spacing: 0) {
            Text(line.row.name.isEmpty ? "Segment" : line.row.name)
                .font(.headline)
                .lineLimit(2)
                .padding(.horizontal, 12)
                .frame(width: m.pinned, alignment: .leading)
                .frame(maxHeight: .infinity)
                .background(Color.secondary.opacity(0.16))
                .background(.background)
                .offset(x: pinX)
                .zIndex(1)
            HStack(spacing: 12) {
                if !line.row.notes.isEmpty {
                    Text(line.row.notes).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .padding(.horizontal, 10)
            .frame(width: m.total - m.pinned, alignment: .leading)
        }
        .frame(minHeight: 38)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.secondary.opacity(0.16))
    }

    // A hidden row: one slim line, its number and name.
    private var hidden: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("\(line.number ?? 0)")
                    .font(.callout.monospacedDigit())
                    .frame(width: m.number)
                Text(line.row.name.isEmpty ? "—" : line.row.name)
                    .strikethrough()
                    .lineLimit(1)
                    .frame(width: m.name - 8, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
            .background(.background)
            .offset(x: pinX)
            .zIndex(1)
            HStack(spacing: 8) {
                Text("HIDDEN")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 5).padding(.vertical, 1.5)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                Text("Left out of the show")
            }
            .font(.subheadline)
            .padding(.leading, 8)
            .frame(width: m.total - m.pinned, alignment: .leading)
        }
        .foregroundStyle(.secondary)
        .frame(minHeight: 32)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var row: some View {
        HStack(alignment: .top, spacing: 0) {
            pinned
                .offset(x: pinX)
                .zIndex(1)
            VStack(alignment: .leading, spacing: 2) {
                if line.startText != "—" {
                    Text(line.startText).font(.callout.monospacedDigit().weight(.medium))
                }
                Text(line.row.durationText).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8).padding(.vertical, 10)
            .frame(width: m.time, alignment: .topLeading)
            ForEach(Department.allCases) { d in
                CueCell(department: d, cue: line.row.cues[d])
                    .frame(width: m.department, alignment: .topLeading)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .overlay(alignment: .leading) { Divider() }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(onAir ? Color.red.opacity(0.14) : Color.clear)
    }

    private var pinned: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 4) {
                Text("\(line.number ?? 0)")
                    .font(.title3.monospacedDigit().weight(.semibold))
                if onAir {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityLabel("On air")
                }
            }
            .padding(.vertical, 10)
            .frame(width: m.number)
            VStack(alignment: .leading, spacing: 4) {
                Text(line.row.name.isEmpty ? "—" : line.row.name)
                    .font(.headline)
                if !line.row.notes.isEmpty {
                    Text(line.row.notes).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(line.row.style == "timed" ? "TIMED" : "FLEX")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 10).padding(.trailing, 8)
            .frame(width: m.name, alignment: .topLeading)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(onAir ? Color.red.opacity(0.14) : Color.clear)
        .background(.background)
        .overlay(alignment: .leading) {
            if onAir { Rectangle().fill(.red).frame(width: 4) }
        }
        .overlay(alignment: .trailing) { Divider() }
    }
}

/// One department's cell: its two lines, each with the department's own
/// word, then the script line count and the crew note.
struct CueCell: View {
    let department: Department
    let cue: Cue?

    var body: some View {
        if let cue, !cue.isEmpty(in: department) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: department.symbol)
                    .font(.callout)
                    .foregroundStyle(department.color)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    if !cue.first.isEmpty { line(department.readyWord, cue.first) }
                    if !cue.second.isEmpty { line(department.takeWord, cue.second) }
                    if department == .script, let summary = cue.scriptSummary {
                        Text(summary).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if !cue.note.isEmpty {
                        Label(cue.note, systemImage: "note.text")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
            .padding(10)
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private func line(_ word: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(word)
                .font(.caption2.weight(.bold))
                .foregroundStyle(department.color)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 5).padding(.vertical, 1.5)
                .background(department.color.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
            Text(Rundown.lineBody(text, word: word))
                .font(.callout)
        }
        .accessibilityElement(children: .combine)
    }
}
