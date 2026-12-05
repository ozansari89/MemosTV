import Foundation
import UIKit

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

/// Where an avatar picture comes from.
enum AvatarSource {
    case placeholder
    case image(UIImage)
    case remote(URL)
}

/// Display name and avatar of a note's author.
struct AuthorInfo {
    let name: String
    let avatar: AvatarSource

    static let unknown = AuthorInfo(name: "", avatar: .placeholder)
}

extension Memo {
    /// Copy with new content and/or pinned state (Memo fields are immutable).
    func copy(content newContent: String? = nil, pinned newPinned: Bool? = nil) -> Memo {
        Memo(name: name, creator: creator, content: newContent ?? content, visibility: visibility,
             space: space, attachments: attachments, createTime: createTime, updateTime: updateTime,
             pinned: newPinned ?? pinned)
    }
}

@MainActor
final class NotesStore: ObservableObject {
    @Published private(set) var memos: [Memo] = []
    @Published private(set) var spaces: [Space] = []
    @Published private(set) var source: NotesSource = .mine
    @Published var selectedTag: String?
    @Published var searchText: String = ""
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var authors: [String: AuthorInfo] = [:]
    @Published private(set) var myAuthor: AuthorInfo?

    private var currentUser: String?
    private var loadGeneration = 0

    var sources: [NotesSource] {
        [.mine, .explore] + spaces.map { NotesSource.space($0) }
    }

    /// Newest first, filtered by tag and by the search text (live, while typing).
    var visibleMemos: [Memo] {
        var result = memos.sorted { lhs, rhs in
            lhs.isPinned != rhs.isPinned ? lhs.isPinned : lhs.date > rhs.date
        }
        if let tag = selectedTag {
            result = result.filter { $0.tags.contains(tag) }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            result = result.filter { $0.content.localizedCaseInsensitiveContains(query) }
        }
        return result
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

    func author(for memo: Memo) -> AuthorInfo {
        guard let creator = memo.creator, let author = authors[creator] else { return .unknown }
        return author
    }

    func imageURL(for attachment: Attachment) -> URL? {
        guard let server = AppConfig.serverURL,
              let client = try? MemosClient(serverURL: server, token: AppConfig.token ?? "") else {
            return nil
        }
        return client.fileURL(for: attachment)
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
                let me = try await client.fetchCurrentUser()
                currentUser = me.name
                let author = makeAuthor(me, client: client)
                myAuthor = author
                authors[me.name] = author
            }
            // Spaces are optional for the main list, so a failure here is not fatal.
            if let fetchedSpaces = try? await client.fetchSpaces() {
                spaces = fetchedSpaces
            }

            let fetched = try await client.fetchAllMemos(filter: makeFilter(for: source))
            // A newer load was started meanwhile (e.g. a source change); drop this stale result.
            guard generation == loadGeneration else { return }
            memos = fetched

            if let tag = selectedTag, !tagCounts.contains(where: { $0.tag == tag }) {
                selectedTag = nil
            }
            await loadMissingAuthors(client: client, memos: fetched)
        } catch {
            errorMessage = "Notlar yüklenemedi: \(error.localizedDescription)"
        }
    }

    /// Saves new content for a memo and updates the local list. Returns true on success.
    func saveContent(_ memo: Memo, content: String) async -> Bool {
        guard let server = AppConfig.serverURL, let token = AppConfig.token else { return false }
        do {
            let client = try MemosClient(serverURL: server, token: token)
            try await client.updateMemoContent(name: memo.name, content: content)
            if let index = memos.firstIndex(where: { $0.name == memo.name }) {
                memos[index] = memos[index].copy(content: content)
            }
            return true
        } catch {
            errorMessage = "Not kaydedilemedi: \(error.localizedDescription)"
            return false
        }
    }

    /// Deletes a memo on the server and removes it from the list.
    func deleteMemo(_ memo: Memo) async {
        guard let server = AppConfig.serverURL, let token = AppConfig.token else { return }
        do {
            let client = try MemosClient(serverURL: server, token: token)
            try await client.deleteMemo(name: memo.name)
            memos.removeAll { $0.name == memo.name }
        } catch {
            errorMessage = "Not silinemedi: \(error.localizedDescription)"
        }
    }

    /// Pins or unpins a memo on the server and updates the list.
    func togglePin(_ memo: Memo) async {
        guard let server = AppConfig.serverURL, let token = AppConfig.token else { return }
        let newValue = !memo.isPinned
        do {
            let client = try MemosClient(serverURL: server, token: token)
            try await client.updateMemoPinned(name: memo.name, pinned: newValue)
            if let index = memos.firstIndex(where: { $0.name == memo.name }) {
                memos[index] = memos[index].copy(pinned: newValue)
            }
        } catch {
            errorMessage = "Pin değiştirilemedi: \(error.localizedDescription)"
        }
    }

    /// Comments on a memo, oldest first, with author names and avatars. Errors are thrown, not hidden.
    func comments(for memo: Memo) async throws -> [CommentItem] {
        guard let server = AppConfig.serverURL, let token = AppConfig.token else {
            throw MemosError.invalidURL
        }
        let client = try MemosClient(serverURL: server, token: token)
        let fetched = try await client.fetchComments(memoName: memo.name)
        await loadMissingAuthors(client: client, memos: fetched)
        return fetched
            .sorted { $0.date < $1.date }
            .map { CommentItem(id: $0.name, author: author(for: $0), text: $0.content, date: $0.date) }
    }

    // MARK: Private helpers

    private func loadMissingAuthors(client: MemosClient, memos: [Memo]) async {
        let creators = Set(memos.compactMap { $0.creator }).filter { authors[$0] == nil }
        for creator in creators {
            if let profile = try? await client.fetchUser(name: creator) {
                authors[creator] = makeAuthor(profile, client: client)
            }
        }
    }

    private func makeAuthor(_ profile: UserProfile, client: MemosClient) -> AuthorInfo {
        AuthorInfo(name: profile.displayName, avatar: avatarSource(profile.avatarUrl, client: client))
    }

    /// Handles inline data URLs (base64 images), absolute URLs and server-relative paths.
    private func avatarSource(_ raw: String?, client: MemosClient) -> AvatarSource {
        guard let raw, !raw.isEmpty else { return .placeholder }
        if raw.hasPrefix("data:"), let comma = raw.firstIndex(of: ",") {
            let base64 = String(raw[raw.index(after: comma)...])
            if let data = Data(base64Encoded: base64), let image = UIImage(data: data) {
                return .image(image)
            }
            return .placeholder
        }
        if let url = URL(string: raw, relativeTo: client.baseURL) {
            return .remote(url)
        }
        return .placeholder
    }

    private func makeFilter(for source: NotesSource) -> String? {
        let me = currentUser ?? ""
        switch source {
        case .mine:
            return "creator == \"\(me)\" && parent == null"
        case .explore:
            // Public or protected notes written by someone else.
            return "(visibility == \"PUBLIC\" || visibility == \"PROTECTED\") && creator != \"\(me)\" && parent == null"
        case .space(let space):
            return "space == \"\(space.name)\" && parent == null"
        }
    }
}

struct CommentItem: Identifiable {
    let id: String
    let author: AuthorInfo
    let text: String
    let date: Date
}
