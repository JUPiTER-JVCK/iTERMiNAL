import Foundation
import Network

final class HTTPFixture: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "test.step11.http")
    private let lock = NSLock()
    private var paths: [String] = []
    private var headerBlocks: [String] = []
    private var readiness: Result<UInt16, Error>?
    private var portWaiter: CheckedContinuation<UInt16, Error>?

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                if let port = self.listener.port { self.setReady(.success(port.rawValue)) }
            case .failed(let error): self.setReady(.failure(error))
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { connection.cancel(); return }
            connection.start(queue: self.queue)
            self.receive(connection, previous: Data())
        }
        listener.start(queue: queue)
    }

    var requests: [String] {
        lock.lock()
        defer { lock.unlock() }
        return paths
    }

    /// Each request's head, for checking what was sent with it.
    var heads: [String] {
        lock.lock()
        defer { lock.unlock() }
        return headerBlocks
    }

    func port() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                if let readiness = self.readiness { continuation.resume(with: readiness) }
                else { self.portWaiter = continuation }
            }
        }
    }

    func stop() { listener.cancel() }

    /// The pages of the crawl site: the start page links to eight pages, a
    /// redirect, a page robots.txt rules out and another site; `/crawl/p1` links
    /// one level deeper. Every other page links nowhere.
    static func crawlPage(_ path: String) -> String {
        var links: [String] = []
        switch path {
        case "/crawl/start":
            links = (1...8).map { "/crawl/p\($0)" } + ["/crawl/hop", "/crawl/private/x", "https://other.example/elsewhere"]
        case "/crawl/p1":
            links = ["/crawl/deep"]
        default:
            break
        }
        let anchors = links.map { "<a href=\"\($0)\">\($0)</a>" }.joined(separator: " ")
        return "<html><head><title>\(path)</title></head><body><h1>\(path)</h1>\(anchors)</body></html>"
    }
    deinit { listener.cancel() }

    private func setReady(_ result: Result<UInt16, Error>) {
        readiness = result
        portWaiter?.resume(with: result)
        portWaiter = nil
    }

    private func receive(_ connection: NWConnection, previous: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, complete, error in
            guard let self, error == nil else { connection.cancel(); return }
            let bytes = previous + (data ?? Data())
            let header = String(decoding: bytes, as: UTF8.self)
            if header.contains("\r\n\r\n"), let path = header.split(separator: " ").dropFirst().first {
                self.lock.lock()
                self.headerBlocks.append(header)
                self.lock.unlock()
                self.respond(connection, path: String(path))
            } else if complete || bytes.count >= 65_536 {
                connection.cancel()
            } else {
                self.receive(connection, previous: bytes)
            }
        }
    }

    private func respond(_ connection: NWConnection, path: String) {
        lock.lock()
        paths.append(path)
        lock.unlock()
        var headers = "HTTP/1.1 200 OK\r\n"
        let body: Data
        switch path {
        case "/redirect":
            headers = "HTTP/1.1 302 Found\r\nLocation: /text\r\n"
            body = Data()
        case "/redirect-localhost":
            // O2: the same server under another host name, so a redirect leaves the host.
            headers = "HTTP/1.1 302 Found\r\nLocation: http://localhost:\(listener.port?.rawValue ?? 0)/text\r\n"
            body = Data()
        case "/headers":
            // Phase 5 (V17): repeats, a long value and an empty one, in this order.
            headers += "Content-Type: text/plain\r\nSet-Cookie: a=1; Path=/\r\nX-Long: \(String(repeating: "v", count: 2_000))\r\n"
                + "Set-Cookie: b=2; Path=/\r\nX-Empty:\r\n"
            body = Data("hello".utf8)
        case "/binary":
            headers += "Content-Type: application/octet-stream\r\n"
            body = Data(repeating: 0xff, count: 65_537)
        // Phase 9: more formats and states for Extract and the hosts (V08, V29, 8.4).
        case "/csv":
            headers += "Content-Type: text/csv\r\n"
            body = Data("name,address\nalpha,/crawl/p1\nbeta,/crawl/p2\ngamma,/crawl/p3\n".utf8)
        case "/empty":
            headers += "Content-Type: text/html; charset=utf-8\r\n"
            body = Data("<html><head><title>Empty</title></head><body></body></html>".utf8)
        case "/slow":
            headers += "Content-Type: text/plain\r\n"
            body = Data("slow".utf8)
            headers += "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            let reply = Data(headers.utf8) + body
            queue.asyncAfter(deadline: .now() + 1.5) {
                connection.send(content: reply, completion: .contentProcessed { _ in connection.cancel() })
            }
            return
        case "/error":
            headers = "HTTP/1.1 500 Internal Server Error\r\nContent-Type: text/plain\r\n"
            body = Data("synthetic failure".utf8)
        case "/big-headers":
            headers += "Content-Type: text/plain\r\n"
            for index in 0..<60 { headers += "X-Big-\(index): \(String(repeating: "h", count: 400))\r\n" }
            body = Data("big".utf8)
        // Phase 7: a small site for the crawler. robots.txt rules out /crawl/private,
        // which the start page links to and /crawl/hop redirects to.
        case "/robots.txt":
            headers += "Content-Type: text/plain\r\n"
            body = Data("User-agent: *\nDisallow: /crawl/private\n".utf8)
        case "/crawl/hop":
            headers = "HTTP/1.1 302 Found\r\nLocation: /crawl/private/y\r\n"
            body = Data()
        case let page where page.hasPrefix("/crawl/"):
            headers += "Content-Type: text/html; charset=utf-8\r\n"
            body = Data(Self.crawlPage(page).utf8)
        default:
            headers += "Content-Type: text/plain\r\nX-Repeat: one\r\nX-Repeat: two\r\n"
            body = Data("hello".utf8)
        }
        headers += "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(headers.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
    }
}
