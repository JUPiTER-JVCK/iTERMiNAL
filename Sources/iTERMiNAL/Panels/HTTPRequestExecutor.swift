import Foundation
import Security

/// Things that stop a request from completing at all. A non-2xx status is
/// *not* one of these — showing a 404 or a 500 is the whole point of an
/// HTTP client, so `HTTPRequestExecutor.execute` returns a summary for any
/// status code it actually gets back. These cases are reserved for nothing
/// coming back at all.
enum HTTPClientError: LocalizedError {
    case invalidURL(String)
    case unsupportedScheme(String)
    case plainHTTPBlocked(host: String)
    case transport(String)
    case responseTooLarge(Int)
    /// The request ran out of the time Settings gives it, in seconds.
    case timedOut(seconds: Int)
    /// A method that has a space or other character in it that could end the
    /// request line early.
    case invalidMethod(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL(let value):
            return "That doesn't look like a URL: \(value)"
        case .unsupportedScheme(let scheme):
            return "This app's HTTP client only sends http or https requests, not \(scheme)."
        case .plainHTTPBlocked(let host):
            return "This app's network policy only allows plain HTTP to this Mac itself. "
                + "\(host) would need https, or it may not support that."
        case .transport(let message):
            return "Request failed: \(message)"
        case .responseTooLarge(let limit):
            return "The response passed the configured limit (\(limit) bytes) and was cancelled."
        case .timedOut(let seconds):
            return "The request took longer than \(seconds) seconds and was stopped."
        case .invalidMethod(let method):
            return "“\(method)” can't be used as a method: it may only have letters, digits and a few symbols, no spaces."
        case .cancelled:
            return "The request was cancelled."
        }
    }
}

/// Sends one `HTTPRequestSpec` and returns what came back. This is the one
/// place a request is actually sent — the UI-bound model and, later, the
/// scripting API both go through it, so the timeout, redirect policy, byte
/// cap, and the plain-HTTP policy check are never duplicated.
///
/// Uses ordinary system TLS trust, with no certificate pinning and no ATS
/// exception beyond what already exists in this app: HTTPS to any host is
/// already permitted; plain HTTP only to this Mac itself. Proxmox's
/// trust-on-first-use pinning exists because Proxmox ships a known
/// self-signed certificate — an arbitrary third-party API gets no such
/// special treatment, the same as the AI assistant's client.
final class HTTPRequestExecutor {
    /// `sameOriginRedirectsOnly` is for requests this app makes on a site's
    /// behalf — the site explorer reading robots.txt, a sitemap, or one page
    /// of the site being mapped. A redirect that leaves the origin is not
    /// followed: the 3xx comes back as the response, `Location` and all, and
    /// the caller decides. Without it, a site could point its own robots.txt
    /// at an address of its choosing — an internal host, say — and have this
    /// app fetch it.
    ///
    /// `maxResponseBytes` asks for a lower cap than the setting's, never a
    /// higher one. `acceptResponse` sees the status line and headers before any
    /// of the body is taken: saying no ends the request there, and what comes
    /// back is the headers with an empty body — a crawl uses it to not download
    /// a picture it was never going to read.
    ///
    /// `followRedirectTo` is asked about where each redirect points before it is
    /// followed. Saying no hands the 3xx back, as `sameOriginRedirectsOnly` does
    /// — a crawl uses it to not go where robots.txt asks it not to, however it
    /// was sent there.
    func execute(
        _ spec: HTTPRequestSpec,
        settings: AppSettings,
        sameOriginRedirectsOnly: Bool = false,
        maxResponseBytes: Int? = nil,
        acceptResponse: ((HTTPURLResponse) -> Bool)? = nil,
        followRedirectTo: ((URL) -> Bool)? = nil
    ) async throws -> HTTPResponseSummary {
        guard HTTPMethod.isValid(spec.method.rawValue) else {
            throw HTTPClientError.invalidMethod(spec.method.rawValue)
        }
        guard let url = HTTPMessage.normalizedURL(from: spec.url), let host = url.host, !host.isEmpty else {
            throw HTTPClientError.invalidURL(spec.url)
        }
        // Only http/https are ever sent — anything else (ftp, file, ws, a
        // custom scheme) falls through the policy check below unnoticed
        // otherwise, since that check only special-cases "http".
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw HTTPClientError.unsupportedScheme(url.scheme ?? spec.url)
        }
        if scheme == "http", !AssistantDestination.isLoopback(host: host) {
            throw HTTPClientError.plainHTTPBlocked(host: host)
        }

        var request = URLRequest(url: url)
        request.httpMethod = spec.method.rawValue
        // `addValue`, not `setValue`: the builder allows more than one row
        // with the same header name, and `setValue` would silently drop
        // every row but the last instead of sending them all.
        for header in spec.headers where !header.name.isEmpty {
            request.addValue(header.value, forHTTPHeaderField: header.name)
        }
        if let body = spec.body, !body.isEmpty, !HTTPMethod.bodylessByConvention.contains(spec.method) {
            request.httpBody = body.data(using: .utf8)
        }

        let startedAt = Date()
        let runner = SizeLimitingRedirectRunner(
            followRedirects: settings.httpFollowRedirects,
            sameOriginRedirectsOnly: sameOriginRedirectsOnly,
            maxResponseBytes: min(maxResponseBytes ?? Int.max, settings.httpMaxResponseBytes),
            acceptResponse: acceptResponse,
            followRedirectTo: followRedirectTo
        )
        let (data, http) = try await runner.run(request, timeout: settings.httpRequestTimeout)
        let duration = Date().timeIntervalSince(startedAt)
        var connection = runner.connection
        if let status = connection.hops.indices.last { connection.hops[status].status = http.statusCode }

        let headers = http.allHeaderFields.compactMap { key, value -> HTTPHeaderField? in
            guard let name = key as? String else { return nil }
            return HTTPHeaderField(name: name, value: "\(value)")
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }

        return HTTPResponseSummary(
            statusCode: http.statusCode,
            headers: headers,
            body: data,
            finalURL: http.url?.absoluteString ?? url.absoluteString,
            startedAt: startedAt,
            duration: duration,
            connection: connection
        )
    }
}

/// The `URLSessionDataDelegate` that gives `execute` real control over
/// redirects and a real, streaming byte cap.
///
/// `URLSession.data(for:delegate:)` — the convenient async form — only
/// accepts a `URLSessionTaskDelegate`, with no callback for bytes as they
/// arrive, so a byte cap enforced through it could only ever punish a
/// response after the whole thing was already buffered in memory. This
/// delegate's `didReceive data:` sees every chunk as it lands and cancels
/// the task the moment the running total passes the cap, so a huge or
/// runaway response is never fully downloaded in the first place.
///
/// One of these is created per request, never shared or reused — its
/// accumulator and one-shot continuation would otherwise leak state between
/// requests that have nothing to do with each other.
private final class SizeLimitingRedirectRunner: NSObject, URLSessionDataDelegate {
    private let followRedirects: Bool
    private let sameOriginRedirectsOnly: Bool
    private let maxResponseBytes: Int
    private let acceptResponse: ((HTTPURLResponse) -> Bool)?
    private let followRedirectTo: ((URL) -> Bool)?
    private var accumulated = Data()
    private var timeoutSeconds = 0
    private var exceededLimit = false
    private var stoppedAtHeaders = false
    private var continuation: CheckedContinuation<(Data, HTTPURLResponse), Error>?
    /// Guards `cancelRequested` and `transferStarted`: which of "cancel" and
    /// "start" came first (see `run`).
    private let gate = NSLock()
    private var cancelRequested = false
    private var transferStarted = false
    /// What the connection was, recorded as it happened: read once `run` returns.
    private(set) var connection = ConnectionDetails()

    init(
        followRedirects: Bool, sameOriginRedirectsOnly: Bool, maxResponseBytes: Int,
        acceptResponse: ((HTTPURLResponse) -> Bool)? = nil,
        followRedirectTo: ((URL) -> Bool)? = nil
    ) {
        self.followRedirects = followRedirects
        self.sameOriginRedirectsOnly = sameOriginRedirectsOnly
        self.maxResponseBytes = maxResponseBytes
        self.acceptResponse = acceptResponse
        self.followRedirectTo = followRedirectTo
    }

    func run(_ request: URLRequest, timeout: TimeInterval) async throws -> (Data, HTTPURLResponse) {
        timeoutSeconds = Int(timeout)
        let configuration = URLSessionConfiguration.ephemeral
        // `timeoutIntervalForRequest` alone is an *inactivity* timeout — a
        // server that keeps trickling a byte every few seconds would never
        // trip it. Settings presents this one number as how long a request
        // is given before giving up, so it needs to cap the whole transfer
        // too, not just a gap in it.
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        let task = session.dataTask(with: request)
        // A `CheckedContinuation` has no idea the wrapping Swift `Task` was
        // cancelled — cancelling `sendTask` in `HTTPClientModel` would
        // otherwise only stop the UI from waiting, while the real transfer
        // (and any redirects it's still following) kept running to
        // completion in the background. `withTaskCancellationHandler` wires
        // real cancellation through to the data task that is actually doing
        // the work.
        //
        // The handler and the body can run in either order, and on different
        // threads: a Task that is cancelled before it gets here runs `onCancel`
        // first. Cancelling a data task that was never resumed is not a promise
        // of a completion callback, and the callback may in any case come before
        // the continuation exists — either way nothing would ever resume it and
        // the request would hang (Stop pressed right after a crawl's Start).
        // So one lock decides which came first: a cancel that came first means
        // the transfer is never started and the request ends as cancelled; one
        // that comes after has a started task to cancel and a continuation to
        // be completed through the delegate.
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.lock()
                if cancelRequested {
                    gate.unlock()
                    session.invalidateAndCancel()
                    continuation.resume(throwing: HTTPClientError.cancelled)
                    return
                }
                self.continuation = continuation
                task.resume()
                transferStarted = true
                gate.unlock()
            }
        } onCancel: {
            gate.lock()
            cancelRequested = true
            let running = transferStarted
            gate.unlock()
            if running { task.cancel() }
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        // The headers are in; the body has not been asked for yet.
        if let acceptResponse, let http = response as? HTTPURLResponse, !acceptResponse(http) {
            stoppedAtHeaders = true
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    /// Records the certificates the server presented and the system's verdict on
    /// them, then answers exactly as `URLSession` does with no delegate at all:
    /// `.performDefaultHandling`. Nothing here changes whether a connection is
    /// trusted — Proxmox's pinned certificates are not consulted by the HTTP
    /// client, and nothing is ever accepted that the system refuses.
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            let chain = (SecTrustCopyCertificateChain(trust) as? [SecCertificate]) ?? []
            var error: CFError?
            let trusted = SecTrustEvaluateWithError(trust, &error)
            connection.host = challenge.protectionSpace.host
            connection.certificates = chain.map { Array(SecCertificateCopyData($0) as Data) }
            connection.trust = trusted
                ? .trusted
                : .refused(error.map { CFErrorCopyDescription($0) as String } ?? "The system did not trust this certificate.")
        }
        completionHandler(.performDefaultHandling, nil)
    }

    /// Each hop's protocol, TLS, address and timings.
    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        connection.measuredTaskDuration = metrics.taskInterval.duration
        connection.hops = metrics.transactionMetrics.map { t in
            ConnectionDetails.Hop(
                url: t.request.url?.absoluteString ?? "",
                status: (t.response as? HTTPURLResponse)?.statusCode,
                protocolName: t.networkProtocolName,
                tlsVersion: t.negotiatedTLSProtocolVersion.map { ConnectionDetails.tlsVersionName($0.rawValue) },
                cipherSuite: t.negotiatedTLSCipherSuite.map { ConnectionDetails.cipherSuiteName($0.rawValue) },
                remoteAddress: t.remoteAddress,
                remotePort: t.remotePort,
                reusedConnection: t.isReusedConnection,
                proxy: t.isProxyConnection,
                timing: .from(
                    origin: metrics.taskInterval.start, dnsStart: t.domainLookupStartDate, dnsEnd: t.domainLookupEndDate,
                    connectStart: t.connectStartDate, connectEnd: t.connectEndDate,
                    secureStart: t.secureConnectionStartDate, secureEnd: t.secureConnectionEndDate,
                    requestStart: t.requestStartDate, requestEnd: t.requestEndDate,
                    responseStart: t.responseStartDate, responseEnd: t.responseEndDate
                )
            )
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        accumulated.append(data)
        if accumulated.count > maxResponseBytes {
            exceededLimit = true
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer {
            continuation = nil
            session.finishTasksAndInvalidate()
        }
        // Stopped on purpose at the headers: that is an answer, not a failure.
        if stoppedAtHeaders, let http = task.response as? HTTPURLResponse {
            continuation?.resume(returning: (Data(), http))
            return
        }
        if exceededLimit {
            continuation?.resume(throwing: HTTPClientError.responseTooLarge(maxResponseBytes))
            return
        }
        if let error {
            let code = (error as NSError).code
            if code == NSURLErrorCancelled {
                continuation?.resume(throwing: HTTPClientError.cancelled)
            } else if code == NSURLErrorTimedOut {
                continuation?.resume(throwing: HTTPClientError.timedOut(seconds: timeoutSeconds))
            } else {
                continuation?.resume(throwing: HTTPClientError.transport(error.localizedDescription))
            }
            return
        }
        guard let http = task.response as? HTTPURLResponse else {
            continuation?.resume(throwing: HTTPClientError.transport("Unexpected response type."))
            return
        }
        continuation?.resume(returning: (accumulated, http))
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard followRedirects, isRedirectAllowed(request) else {
            completionHandler(nil)
            return
        }
        // Compared with where the request *started*, not the hop before: a
        // chain that wanders off and back is still not the site it began at.
        if sameOriginRedirectsOnly,
           let original = task.originalRequest?.url, let target = request.url,
           !isSameOrigin(original, target) {
            // `nil` hands the 3xx itself back as the response.
            completionHandler(nil)
            return
        }
        if let followRedirectTo, let target = request.url, !followRedirectTo(target) {
            completionHandler(nil)
            return
        }
        completionHandler(sanitizedForRedirect(request, from: task))
    }

    /// The same plain-HTTP policy `execute` checks on the request it builds,
    /// re-applied to where a redirect actually points — a server redirecting
    /// an `https://` request to `http://some-other-host` would otherwise
    /// resend it, headers and all, in cleartext to a host that never agreed
    /// to the policy the first request's URL was checked against.
    private func isRedirectAllowed(_ request: URLRequest) -> Bool {
        guard let url = request.url, let host = url.host, !host.isEmpty else { return false }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        if scheme == "http" {
            return AssistantDestination.isLoopback(host: host)
        }
        return true
    }

    /// `URLSession` carries the original request's headers into a redirect
    /// unmodified — `Authorization`, `Cookie`, anything typed into the
    /// builder — even when the scheme/loopback check above allows the
    /// target through. That's fine for a same-origin redirect (a trailing
    /// slash, a path move), but a cross-origin one otherwise hands
    /// whatever credentials this request carried to a *different* host —
    /// exactly what a malicious or compromised endpoint could exploit with
    /// nothing more than a single 3xx response. Strip the headers HTTP
    /// itself defines as credential-bearing whenever the origin changes;
    /// leave every header alone when it doesn't.
    private func sanitizedForRedirect(_ request: URLRequest, from task: URLSessionTask) -> URLRequest {
        guard let originalURL = task.originalRequest?.url, let redirectURL = request.url,
              !isSameOrigin(originalURL, redirectURL) else {
            return request
        }
        var sanitized = request
        for header in ["Authorization", "Proxy-Authorization", "Cookie"] {
            sanitized.setValue(nil, forHTTPHeaderField: header)
        }
        return sanitized
    }

    private func isSameOrigin(_ lhs: URL, _ rhs: URL) -> Bool {
        func effectivePort(_ url: URL) -> Int {
            url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
        }
        return lhs.scheme?.lowercased() == rhs.scheme?.lowercased()
            && lhs.host?.lowercased() == rhs.host?.lowercased()
            && effectivePort(lhs) == effectivePort(rhs)
    }
}
