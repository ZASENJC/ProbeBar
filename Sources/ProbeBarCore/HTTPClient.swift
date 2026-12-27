import Foundation

/// Lightweight `URLSession` wrapper that supports optional custom User-Agent
/// and optional self-signed TLS trust for both HTTP and WebSocket tasks.
public final class ProbeHTTPClient: NSObject, URLSessionDelegate, Sendable {
    public let customUserAgent: String
    public let acceptInvalidCerts: Bool
    public let timeoutSecs: TimeInterval
    private let session: URLSession

    public init(
        customUserAgent: String = "",
        acceptInvalidCerts: Bool = false,
        timeoutSecs: TimeInterval = 10
    ) {
        self.customUserAgent = customUserAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        self.acceptInvalidCerts = acceptInvalidCerts
        self.timeoutSecs = timeoutSecs
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeoutSecs
        config.timeoutIntervalForResource = max(timeoutSecs * 2, 30)
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        if !self.customUserAgent.isEmpty {
            config.httpAdditionalHeaders = ["User-Agent": self.customUserAgent]
        }
        // Build delegate bridge cleanly via a dedicated delegate object so self
        // does not need unsafe mutation.
        let delegate = TLSDelegate(acceptInvalidCerts: acceptInvalidCerts)
        self.session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        super.init()
    }

    deinit {
        session.invalidateAndCancel()
    }

    public func get(
        url: URL,
        headers: [String: String] = [:]
    ) async throws -> (statusCode: Int, data: Data) {
        var request = URLRequest(url: url, timeoutInterval: timeoutSecs)
        request.httpMethod = "GET"
        if !customUserAgent.isEmpty {
            request.setValue(customUserAgent, forHTTPHeaderField: "User-Agent")
        }
        for (k, v) in headers where !v.isEmpty {
            request.setValue(v, forHTTPHeaderField: k)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ProbeError.message("无效的 HTTP 响应")
        }
        return (http.statusCode, data)
    }

    public func webSocketTask(
        url: URL,
        headers: [String: String] = [:]
    ) -> URLSessionWebSocketTask {
        var request = URLRequest(url: url, timeoutInterval: timeoutSecs)
        if !customUserAgent.isEmpty {
            request.setValue(customUserAgent, forHTTPHeaderField: "User-Agent")
        }
        for (k, v) in headers where !v.isEmpty {
            request.setValue(v, forHTTPHeaderField: k)
        }
        return session.webSocketTask(with: request)
    }
}

private final class TLSDelegate: NSObject, URLSessionDelegate, Sendable {
    let acceptInvalidCerts: Bool

    init(acceptInvalidCerts: Bool) {
        self.acceptInvalidCerts = acceptInvalidCerts
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if acceptInvalidCerts,
           challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust
        {
            completionHandler(.useCredential, URLCredential(trust: trust))
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }
}
