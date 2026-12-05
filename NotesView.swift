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
        HStack {
            Text(store.source.title)
                .font(.system(size: 52, weight: .bold))
            Spacer()
            Button {
                Task { await store.load() }
            } label: {
                Label("Yenile", systemImage: "arrow.clockwise")
            }
            Button {
                showSettings = true
            } label: {
                Label("Ayarlar", systemImage: "gearshape")
            }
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
                    FilterChip(title: source.title, isOn: source == selected) {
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
            HStack(spacing: 10) {
                Text(title)
                if let count {
                    Text("\(count)")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.headline)
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
            .background(isOn ? Color.accentColor : Color.white.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Note card

struct NoteCard: View {
    let memo: Memo
    let thumbnailURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let thumbnailURL {
                RemoteImage(url: thumbnailURL)
                    .frame(maxWidth: .infinity)
                    .frame(height: 260)
                    .clipped()
            }

            VStack(alignment: .leading, spacing: 16) {
                Text(memo.content.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 26))
                    .lineLimit(thumbnailURL == nil ? 9 : 5)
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
            .frame(maxWidth: .infinity, minHeight: thumbnailURL == nil ? 320 : 240, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - Full note view

struct NoteDetailView: View {
    let memo: Memo
    let imageURLs: [URL]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 40) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(memo.date.formatted(date: .long, time: .shortened))
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Label("Kapat", systemImage: "xmark")
                        }
                    }

                    ForEach(imageURLs, id: \.self) { url in
                        RemoteImage(url: url, contentMode: .fit)
                            .frame(maxWidth: .infinity)
                    }

                    Text(renderedContent)
                        .font(.system(size: 34))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !memo.tags.isEmpty {
                        Text(memo.tags.map { "#\($0)" }.joined(separator: "  "))
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(100)
            }
        }
        .onExitCommand { dismiss() }
    }

    /// Renders basic Markdown (bold, italic, links) and keeps line breaks.
    private var renderedContent: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        return (try? AttributedString(markdown: memo.content, options: options))
            ?? AttributedString(memo.content)
    }
}
