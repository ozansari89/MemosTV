import SwiftUI
import UIKit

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
                    .foregroundStyle(.secondary)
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
            .foregroundStyle(isFocused ? Color.black : Color.white)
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
        if isFocused { return .white }
        if isSelected { return .clear }
        return Color.white.opacity(0.10)
    }

    private var borderColor: Color {
        if isFocused { return .clear }
        if isSelected { return .accentColor }
        return Color.white.opacity(0.12)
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
                .foregroundStyle(isSelected || isFocused ? Color.white : Color.white.opacity(0.55))
            Capsule()
                .fill(isSelected ? Color.accentColor : Color.clear)
                .frame(width: 56, height: 5)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isFocused ? Color.white.opacity(0.12) : Color.clear)
        )
        .scaleEffect(isFocused ? 1.04 : 1)
        .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

// MARK: - Notes screen

struct NotesView: View {
    @StateObject private var store = NotesStore()
    @State private var showSettings = false
    @State private var selectedMemo: Memo?

    private let columns = [GridItem(.adaptive(minimum: 380), spacing: 40)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    header

                    SourceBar(sources: store.sources, selected: store.source) { source in
                        Task { await store.select(source) }
                    }

                    TagBar(tags: store.tagCounts, selected: $store.selectedTag)

                    if let error = store.errorMessage {
                        Text(error)
                            .font(.headline)
                            .foregroundStyle(.red)
                    }

                    if !store.isLoading && store.visibleMemos.isEmpty && store.errorMessage == nil {
                        Text("Bu görünümde not yok.")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 40) {
                        ForEach(store.visibleMemos) { memo in
                            Button {
                                selectedMemo = memo
                            } label: {
                                NoteCard(
                                    memo: memo,
                                    thumbnailURL: memo.imageAttachments.first.flatMap { store.imageURL(for: $0) }
                                )
                            }
                            .buttonStyle(.card)
                        }
                    }
                    .focusSection()
                }
                .padding(60)
            }
            .overlay {
                if store.isLoading && store.memos.isEmpty {
                    ProgressView()
                        .scaleEffect(2)
                }
            }
            .task { await store.load() }
            .fullScreenCover(isPresented: $showSettings) {
                SettingsView(
                    onSave: { Task { await store.reload() } },
                    onDismiss: { showSettings = false }
                )
            }
            .fullScreenCover(item: $selectedMemo) { memo in
                NoteDetailView(
                    memo: memo,
                    imageURLs: memo.imageAttachments.compactMap { store.imageURL(for: $0) }
                )
            }
        }
    }

    private var header: some View {
        HStack(spacing: 20) {
            Text(store.source.title)
                .font(.system(size: 52, weight: .bold))
            Spacer()
            Button {
                Task { await store.load() }
            } label: {
                Label("Yenile", systemImage: "arrow.clockwise")
            }
            .buttonStyle(ChipButtonStyle())

            Button {
                showSettings = true
            } label: {
                Label("Ayarlar", systemImage: "gearshape")
            }
            .buttonStyle(ChipButtonStyle())
        }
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
    case space

    var isSpace: Bool {
        if case .space = self { return true }
        return false
    }
}

struct MDBlock: Identifiable {
    let id = UUID()
    let kind: MDKind
    let text: String
}

enum MarkdownParser {
    static func blocks(_ text: String) -> [MDBlock] {
        var result: [MDBlock] = []
        var inCode = false
        var codeLines: [String] = []

        func append(_ kind: MDKind, _ text: String = "") {
            result.append(MDBlock(kind: kind, text: text))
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

    private var blocks: [MDBlock] {
        MarkdownParser.blocks(MarkdownSource.clean(content))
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
                    .foregroundStyle(.white.opacity(0.6))
                inline(block.text)
                    .font(.system(size: bodySize))
            }

        case .numbered(let number):
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text("\(number).")
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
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
                    .foregroundStyle(.white.opacity(0.8))
            }
            .fixedSize(horizontal: false, vertical: true)

        case .code:
            Text(block.text)
                .font(.system(size: bodySize * 0.8, design: .monospaced))
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )

        case .divider:
            Rectangle()
                .fill(Color.white.opacity(0.2))
                .frame(height: 2)
                .padding(.vertical, compact ? 4 : 12)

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

// MARK: - Note card (all cards share the same size)

struct NoteCard: View {
    static let cardHeight: CGFloat = 560
    static let imageHeight: CGFloat = 260

    let memo: Memo
    let thumbnailURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let thumbnailURL {
                // Color.clear fixes the size; the image sits in an overlay so it cannot push the card bigger.
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.imageHeight)
                    .overlay {
                        RemoteImage(url: thumbnailURL)
                    }
                    .clipped()
            }

            VStack(alignment: .leading, spacing: 14) {
                MarkdownView(content: memo.content, compact: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()

                if !memo.tags.isEmpty {
                    Text(memo.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(memo.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 18))
                    .foregroundStyle(.tertiary)
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.cardHeight)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - Full note view (scrollable with the Siri Remote)

struct NoteDetailView: View {
    let memo: Memo
    let imageURLs: [URL]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            background

            ScrollView {
                VStack(alignment: .leading, spacing: 56) {
                    header

                    MarkdownView(content: memo.content)
                        .focusable()

                    if !imageURLs.isEmpty {
                        VStack(spacing: 40) {
                            ForEach(imageURLs, id: \.self) { url in
                                RemoteImage(url: url, contentMode: .fit)
                                    .frame(maxWidth: .infinity, maxHeight: 900)
                                    .focusable()
                            }
                        }
                    }

                    if !memo.tags.isEmpty {
                        tagRow
                    }
                }
                .frame(maxWidth: 1400, alignment: .leading)
                .padding(.horizontal, 120)
                .padding(.vertical, 90)
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(.white)
        .onExitCommand { dismiss() }
    }

    // Blurred copy of the first image as the backdrop; plain gradient when there is no image.
    @ViewBuilder
    private var background: some View {
        if let first = imageURLs.first {
            Color.clear
                .overlay { RemoteImage(url: first) }
                .clipped()
                .blur(radius: 90)
                .overlay(Color.black.opacity(0.7))
                .ignoresSafeArea()
        } else {
            LinearGradient(
                colors: [Color(white: 0.18), Color(white: 0.05)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text(memo.date.formatted(date: .long, time: .shortened))
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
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
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
            }
        }
        .scrollClipDisabled()
    }
}
