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

// MARK: - Button style (readable on focus, selected state, subtle elegance)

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

    /// Focused: white fill so the label flips to black and stays readable.
    /// Selected (not focused): only an accent frame, no fill.
    /// Normal: faint fill.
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

// MARK: - Source bar (Notlarım / Explore / spaces)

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

// MARK: - Markdown rendering for cards and note view

enum MarkdownText {
    /// Turns Memos markdown into displayable text: heading markers, quote markers
    /// and list markers are cleaned up, inline bold/italic/links are kept.
    static func render(_ raw: String) -> AttributedString {
        let cleaned = raw
            .components(separatedBy: "\n")
            .map(cleanLine)
            .joined(separator: "\n")

        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let parsed = try? AttributedString(markdown: cleaned, options: options),
           !parsed.characters.isEmpty {
            return parsed
        }
        return AttributedString(raw)
    }

    private static func cleanLine(_ line: String) -> String {
        var l = line.trimmingCharacters(in: .whitespaces)

        // Horizontal rules (---, ***, ___) carry no text.
        if l.range(of: #"^([-*_]\s*){3,}$"#, options: .regularExpression) != nil {
            return ""
        }
        // Headings: "## Title" -> "Title"
        if let range = l.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
            l.removeSubrange(range)
        }
        // Quotes: "> text" -> "text"
        if let range = l.range(of: #"^>\s?"#, options: .regularExpression) {
            l.removeSubrange(range)
        }
        // Bullets: "- item" / "* item" / "+ item" -> "• item"
        if let range = l.range(of: #"^[-*+]\s+"#, options: .regularExpression) {
            l.replaceSubrange(range, with: "• ")
        }
        return l
    }
}

// MARK: - Source tabs (Notlarım / Explore / spaces): large text with an underline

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

            VStack(alignment: .leading, spacing: 16) {
                Text(MarkdownText.render(memo.content.trimmingCharacters(in: .whitespacesAndNewlines)))
                    .font(.system(size: 26))
                    .lineLimit(thumbnailURL == nil ? 9 : 4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)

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

                    ForEach(imageURLs, id: \.self) { url in
                        framedImage(url)
                    }

                    bodyText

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

    // Image in a rounded, shadowed frame, centered in the column.
    private func framedImage(_ url: URL) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 600)
            .overlay { RemoteImage(url: url, contentMode: .fit) }
            .clipShape(shape)
            .background(shape.fill(Color.black.opacity(0.35)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 2))
            .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
            .focusable()
    }

    private var bodyText: some View {
        Text(renderedContent)
            .font(.system(size: 34, weight: .regular))
            .lineSpacing(10)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusable()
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

    private var renderedContent: AttributedString {
        MarkdownText.render(memo.content)
    }
}
