import Foundation

enum MemosError: LocalizedError {
    case invalidURL
    case unauthorized
    case apiNotFound(Int)
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Sunucu adresi geçersiz."
        case .unauthorized: return "Token geçersiz veya yetkisiz."
        case .apiNotFound(let code):
            return "Bu sunucuda API yolu bulunamadı (HTTP \(code)). Memos sürümünü ve adresi kontrol et."
        case .http(let code): return "Sunucu hatası (HTTP \(code))."
        }
    }
}

struct MemosClient {
    let baseURL: URL
    let token: String

    init(serverURL: String, token: String) throws {
        var address = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        // If the scheme is missing, assume http:// (common for a LAN server like 192.168.x.x:5230).
        if !address.lowercased().hasPrefix("http://") && !address.lowercased().hasPrefix("https://") {
            address = "http://" + address
        }
        while address.hasSuffix("/") { address.removeLast() }

        guard let url = URL(string: address) else { throw MemosError.invalidURL }
        self.baseURL = url
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Sends one request to the unversioned Memos REST API (/api/...) and returns the response body.
    private func send(_ method: String, _ path: String, query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        guard var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw MemosError.invalidURL
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw MemosError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MemosError.http(-1) }
        switch http.statusCode {
        case 200..<300: return data
        case 401, 403: throw MemosError.unauthorized
        case 404, 410: throw MemosError.apiNotFound(http.statusCode)
        default: throw MemosError.http(http.statusCode)
        }
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let data = try await send("GET", path, query: query)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func memoID(_ name: String) -> String {
        name.replacingOccurrences(of: "memos/", with: "")
    }

    /// URL of an attachment file. Needs the Bearer header when loading.
    func fileURL(for attachment: Attachment) -> URL {
        var url = baseURL.appendingPathComponent("file").appendingPathComponent(attachment.name)
        if let filename = attachment.filename, !filename.isEmpty {
            url = url.appendingPathComponent(filename)
        }
        return url
    }

    /// The signed-in user (name, nickname, avatar).
    func fetchCurrentUser() async throws -> UserProfile {
        let response: CurrentUserResponse = try await get("api/auth/me")
        return response.user
    }

    /// Any user by resource name, e.g. "users/2".
    func fetchUser(name: String) async throws -> UserProfile {
        let id = name.replacingOccurrences(of: "users/", with: "")
        return try await get("api/users/\(id)")
    }

    /// Spaces the signed-in user is a member of.
    func fetchSpaces() async throws -> [Space] {
        let response: SpaceListResponse = try await get(
            "api/spaces",
            query: [URLQueryItem(name: "pageSize", value: "100")]
        )
        return response.spaces
    }

    /// One page of memos, optionally filtered with a CEL expression.
    func fetchPage(filter: String? = nil, pageSize: Int = 200, pageToken: String? = nil) async throws -> MemoListResponse {
        var query = [URLQueryItem(name: "pageSize", value: String(pageSize))]
        if let pageToken, !pageToken.isEmpty {
            query.append(URLQueryItem(name: "pageToken", value: pageToken))
        }
        if let filter, !filter.isEmpty {
            query.append(URLQueryItem(name: "filter", value: filter))
        }
        return try await get("api/memos", query: query)
    }

    /// Every page for a filter.
    func fetchAllMemos(filter: String? = nil) async throws -> [Memo] {
        var all: [Memo] = []
        var pageToken: String? = nil
        repeat {
            let page = try await fetchPage(filter: filter, pageToken: pageToken)
            all.append(contentsOf: page.memos)
            pageToken = (page.nextPageToken?.isEmpty == false) ? page.nextPageToken : nil
        } while pageToken != nil
        return all
    }

    /// Replaces a memo's content (todo toggles and edits). PATCH /api/memos/{id}?updateMask=content
    func updateMemoContent(name: String, content: String) async throws {
        let body = try JSONEncoder().encode(["content": content])
        _ = try await send(
            "PATCH",
            "api/memos/\(memoID(name))",
            query: [URLQueryItem(name: "updateMask", value: "content")],
            body: body
        )
    }

    /// Comments on a memo. GET /api/memos/{id}/comments
    func fetchComments(memoName: String) async throws -> [Memo] {
        let response: MemoListResponse = try await get(
            "api/memos/\(memoID(memoName))/comments",
            query: [URLQueryItem(name: "pageSize", value: "100")]
        )
        return response.memos
    }

    /// Pins or unpins a memo. PATCH /api/memos/{id}?updateMask=pinned
    func updateMemoPinned(name: String, pinned: Bool) async throws {
        let body = try JSONEncoder().encode(["pinned": pinned])
        _ = try await send(
            "PATCH",
            "api/memos/\(memoID(name))",
            query: [URLQueryItem(name: "updateMask", value: "pinned")],
            body: body
        )
    }

    /// Deletes a memo. DELETE /api/memos/{id}
    func deleteMemo(name: String) async throws {
        _ = try await send("DELETE", "api/memos/\(memoID(name))")
    }
}
