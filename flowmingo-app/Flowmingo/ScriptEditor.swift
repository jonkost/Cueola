import SwiftUI
import UniformTypeIdentifiers
import FlowmingoCore

/// Type, paste or bring in the script.
///
/// - The Insert bar puts in a new row, a speaker, a note, a punched word or
///   a STOP line where the cursor is (or around the words picked).
/// - Paste puts in the words you copied. From a File brings in a text or
///   RTF file.
/// - On a wide screen the rows are listed on the right. Tap one to go to it.
struct ScriptSheet: View {
    let store: PrompterStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var draft = ""
    @State private var action: EditAction?
    @State private var importing = false
    @State private var importTrouble: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ScriptTextArea(text: $draft, action: $action, pending: action)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if sizeClass != .compact {
                        Divider()
                        RowList(text: draft) { offset in action = .jump(offset) }
                            .frame(width: 260)
                    }
                }
                Divider()
                // Across the whole sheet, so every insert button fits.
                InsertBar(action: $action)
            }
            .navigationTitle("Script")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ForEach(ScriptInsert.allCases) { piece in
                            Button { action = .insert(piece) } label: { Label(piece.label, systemImage: piece.symbol) }
                        }
                        Divider()
                        Button { importing = true } label: { Label("From a File…", systemImage: "doc.badge.plus") }
                    } label: {
                        Label("Insert", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use Script") {
                        store.setScript(draft)
                        dismiss()
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .rtf, .utf8PlainText]) { result in
                switch result {
                case .success(let url):
                    if let words = ScriptFile.read(url) { action = .text(words) }
                    else { importTrouble = "That file has no words Flowmingo can read. Try a text or RTF file." }
                case .failure(let error):
                    importTrouble = error.localizedDescription
                }
            }
            .alert("Couldn’t bring in the file", isPresented: .constant(importTrouble != nil)) {
                Button("OK") { importTrouble = nil }
            } message: {
                Text(importTrouble ?? "")
            }
        }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 520)
        #endif
        .modifier(PageSized())
        .onAppear { draft = store.scriptText }
    }
}

/// Something to do where the cursor is.
enum EditAction: Equatable {
    case insert(ScriptInsert)
    case text(String)
    /// Put the cursor here, counted in characters from the start.
    case jump(Int)
}

// MARK: The words

/// Apple's own text view (the one in Notes), so fast typing never drops a
/// letter and Undo works for typing and inserts alike.
private struct ScriptTextArea: View {
    @Binding var text: String
    @Binding var action: EditAction?
    /// Read here so the text view hears every button press.
    let pending: EditAction?

    var body: some View {
        NativeScriptText(text: $text, action: $action, pending: pending)
    }
}

/// Counting helpers: the rules count characters, the text view counts
/// UTF-16 units.
private enum Offsets {
    static func utf16(_ s: String, char: Int) -> Int {
        let i = s.index(s.startIndex, offsetBy: max(0, min(char, s.count)))
        return s.utf16.distance(from: s.utf16.startIndex, to: i)
    }

    static func chars(_ s: String, utf16: Int) -> Int {
        let u = s.utf16.index(s.utf16.startIndex, offsetBy: max(0, min(utf16, s.utf16.count)))
        let i = u.samePosition(in: s) ?? s.index(before: s.endIndex)
        return s.distance(from: s.startIndex, to: i)
    }

    static func charRange(_ s: String, _ r: NSRange) -> Range<Int> {
        let lo = chars(s, utf16: r.location)
        return lo..<max(lo, chars(s, utf16: r.location + r.length))
    }

    static func nsRange(_ s: String, _ r: Range<Int>) -> NSRange {
        let lo = utf16(s, char: r.lowerBound)
        return NSRange(location: lo, length: utf16(s, char: r.upperBound) - lo)
    }

    /// What to put in, and where, for an action on `text` with `picked`
    /// selected. Only the part that changes is replaced, so Undo takes back
    /// just that.
    static func plan(_ a: EditAction, text: String, picked: NSRange) -> (replace: NSRange, with: String, select: NSRange)? {
        let sel = charRange(text, picked)
        switch a {
        case .insert(let piece):
            let r = piece.apply(to: text, selection: sel)
            let total = text.count
            let middle = String(Array(r.text)[sel.lowerBound..<(r.text.count - (total - sel.upperBound))])
            return (picked, middle, nsRange(r.text, r.selection))
        case .text(let words):
            let end = sel.lowerBound + words.count
            let after = String(Array(text)[..<sel.lowerBound]) + words
            return (picked, words, NSRange(location: Offsets.utf16(after, char: end), length: 0))
        case .jump(let at):
            return (NSRange(location: 0, length: 0), "", nsRange(text, at..<at))
        }
    }
}

#if os(iOS)
private struct NativeScriptText: UIViewRepresentable {
    @Binding var text: String
    @Binding var action: EditAction?
    let pending: EditAction?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 22))
        tv.adjustsFontForContentSizeCategory = true
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        tv.autocapitalizationType = .sentences
        tv.alwaysBounceVertical = true
        tv.keyboardDismissMode = .interactive
        tv.text = text
        tv.delegate = context.coordinator
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        if tv.text != text { tv.text = text }
        // Each press is done once, even if the view redraws before it clears.
        guard let a = pending else { context.coordinator.busy = false; return }
        guard !context.coordinator.busy else { return }
        context.coordinator.busy = true
        DispatchQueue.main.async { action = nil }
        guard let plan = Offsets.plan(a, text: tv.text, picked: tv.selectedRange) else { return }
        if !plan.with.isEmpty || plan.replace.length > 0,
           let start = tv.position(from: tv.beginningOfDocument, offset: plan.replace.location),
           let end = tv.position(from: start, offset: plan.replace.length),
           let range = tv.textRange(from: start, to: end) {
            tv.replace(range, withText: plan.with)
            text = tv.text
        }
        tv.becomeFirstResponder()
        tv.selectedRange = plan.select
        tv.scrollRangeToVisible(plan.select)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: NativeScriptText
        var busy = false
        init(_ parent: NativeScriptText) { self.parent = parent }
        func textViewDidChange(_ tv: UITextView) { parent.text = tv.text }
    }
}
#else
private struct NativeScriptText: NSViewRepresentable {
    @Binding var text: String
    @Binding var action: EditAction?
    let pending: EditAction?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let tv = scroll.documentView as! NSTextView
        tv.font = .systemFont(ofSize: 17)
        tv.drawsBackground = false
        scroll.drawsBackground = false
        tv.textContainerInset = NSSize(width: 14, height: 14)
        tv.allowsUndo = true
        tv.isRichText = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.string = text
        tv.delegate = context.coordinator
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scroll.documentView as? NSTextView else { return }
        if tv.string != text { tv.string = text }
        // Each press is done once, even if the view redraws before it clears.
        guard let a = pending else { context.coordinator.busy = false; return }
        guard !context.coordinator.busy else { return }
        context.coordinator.busy = true
        DispatchQueue.main.async { action = nil }
        guard let plan = Offsets.plan(a, text: tv.string, picked: tv.selectedRange()) else { return }
        if !plan.with.isEmpty || plan.replace.length > 0 {
            tv.insertText(plan.with, replacementRange: plan.replace)
            text = tv.string
        }
        tv.window?.makeFirstResponder(tv)
        tv.setSelectedRange(plan.select)
        tv.scrollRangeToVisible(plan.select)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeScriptText
        var busy = false
        init(_ parent: NativeScriptText) { self.parent = parent }
        func textDidChange(_ note: Notification) {
            if let tv = note.object as? NSTextView { parent.text = tv.string }
        }
    }
}
#endif

// MARK: The Insert bar

/// The five pieces and Paste, always in reach below the words.
private struct InsertBar: View {
    @Binding var action: EditAction?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ScriptInsert.allCases) { piece in
                    Button { action = .insert(piece) } label: {
                        Label(piece.label, systemImage: piece.symbol)
                    }
                    .help(piece.help)
                }
                PasteButton(payloadType: String.self) { strings in
                    guard let words = strings.first else { return }
                    Task { @MainActor in action = .text(words) }
                }
                .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 10))
            .controlSize(.large)
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

// MARK: The rows

/// Every row in the script, with its words. Tap one to go to it.
private struct RowList: View {
    let text: String
    var jump: (Int) -> Void

    struct Entry: Identifiable {
        var id: Int { offset }
        var offset: Int
        var number: Int?
        var name: String
        var words: Int
    }

    private var entries: [Entry] {
        var out: [Entry] = []
        var offset = 0
        var current: Entry?
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let head = Script.header(trimmed) {
                if let current { out.append(current) }
                current = Entry(offset: offset, number: head.0, name: head.1, words: 0)
            } else if !trimmed.isEmpty {
                if current == nil { current = Entry(offset: 0, number: nil, name: "Before row 1", words: 0) }
                current?.words += Script.wordCount(line)
            }
            offset += line.count + 1
        }
        if let current { out.append(current) }
        return out
    }

    var body: some View {
        let rows = entries
        let total = rows.reduce(0) { $0 + $1.words }
        List {
            Section {
                ForEach(rows) { row in
                    Button { jump(row.offset) } label: {
                        HStack(spacing: 10) {
                            Text(row.number.map(String.init) ?? "·")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .frame(minWidth: 26, minHeight: 22)
                                .background(Color.secondary.opacity(0.15), in: Capsule())
                            Text(row.name.isEmpty ? "Row \(row.number ?? 0)" : row.name)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("\(row.words)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Rows")
            } footer: {
                Text("\(rows.filter { $0.number != nil }.count) rows, \(total) words")
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if rows.isEmpty {
                ContentUnavailableView("No Rows Yet", systemImage: "list.number",
                                       description: Text("Tap New Row to start one."))
            }
        }
    }
}

// MARK: Files

enum ScriptFile {
    /// The words in a text or RTF file.
    static func read(_ url: URL) -> String? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return nil }
        var words: String?
        if url.pathExtension.lowercased() == "rtf",
           let rich = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
            words = rich.string
        } else {
            words = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        }
        let clean = words?.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (clean?.isEmpty ?? true) ? nil : clean
    }
}

/// The editor takes most of the iPad's screen, not a small card.
private struct PageSized: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18, *) {
            content.presentationSizing(.page)
        } else {
            content.presentationDetents([.large])
        }
        #else
        content
        #endif
    }
}
