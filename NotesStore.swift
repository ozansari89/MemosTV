import Foundation

/// Which set of notes is shown: my own, Explore (others' public notes), or a space.
enum NotesSource: Hashable, Identifiable {
    case mine
    case explore
    case space(Space)

    var id: String {
        switch self {
        case .mine: return "mine"
        case .explore: return "explore"
        case .space(let space): return space.name
        }
    }

    var title: String {
        switch self {
        case .mine: return "Notlarım"
        case .explore: return "Explore"
        case .space(let space): return space.displayTitle
        }
    }
}

extension Memo {
    func replacingContent(_ newContent: String) -> Memo {
        Memo(name: name, creator: creator, content: newContent, visibility: visibility,
             space: space, attachments: attachments, createTime: createTime, updateTime: updateTime)
    }
}

@MainActor
final class NotesStore: ObservableObject {
    @Published private(set) var memos: [Memo] = []
    @Published private(set) var spaces: [Space] = []
    @Published private(set) var source: NotesSource = .mine
    @Published var selectedTag: String?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var currentUser: String?
    private var loadGeneration = 0

    var sources: [NotesSource] {
        [.mine, .explore] + spaces.map { NotesSource.space($0) }
    }

    /// Newest first (tarih sırası), filtered by the selected tag.
    var visibleMemos: [Memo] {
        let sorted = memos.sorted { $0.date > $1.date }
        guard let tag = selectedTag else { return sorted }
        return sorted.filter { $0.tags.contains(tag) }
    }

    /// Most used first. Ties are sorted alphabetically.
    var tagCounts: [TagCount] {
        var counts: [String: Int] = [:]
        for memo in memos {
            for tag in memo.tags {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { TagCount(tag: $0.key, count: $0.value) }
            .sorted { lhs, rhs in
                lhs.count != rhs.count ? lhs.count > rhs.count : lhs.tag < rhs.tag
            }
    }

    func select(_ newSource: NotesSource) async {
        guard newSource != source else { return }
        source = newSource
        selectedTag = nil
        await load()
    }

    /// Used after settings change: forget the old user and reload everything.
    func reload() async {
        currentUser = nil
        await load()
    }

    func load() async {
        guard let server = AppConfig.serverURL, let token = AppConfig.token else {
            errorMessage = "Bağlantı ayarlı değil."
            return
        }
        loadGeneration += 1
        let generation = loadGeneration
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let client = try MemosClient(serverURL: server, token: token)
            if currentUser == nil {
                currentUser = try await client.fetchCurrentUser()
            }
            // Spaces are optional for the main list, so a failure here is not fatal.
            if let fetched = try? await client.fetchSpaces() {
                spaces = fetched
            }
            let fetched = try await client.fetchAllMemos(filter: makeFilter(for: source))
            // A newer load was started meanwhile (e.g. a source change); drop this stale result.
            guard generation == loadGeneration else { return }
            memos = fetched

            if let tag = selectedTag, !tagCounts.contains(where: { $0.tag == tag }) {
                selectedTag = nil
            }
        } catch {
            errorMessage = "Notlar yüklenemedi: \(error.localizedDescription)"
        }
    }

    func imageURL(for attachment: Attachment) -> URL? {
        guard let server = AppConfig.serverURL,
              let client = try? MemosClient(serverURL: server, token: AppConfig.token ?? "") else {
            return nil
        }
        return client.fileURL(for: attachment)
    }

    /// Saves new content for a memo and updates the local list. Returns true on success.
    func saveContent(_ memo: Memo, content: String) async -> Bool {
        guard let server = AppConfig.serverURL, let token = AppConfig.token else { return false }
        do {
            let client = try MemosClient(serverURL: server, token: token)
            try await client.updateMemoContent(name: memo.name, content: content)
            if let index = memos.firstIndex(where: { $0.name == memo.name }) {
                memos[index] = memos[index].replacingContent(content)
            }
            return true
        } catch {
            errorMessage = "Not kaydedilemedi: \(error.localizedDescription)"
            return false
        }
    }

    private func makeFilter(for source: NotesSource) -> String? {
        let me = currentUser ?? ""
        switch source {
        case .mine:
            return "creator == \"\(me)\""
        case .explore:
            // Public or protected notes written by someone else.
            return "(visibility == \"PUBLIC\" || visibility == \"PROTECTED\") && creator != \"\(me)\""
        case .space(let space):
            return "space == \"\(space.name)\""
        }
    }
}
