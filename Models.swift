import Foundation

struct MemoListResponse: Decodable {
    let memos: [Memo]
    let nextPageToken: String?
}

struct Memo: Decodable, Identifiable, Hashable {
    let name: String          // e.g. "memos/123"
    let creator: String?      // e.g. "users/1"
    let content: String
    let visibility: String?
    let space: String?        // e.g. "spaces/team", nil when no space
    let attachments: [Attachment]?
    let createTime: String?
    let updateTime: String?
    let pinned: Bool?

    var id: String { name }

    var imageAttachments: [Attachment] {
        (attachments ?? []).filter { $0.isImage }
    }

    var isPinned: Bool { pinned ?? false }

    var date: Date {
        Memo.parseDate(createTime) ?? .distantPast
    }

    /// Tags are read from the content (#tag, #tag/sub, #yapılacak).
    var tags: [String] {
        let range = NSRange(content.startIndex..., in: content)
        let matches = Memo.tagRegex.matches(in: content, range: range)
        var seen = Set<String>()
        var result: [String] = []
        for match in matches {
            guard let r = Range(match.range(at: 1), in: content) else { continue }
            let tag = String(content[r])
            if seen.insert(tag).inserted { result.append(tag) }
        }
        return result
    }

    // MARK: Parsing helpers

    private static let tagRegex: NSRegularExpression = {
        // A tag starts with # that is not preceded by a letter, digit, /, _ or & (so URL anchors are skipped).
        // Headings like "# Title" are skipped because a space follows the #.
        let pattern = #"(?<![\p{L}\p{N}_/&])#([\p{L}\p{N}_\-/]+)"#
        return try! NSRegularExpression(pattern: pattern)
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Memos returns RFC3339 timestamps, sometimes with nanoseconds.
    static func parseDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let trimmed = value.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return isoFormatter.date(from: trimmed)
    }
}

struct Attachment: Decodable, Identifiable, Hashable {
    let name: String          // e.g. "attachments/abc"
    let filename: String?
    let type: String?         // MIME type, e.g. "image/png"

    var id: String { name }
    var isImage: Bool { type?.hasPrefix("image/") == true }
}

struct Space: Decodable, Identifiable, Hashable {
    let name: String          // e.g. "spaces/team"
    let title: String?

    var id: String { name }

    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        return name
    }
}

struct SpaceListResponse: Decodable {
    let spaces: [Space]
    let nextPageToken: String?
}

struct CurrentUserResponse: Decodable {
    let user: UserProfile
}

struct UserProfile: Decodable, Hashable {
    let name: String          // e.g. "users/1"
    let nickname: String?
    let username: String?
    let avatarUrl: String?

    var displayName: String {
        if let nickname, !nickname.isEmpty { return nickname }
        if let username, !username.isEmpty { return username }
        return name
    }
}

struct TagCount: Identifiable, Hashable {
    let tag: String
    let count: Int
    var id: String { tag }
}
