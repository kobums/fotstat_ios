import Foundation

enum APIError: Error, LocalizedError {
    case invalidURL
    case unauthorized
    case serverError(Int)
    case decodingError
    case unknown(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL:       return "잘못된 URL입니다."
        case .unauthorized:     return "로그인이 필요합니다."
        case .serverError(let code): return "서버 오류 (\(code))"
        case .decodingError:    return "데이터 파싱 오류"
        case .unknown(let e):   return e.localizedDescription
        }
    }
}

/// Coalesces concurrent token refreshes into a single network call. When many
/// requests get a 401 at once (e.g. on launch with an expired access token),
/// only the first triggers `/refresh`; the rest await the same result.
private actor TokenRefreshCoordinator {
    private var inFlight: Task<Bool, Never>?

    func refresh(_ perform: @escaping () async -> Bool) async -> Bool {
        if let inFlight {
            return await inFlight.value
        }
        let task = Task { await perform() }
        inFlight = task
        // Always clear the slot, even if awaiting is cancelled, so a future 401
        // can start a fresh refresh instead of awaiting a stale task forever.
        defer { inFlight = nil }
        return await task.value
    }
}

final class APIClient {
    static let shared = APIClient()
    private init() {}

    private let refresher = TokenRefreshCoordinator()

    func request<T: Decodable>(
        _ endpoint: Endpoint,
        responseType: T.Type
    ) async throws -> T {
        try await request(endpoint, responseType: responseType, allowRetry: true)
    }

    /// 응답 본문(CodeResponse)을 쓰지 않는 변경 요청(생성·수정·삭제). 응답은 그대로 디코딩해
    /// 형식이 어긋나면 request() 와 똑같이 던지고, 성공 여부는 throw 로만 판단한다.
    func send(_ endpoint: Endpoint) async throws {
        _ = try await request(endpoint, responseType: CodeResponse.self)
    }

    private func request<T: Decodable>(
        _ endpoint: Endpoint,
        responseType: T.Type,
        allowRetry: Bool
    ) async throws -> T {
        guard let response = try await perform(endpoint, json: true, allowRetry: allowRetry) else {
            return try await request(endpoint, responseType: responseType, allowRetry: false)
        }

        do {
            return try JSONDecoder.fotstat.decode(T.self, from: response.data)
        } catch {
            throw APIError.decodingError
        }
    }

    /// Binary download (e.g. xlsx 리포트). request()와 같은 인증·401 재발급 로직을
    /// 쓰되 JSON 디코딩 대신 원본 Data 와 서버가 준 파일명을 돌려준다.
    /// 파일명은 Content-Disposition 의 filename*(UTF-8) 를 파싱해 웹과 동일하게 맞춘다.
    func download(_ endpoint: Endpoint) async throws -> (data: Data, filename: String) {
        try await download(endpoint, allowRetry: true)
    }

    private func download(
        _ endpoint: Endpoint,
        allowRetry: Bool
    ) async throws -> (data: Data, filename: String) {
        guard let response = try await perform(endpoint, json: false, allowRetry: allowRetry) else {
            return try await download(endpoint, allowRetry: false)
        }
        let filename = Self.filename(from: response.http) ?? "report.xlsx"
        return (response.data, filename)
    }

    /// request()·download() 공통 전송. 요청을 만들어 보내고 2xx 면 응답을 돌려준다.
    /// 401 이면 refresh 토큰으로 한 번 조용히 재발급해 nil 을 돌려 호출자가 원래 요청을
    /// 다시 보내게 하고, 재발급이 안 되면 로그아웃한 뒤 .unauthorized 를 던진다.
    private func perform(
        _ endpoint: Endpoint,
        json: Bool,
        allowRetry: Bool
    ) async throws -> (data: Data, http: HTTPURLResponse)? {
        let sentToken = endpoint.requiresAuth ? AuthManager.shared.token : nil
        let req = try Self.makeRequest(endpoint, token: sentToken, json: json)

        let (data, response) = try await URLSession.shared.data(for: req)

        guard let http = response as? HTTPURLResponse else {
            throw APIError.unknown(URLError(.badServerResponse))
        }

        switch http.statusCode {
        case 200...299:
            return (data, http)
        case 401:
            // The access token expired. Try to silently renew it once with the
            // refresh token, then let the caller replay the original request.
            if endpoint.requiresAuth, allowRetry, await renewSession(staleToken: sentToken) {
                return nil
            }
            await MainActor.run { AuthManager.shared.logout() }
            throw APIError.unauthorized
        default:
            throw APIError.serverError(http.statusCode)
        }
    }

    /// Endpoint → URLRequest. `token` 이 있으면 Bearer 로 붙이고, `json` 이면
    /// Content-Type 과 JSON 본문(arrayBody 우선, 없으면 body)을 넣는다.
    private static func makeRequest(_ endpoint: Endpoint, token: String?, json: Bool) throws -> URLRequest {
        guard let url = URL(string: Config.baseURL + endpoint.path) else {
            throw APIError.invalidURL
        }

        var req = URLRequest(url: url)
        req.httpMethod = endpoint.method.rawValue
        if json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if json {
            if let arrayBody = endpoint.arrayBody {
                req.httpBody = try JSONSerialization.data(withJSONObject: arrayBody)
            } else if let body = endpoint.body {
                req.httpBody = try JSONSerialization.data(withJSONObject: body)
            }
        }
        return req
    }

    /// Content-Disposition 헤더에서 다운로드 파일명을 뽑는다.
    /// `filename*=UTF-8''<percent-encoded>` 를 우선하고, 없으면 `filename="..."`.
    private static func filename(from http: HTTPURLResponse) -> String? {
        guard let disposition = http.value(forHTTPHeaderField: "Content-Disposition") else {
            return nil
        }
        for part in disposition.components(separatedBy: ";") {
            let token = part.trimmingCharacters(in: .whitespaces)
            if let range = token.range(of: "filename*=UTF-8''") {
                let encoded = String(token[range.upperBound...])
                return encoded.removingPercentEncoding ?? encoded
            }
        }
        for part in disposition.components(separatedBy: ";") {
            let token = part.trimmingCharacters(in: .whitespaces)
            if token.hasPrefix("filename=") {
                let raw = String(token.dropFirst("filename=".count))
                return raw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }

    /// Renews the access token using the stored refresh token. Returns true if a
    /// valid session is now in place. Coalesced so concurrent 401s refresh once.
    private func renewSession(staleToken: String?) async -> Bool {
        await refresher.refresh {
            await Self.performRefresh(staleAccessToken: staleToken)
        }
    }

    private static func performRefresh(staleAccessToken: String?) async -> Bool {
        // AuthManager is MainActor-bound state; read its tokens on the main actor.
        let (currentToken, refreshToken) = await MainActor.run {
            (AuthManager.shared.token, AuthManager.shared.refreshToken)
        }
        // Another request may have already refreshed while this one was queued
        // behind the coordinator.
        if let currentToken, currentToken != staleAccessToken {
            return true
        }
        guard let refreshToken else {
            return false
        }

        // 공개 엔드포인트라 토큰 없이 보낸다. 본문은 문자열 하나라 직렬화가 실패하지 않는다.
        guard let req = try? makeRequest(.refresh(token: refreshToken), token: nil, json: true) else {
            return false
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return false
            }
            let auth = try JSONDecoder.fotstat.decode(AuthResponse.self, from: data)
            guard auth.code == "ok", let newToken = auth.token else {
                return false
            }
            await MainActor.run {
                AuthManager.shared.updateAfterRefresh(token: newToken, refresh: auth.refresh, user: auth.user)
            }
            return true
        } catch {
            return false
        }
    }
}

// MARK: - JSONDecoder 공통 설정

extension JSONDecoder {
    static let fotstat: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        decoder.dateDecodingStrategy = .formatted(formatter)
        return decoder
    }()
}
