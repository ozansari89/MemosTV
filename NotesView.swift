import SwiftUI
import UIKit

// MARK: - Theme

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum Theme {
    static let background = Color(hex: 0x151B2B)   // main app background
    static let surface = Color(hex: 0x202A3C)      // note view background (slightly transparent)
    static let card = Color(hex: 0x303D52)         // card fill (used at 10% opacity)
    static let text = Color(hex: 0xF1F5F9)         // all text
}

// MARK: - Card layouts

enum CardLayout: String, CaseIterable {
    case quad   // 4 columns
    case duo    // 2 columns
    case tiles  // 3 columns, photo-first tiles (Instagram style)

    var columns: Int {
        switch self {
        case .quad: return 4
        case .duo: return 2
        case .tiles: return 3
        }
    }

    var cardHeight: CGFloat {
        switch self {
        case .quad: return 560
        case .duo: return 600
        case .tiles: return 420
        }
    }

    var imageHeight: CGFloat {
        switch self {
        case .quad: return 240
        case .duo: return 320
        case .tiles: return 420
        }
    }

    var iconName: String {
        switch self {
        case .quad: return "square.grid.2x2"
        case .duo: return "rectangle.grid.1x2"
        case .tiles: return "square.grid.3x3"
        }
    }

    var next: CardLayout {
        let all = CardLayout.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }
}

// MARK: - Image loading (Memos files require the Bearer token)

final class AuthenticatedImageCache {
    static let shared = AuthenticatedImageCache()
    private let cache = NSCache<NSURL, UIImage>()

    func image(for url: URL, token: String) async -> UIImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        guard let result = try? await URLSession.shared.data(for: request) else { return nil }
        let (data, response) = result
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let image = UIImage(data: data) else { return nil }

        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

struct RemoteImage: View {
    let url: URL
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(systemName: "photo")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.text.opacity(0.6))
            } else {
                ProgressView()
            }
        }
        .task(id: url) {
            image = await AuthenticatedImageCache.shared.image(for: url, token: AppConfig.token ?? "")
            failed = (image == nil)
        }
    }
}

struct AvatarView: View {
    let source: AvatarSource
    var size: CGFloat = 40

    var body: some View {
        Group {
            switch source {
            case .image(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            case .remote(let url):
                RemoteImage(url: url)
            case .placeholder:
                Image(systemName: "person.fill")
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.22)
                    .foregroundStyle(Theme.text.opacity(0.6))
            }
        }
        .frame(width: size, height: size)
        .background(Theme.card.opacity(0.4))
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.text.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - Button styles

struct ChipButtonStyle: ButtonStyle {
    var isSelected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        ChipBody(configuration: configuration, isSelected: isSelected)
    }
}

private struct ChipBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(isFocused ? Theme.background : Theme.text)
            .padding(.horizontal, 32)
            .padding(.vertical, 16)
            .background(backgroundColor, in: Capsule())
            .overlay(
                Capsule().strokeBorder(borderColor, lineWidth: isSelected && !isFocused ? 3 : 1)
            )
            .shadow(color: .black.opacity(isFocused ? 0.35 : 0), radius: 18, y: 10)
            .scaleEffect(isFocused ? 1.06 : 1)
            .animation(.easeOut(duration: 0.18), value: isFocused)
    }

    private var backgroundColor: Color {
        if isFocused { return Theme.text }
        if isSelected { return .clear }
        return Theme.card.opacity(0.5)
    }

    private var borderColor: Color {
        if isFocused { return .clear }
        if isSelected { return .accentColor }
        return Theme.text.opacity(0.12)
    }
}

struct TabButtonStyle: ButtonStyle {
    var isSelected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        TabBody(configuration: configuration, isSelected: isSelected)
    }
}

private struct TabBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool

    @Environment(\.isFocused) private var isFocused

    var body: some View {
        VStack(spacing: 12) {
            configuration.label
                .font(.system(size: 32, weight: isSelected ? .bold : .medium))
                .foregroundStyle(isSelected || isFocused ? Theme.text : Theme.text.opacity(0.55))
            Capsule()
                .fill(isSelected ? Color.accentColor : Color.clear)
                .frame(width: 56, height: 5)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isFocused ? Theme.text.opacity(0.12) : Color.clear)
        )
        .scaleEffect(isFocused ? 1.04 : 1)
        .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

struct NoteCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        NoteCardBody(configuration: configuration)
    }
}

private struct NoteCardBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .scaleEffect(isFocused ? 1.04 : 1)
            .shadow(color: .black.opacity(isFocused ? 0.45 : 0), radius: 24, y: 12)
            .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

// MARK: - Notes screen

struct NotesView: View {
    @StateObject private var store = NotesStore()
    @State private var showSettings = false
    @State private var showSearch = false
    @State private var showTools = false
    @State private var selectedMemo: Memo?
    @State private var memoToDelete: Memo?
    @AppStorage("cardLayout") private var layoutRaw: String = CardLayout.quad.rawValue
    @AppStorage("pinnedMemoIDs") private var pinnedMemoIDsRaw: String = ""
    private var pinnedMemoIDs: Set<String> {
        Set(pinnedMemoIDsRaw.split(separator: "|").map(String.init))
    }

    private var layout: CardLayout {
        CardLayout(rawValue: layoutRaw) ?? .quad
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    topRow

                    if showSearch {
                        searchRow
                    }

                    TagBar(tags: store.tagCounts, selected: $store.selectedTag)

                    if let error = store.errorMessage {
                        Text(error)
                            .font(.headline)
                            .foregroundStyle(.red)
                    }

                    if !store.isLoading && store.visibleMemos.isEmpty && store.errorMessage == nil {
                        Text(store.searchText.isEmpty ? "Bu görünümde not yok." : "Aramayla eşleşen not yok.")
                            .font(.title3)
                            .foregroundStyle(Theme.text.opacity(0.6))
                    }

                    grid
                }
                .padding(60)
            }
            .background(Theme.background.ignoresSafeArea())
            .foregroundStyle(Theme.text)
            .overlay {
                if store.isLoading && store.memos.isEmpty {
                    ProgressView()
                        .scaleEffect(2)
                }
            }
            .task {
                await refreshLoop()
            }
            .fullScreenCover(isPresented: $showSettings) {
                SettingsView(
                    onSave: { Task { await store.reload() } },
                    onDismiss: { showSettings = false }
                )
            }
            .fullScreenCover(item: $selectedMemo) { memo in
                NoteDetailView(
                    memo: memo,
                    imageURLs: memo.imageAttachments.compactMap { store.imageURL(for: $0) },
                    author: store.author(for: memo),
                    onSaveContent: { newContent in
                        await store.saveContent(memo, content: newContent)
                    }
                )
            }
            .alert("Not silinsin mi?", isPresented: deleteAlertBinding) {
                Button("Sil", role: .destructive) {
                    if let memo = memoToDelete {
                        Task { await store.deleteMemo(memo) }
                    }
                    memoToDelete = nil
                }
                Button("Vazgeç", role: .cancel) {
                    memoToDelete = nil
                }
            } message: {
                Text("Bu not kalıcı olarak silinecek.")
            }
        }
        .task(id: showTools) {
            guard showTools else { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            withAnimation(.easeInOut(duration: 0.2)) {
                showTools = false
                showSearch = false
            }
        }
        .task(id: showSearch) {
            guard showSearch else { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            withAnimation(.easeInOut(duration: 0.2)) {
                showSearch = false
            }
        }
    }

    /// Loads now, then every 10 seconds while the app is open.
    private func refreshLoop() async {
        while !Task.isCancelled {
            if !store.isLoading {
                await store.load()
            }
            try? await Task.sleep(nanoseconds: 10_000_000_000)
        }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { memoToDelete != nil },
            set: { if !$0 { memoToDelete = nil } }
        )
    }

    private var topRow: some View {
        HStack(alignment: .center, spacing: 20) {
            SourceBar(sources: store.sources, selected: store.source) { source in
                Task { await store.select(source) }
            }

            if showTools {
                HStack(spacing: 20) {
                    iconButton("magnifyingglass") {
                        showSearch.toggle()
                    }
                    iconButton(layout.iconName) {
                        layoutRaw = layout.next.rawValue
                    }
                    iconButton("arrow.clockwise") {
                        Task { await store.load() }
                    }
                    iconButton("gearshape") {
                        showSettings = true
                    }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }

            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showTools.toggle()
                }
            } label: {
                VStack(spacing: 6) {
                    AvatarView(source: store.myAuthor?.avatar ?? .placeholder, size: 60)
                    Text(store.myAuthor?.name.isEmpty == false ? (store.myAuthor?.name ?? "") : "Profil")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.text.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .buttonStyle(NoteCardButtonStyle())
        }
    }

    private func iconButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 26, weight: .semibold))
        }
        .buttonStyle(ChipButtonStyle())
    }

    /// Live search: the grid updates with every typed letter.
    private var searchRow: some View {
        HStack(spacing: 20) {
            TextField("Notlarda ara", text: $store.searchText)
                .font(.system(size: 28))
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .overlay(Capsule().strokeBorder(Theme.text.opacity(0.4), lineWidth: 1))

            Button {
                store.searchText = ""
                showSearch = false
            } label: {
                Label("Kapat", systemImage: "xmark")
            }
            .buttonStyle(ChipButtonStyle())
        }
    }

    private func togglePin(_ memo: Memo) {
        var ids = pinnedMemoIDs
        if ids.contains(memo.id) { ids.remove(memo.id) } else { ids.insert(memo.id) }
        pinnedMemoIDsRaw = ids.sorted().joined(separator: "|")
    }

    private var grid: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 40), count: layout.columns),
            alignment: .leading,
            spacing: 40
        ) {
            ForEach(store.visibleMemos.sorted {
                let lhs = pinnedMemoIDs.contains($0.id)
                let rhs = pinnedMemoIDs.contains($1.id)
                return lhs == rhs ? $0.date > $1.date : lhs && !rhs
            }) { memo in
                NoteCard(
                    memo: memo,
                    thumbnailURL: memo.imageAttachments.first.flatMap { store.imageURL(for: $0) },
                    author: store.author(for: memo),
                    layout: layout,
                    isPinned: pinnedMemoIDs.contains(memo.id),
                    onTap: { selectedMemo = memo },
                    onTogglePin: { togglePin(memo) },
                    onDelete: { memoToDelete = memo }
                )
            }
        }
        .focusSection()
    }
}

// MARK: - Source tabs (Notlarım / Explore / spaces)

struct SourceBar: View {
    let sources: [NotesSource]
    let selected: NotesSource
    let onSelect: (NotesSource) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                ForEach(sources) { source in
                    SourceTab(title: source.title, isOn: source == selected) {
                        onSelect(source)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
        }
        .scrollClipDisabled()
        .focusSection()
    }
}

struct SourceTab: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
        }
        .buttonStyle(TabButtonStyle(isSelected: isOn))
    }
}

// MARK: - Tag bar

struct TagBar: View {
    let tags: [TagCount]
    @Binding var selected: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                FilterChip(title: "Tümü", isOn: selected == nil) {
                    selected = nil
                }
                ForEach(tags) { item in
                    FilterChip(title: "#\(item.tag)", count: item.count, isOn: selected == item.tag) {
                        selected = (selected == item.tag) ? nil : item.tag
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
        }
        .scrollClipDisabled()
        .focusSection()
    }
}

struct FilterChip: View {
    let title: String
    var count: Int? = nil
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                if let count {
                    Text("\(count)")
                        .opacity(0.7)
                }
            }
        }
        .buttonStyle(ChipButtonStyle(isSelected: isOn))
    }
}

// MARK: - Markdown: cleanup of Memos-specific syntax

enum MarkdownSource {
    /// Removes what should not appear as text: images (and their file names),
    /// attachment links, and #tags (tags are shown separately at the bottom).
    static func clean(_ raw: String) -> String {
        var s = raw
        s = s.replacingOccurrences(of: #"!\[[^\]]*\]\([^)]*\)"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\[[^\]]*\]\(/file/[^)]*\)"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<img[^>]*>"#, with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: #"(?<![\p{L}\p{N}_/&])#[\p{L}\p{N}_\-/]+"#, with: "", options: .regularExpression)
        return s
    }
}

// MARK: - Markdown: block parser

enum MDKind: Equatable {
    case heading(Int)
    case paragraph
    case bullet
    case numbered(Int)
    case quote
    case code
    case divider
    case task(done: Bool, index: Int)
    case space

    var isSpace: Bool {
        if case .space = self { return true }
        return false
    }
}

struct MDBlock: Identifiable {
    let id: Int
    let kind: MDKind
    let text: String
}

enum MarkdownParser {
    static func blocks(_ text: String) -> [MDBlock] {
        var result: [MDBlock] = []
        var inCode = false
        var codeLines: [String] = []
        var taskCount = 0

        func append(_ kind: MDKind, _ text: String = "") {
            result.append(MDBlock(id: result.count, kind: kind, text: text))
        }

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("```") {
                if inCode {
                    append(.code, codeLines.joined(separator: "\n"))
                    codeLines = []
                }
                inCode.toggle()
                continue
            }
            if inCode {
                codeLines.append(rawLine)
                continue
            }

            if line.isEmpty {
                if result.last?.kind.isSpace == true { continue }
                append(.space)
                continue
            }

            if line.range(of: #"^([-*_]\s*){3,}$"#, options: .regularExpression) != nil {
                append(.divider)
                continue
            }
            if let r = line.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                let level = line[r].filter { $0 == "#" }.count
                append(.heading(level), String(line[r.upperBound...]))
                continue
            }
            if let r = line.range(of: #"^>\s?"#, options: .regularExpression) {
                append(.quote, String(line[r.upperBound...]))
                continue
            }
            if let r = line.range(of: #"^[-*+]\s+\[[ xX]\]\s*"#, options: .regularExpression) {
                let mark = line[r]
                let done = mark.contains(where: { $0 == "x" || $0 == "X" })
                append(.task(done: done, index: taskCount), String(line[r.upperBound...]))
                taskCount += 1
                continue
            }
            if let r = line.range(of: #"^[-*+]\s+"#, options: .regularExpression) {
                append(.bullet, String(line[r.upperBound...]))
                continue
            }
            if let r = line.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) {
                let number = Int(line[r].filter { $0.isNumber }) ?? 1
                append(.numbered(number), String(line[r.upperBound...]))
                continue
            }
            append(.paragraph, line)
        }

        if inCode, !codeLines.isEmpty {
            append(.code, codeLines.joined(separator: "\n"))
        }
        return result
    }

    /// Inline markdown: **bold**, *italic*, `code`, links.
    static func attributed(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let parsed = try? AttributedString(markdown: text, options: options) {
            return parsed
        }
        return AttributedString(text)
    }
}

// MARK: - Markdown: view

struct MarkdownView: View {
    let content: String
    var compact: Bool = false
    var onToggle: ((Int) -> Void)? = nil

    private var blocks: [MDBlock] {
        let all = MarkdownParser.blocks(MarkdownSource.clean(content))
        guard compact else { return all }
        // Card preview: keep the first few text blocks, but always keep todos so they are visible.
        var nonTaskSeen = 0
        return all.filter { block in
            if case .task = block.kind { return true }
            if block.kind.isSpace { return true }
            nonTaskSeen += 1
            return nonTaskSeen <= 4
        }
    }

    private var bodySize: CGFloat { compact ? 26 : 34 }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 16) {
            ForEach(blocks) { block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: MDBlock) -> some View {
        switch block.kind {
        case .heading(let level):
            inline(block.text)
                .font(.system(size: headingSize(level), weight: .bold))
                .padding(.top, compact ? 0 : 10)

        case .paragraph:
            inline(block.text)
                .font(.system(size: bodySize))

        case .bullet:
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                Text("•")
                    .font(.system(size: bodySize, weight: .bold))
                    .foregroundStyle(Theme.text.opacity(0.6))
                inline(block.text)
                    .font(.system(size: bodySize))
            }

        case .numbered(let number):
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text("\(number).")
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(Theme.text.opacity(0.6))
                inline(block.text)
                    .font(.system(size: bodySize))
            }

        case .quote:
            HStack(alignment: .top, spacing: 20) {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 5)
                inline(block.text)
                    .font(.system(size: bodySize))
                    .foregroundStyle(Theme.text.opacity(0.8))
            }
            .fixedSize(horizontal: false, vertical: true)

        case .code:
            Text(block.text)
                .font(.system(size: bodySize * 0.8, design: .monospaced))
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.text.opacity(0.08))
                )

        case .divider:
            Rectangle()
                .fill(Theme.text.opacity(0.2))
                .frame(height: 2)
                .padding(.vertical, compact ? 4 : 12)

        case .task(let done, let index):
            TaskRow(
                text: block.text,
                done: done,
                index: index,
                compact: compact,
                bodySize: bodySize,
                onToggle: onToggle
            )

        case .space:
            Color.clear
                .frame(height: compact ? 4 : 10)
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        let base: CGFloat
        switch level {
        case 1: base = 52
        case 2: base = 44
        case 3: base = 38
        default: base = 34
        }
        return compact ? base * 0.6 : base
    }

    private func inline(_ text: String) -> Text {
        Text(MarkdownParser.attributed(text))
    }
}

// MARK: - Todo items

/// Flips "- [ ]" to "- [x]" (and back) for the n-th task in the raw note text.
/// Lines inside code blocks are skipped, matching the parser.
enum TaskToggle {
    static func toggle(_ raw: String, index target: Int) -> String {
        var lines = raw.components(separatedBy: "\n")
        var inCode = false
        var count = 0
        for i in lines.indices {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCode.toggle()
                continue
            }
            if inCode { continue }
            guard trimmed.range(of: #"^[-*+]\s+\[[ xX]\]"#, options: .regularExpression) != nil else { continue }
            if count == target {
                let isDone = lines[i].range(of: #"\[[xX]\]"#, options: .regularExpression) != nil
                if let bracket = lines[i].range(of: #"\[[ xX]\]"#, options: .regularExpression) {
                    lines[i].replaceSubrange(bracket, with: isDone ? "[ ]" : "[x]")
                }
                break
            }
            count += 1
        }
        return lines.joined(separator: "\n")
    }
}

struct TodoCheckbox: View {
    let done: Bool
    var size: CGFloat = 40

    var body: some View {
        let radius = size * 0.28
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(done ? Color(red: 0.20, green: 0.78, blue: 0.52) : Theme.text.opacity(0.06))
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(done ? Color.clear : Theme.text.opacity(0.55), lineWidth: size * 0.09)
            if done {
                CheckmarkShape()
                    .stroke(Color.white, style: StrokeStyle(lineWidth: size * 0.13, lineCap: .round, lineJoin: .round))
                    .padding(size * 0.24)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: done ? Color.green.opacity(0.35) : .clear, radius: 10, y: 4)
    }
}

struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.06, y: rect.midY + rect.height * 0.02))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.40, y: rect.maxY - rect.height * 0.14))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.04, y: rect.minY + rect.height * 0.10))
        return p
    }
}

struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }
}

private struct RowBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isFocused ? Theme.text.opacity(0.14) : Color.clear)
            )
            .scaleEffect(isFocused ? 1.02 : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

struct TaskRow: View {
    let text: String
    let done: Bool
    let index: Int
    let compact: Bool
    let bodySize: CGFloat
    let onToggle: ((Int) -> Void)?

    var body: some View {
        if let onToggle, !compact {
            Button {
                onToggle(index)
            } label: {
                rowContent
            }
            .buttonStyle(RowButtonStyle())
        } else {
            rowContent
        }
    }

    private var rowContent: some View {
        HStack(alignment: .center, spacing: compact ? 12 : 22) {
            TodoCheckbox(done: done, size: compact ? 26 : 40)
            Text(MarkdownParser.attributed(text))
                .font(.system(size: bodySize))
                .foregroundStyle(done ? Theme.text.opacity(0.5) : Theme.text)
                .strikethrough(done, color: Theme.text.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Note card

extension Memo {
    /// The first Markdown heading is treated as the note title.
    var displayTitle: String? {
        for line in content.components(separatedBy: "\\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if let match = trimmed.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                let value = String(trimmed[match.upperBound...]).trimmingCharacters(in: .whitespaces)
                return value.isEmpty ? nil : value
            }
            return nil
        }
        return nil
    }
}

struct CardFooter: View {
    let author: AuthorInfo
    let date: Date

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(source: author.avatar, size: 34)
            if !author.name.isEmpty {
                Text(author.name)
                    .font(.system(size: 20, weight: .semibold))
            }
            Text(date.formatted(date: .abbreviated, time: .shortened))
                .font(.system(size: 18))
                .foregroundStyle(Theme.text.opacity(0.6))
        }
        .lineLimit(1)
    }
}

struct NoteCard: View {
    let memo: Memo
    let thumbnailURL: URL?
    let author: AuthorInfo
    let layout: CardLayout
    let isPinned: Bool
    let onTap: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    @FocusState private var isFocused: Bool

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
    }

    /// Long notes fade out toward the bottom of the text area.
    private var isLong: Bool {
        memo.content.count > 280
    }

    /// Fixed height for the text area, so a long note can never push the author/date/tag rows out of the card.
    private var textAreaHeight: CGFloat {
        let imageHeight: CGFloat = thumbnailURL == nil ? 0 : layout.imageHeight
        let tagsHeight: CGFloat = memo.tags.isEmpty ? 0 : 40
        let footerHeight: CGFloat = 34
        let blankHeight: CGFloat = 34
        let verticalPadding: CGFloat = 60
        return max(100, layout.cardHeight - imageHeight - verticalPadding - footerHeight - blankHeight - tagsHeight)
    }

    var body: some View {
        Group {
            if layout == .tiles, let thumbnailURL {
                tile(thumbnailURL)
            } else {
                standard
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: layout.cardHeight)
        .clipShape(shape)
        .overlay(shape.strokeBorder(isPinned ? pastelPinColor : Theme.text.opacity(0.55), lineWidth: isPinned ? 5 : 1))
        .scaleEffect(isFocused ? 1.04 : 1)
        .shadow(color: .black.opacity(isFocused ? 0.45 : 0), radius: 24, y: 12)
        .animation(.easeOut(duration: 0.18), value: isFocused)
        .focusable()
        .focused($isFocused)
        .onTapGesture {
            onTap()
        }
        .contextMenu {
            Button {
                onTogglePin()
            } label: {
                Label(isPinned ? "Sabitlemeyi kaldır" : "Notu sabitle", systemImage: isPinned ? "pin.slash" : "pin")
            }
            Button(role: .destructive, action: onDelete) {
                Label("Sil", systemImage: "trash")
            }
        }
    }

    private var standard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let thumbnailURL {
                ZStack(alignment: .topLeading) {
                    RemoteImage(url: thumbnailURL, contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: layout.imageHeight)
                        .clipped()

                    LinearGradient(
                        colors: [Theme.background.opacity(0.82), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    if let title = memo.displayTitle {
                        Text(title)
                            .font(.system(size: 30, weight: .bold))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(28)
                            .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                    }
                }
                .frame(height: layout.imageHeight)
                .clipped()
            }

            VStack(alignment: .leading, spacing: 0) {
                MarkdownView(content: (thumbnailURL != nil && memo.displayTitle != nil) ? memo.content.replacingOccurrences(of: #"^\s*#{1,6}\s+[^\n]*(?:\n|$)"#, with: "", options: .regularExpression) : memo.content, compact: true)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .frame(height: textAreaHeight, alignment: .topLeading)
                    .clipped()
                    .overlay(alignment: .bottom) {
                        if isLong {
                            // Fully transparent at the top of the fade, fully background-colored at the bottom.
                            LinearGradient(
                                colors: [Color.clear, Theme.background],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 140)
                            .allowsHitTesting(false)
                        }
                    }

                // One blank line between the faded text and the author/date row.
                Color.clear
                    .frame(height: 34)

                CardFooter(author: author, date: memo.date)

                if !memo.tags.isEmpty {
                    Text(memo.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.text.opacity(0.6))
                        .lineLimit(1)
                        .padding(.top, 8)
                }
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Photo-first tile: the image fills the card, footer sits on a dark fade at the bottom.
    private func tile(_ url: URL) -> some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .overlay {
                    RemoteImage(url: url)
                }
                .clipped()

            LinearGradient(
                colors: [Color.clear, Theme.background.opacity(0.92)],
                startPoint: .center,
                endPoint: .bottom
            )

            CardFooter(author: author, date: memo.date)
                .padding(20)

            if let title = memo.displayTitle {
                VStack {
                    Text(title)
                        .font(.system(size: 30, weight: .bold))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(22)
                    Spacer()
                }
                .background(LinearGradient(colors: [Theme.background.opacity(0.8), .clear], startPoint: .top, endPoint: .bottom))
            }
        }
    }

    private var pastelPinColor: Color {
        let palette: [Color] = [
            Color(hex: 0xF4B8C8), Color(hex: 0xB9DCCB), Color(hex: 0xB9D3F2),
            Color(hex: 0xF2D39B), Color(hex: 0xD5C1EF), Color(hex: 0xF0C6A8),
            Color(hex: 0xB8E1E8)
        ]
        let stableHash = memo.id.utf8.reduce(0) { (($0 &* 31) &+ Int($1)) & 0x7fffffff }
        let index = stableHash % palette.count
        return palette[index]
    }
}

// MARK: - Full note view (scrollable with the Siri Remote)

struct NoteDetailView: View {
    let memo: Memo
    let imageURLs: [URL]
    let author: AuthorInfo
    let onSaveContent: (String) async -> Bool

    @State private var content: String
    @State private var expandedImage: URL?
    @Environment(\.dismiss) private var dismiss

    init(memo: Memo, imageURLs: [URL], author: AuthorInfo, onSaveContent: @escaping (String) async -> Bool) {
        self.memo = memo
        self.imageURLs = imageURLs
        self.author = author
        self.onSaveContent = onSaveContent
        _content = State(initialValue: memo.content)
    }

    var body: some View {
        ZStack {
            background

            ScrollView {
                VStack(alignment: .leading, spacing: 56) {
                    header

                    MarkdownView(content: content, onToggle: { toggleTask($0) })

                    if !imageURLs.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 525, maximum: 525), spacing: 20)], spacing: 20) {
                            ForEach(imageURLs, id: \.self) { url in
                                Button {
                                    expandedImage = url
                                } label: {
                                    RemoteImage(url: url, contentMode: .fill)
                                        .frame(width: 525, height: 375)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .strokeBorder(Theme.text.opacity(0.24), lineWidth: 0.7)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !memo.tags.isEmpty {
                        tagRow
                    }
                }
                .frame(maxWidth: 1400, alignment: .leading)
                .padding(.horizontal, 120)
                .padding(.top, 160)
                .padding(.bottom, 90)
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(Theme.text)
        .fullScreenCover(isPresented: Binding(
            get: { expandedImage != nil },
            set: { isPresented in
                if !isPresented { expandedImage = nil }
            }
        )) {
            ZStack {
                Color.black.ignoresSafeArea()
                if let url = expandedImage {
                    RemoteImage(url: url, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(40)
                }
                VStack {
                    HStack {
                        Spacer()
                        Button("Kapat") { expandedImage = nil }
                            .buttonStyle(ChipButtonStyle())
                    }
                    Spacer()
                }
                .padding(40)
            }
            .onExitCommand { expandedImage = nil }
        }
        .onExitCommand { dismiss() }
    }

    /// Updates the checkbox immediately, saves to the server, and reverts if saving fails.
    private func toggleTask(_ index: Int) {
        let previous = content
        content = TaskToggle.toggle(content, index: index)
        let updated = content
        Task {
            let saved = await onSaveContent(updated)
            if !saved {
                content = previous
            }
        }
    }

    // Main background, then a blurred copy of the first image, then a slightly transparent #202A3C surface.
    private var background: some View {
        ZStack {
            Theme.background
            if let first = imageURLs.first {
                Color.clear
                    .overlay { RemoteImage(url: first) }
                    .clipped()
                    .blur(radius: 90)
                    .opacity(0.45)
            }
            Theme.surface.opacity(0.9)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 20) {
            AvatarView(source: author.avatar, size: 56)

            VStack(alignment: .leading, spacing: 4) {
                if !author.name.isEmpty {
                    Text(author.name)
                        .font(.system(size: 28, weight: .semibold))
                }
                Text(memo.date.formatted(date: .long, time: .shortened))
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Theme.text.opacity(0.7))
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Label("Kapat", systemImage: "xmark")
            }
            .buttonStyle(ChipButtonStyle())
        }
    }

    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(memo.tags, id: \.self) { tag in
                    Text("#\(tag)")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Theme.text.opacity(0.85))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.text.opacity(0.14)))
                }
            }
        }
        .scrollClipDisabled()
    }
}
