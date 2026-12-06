import Foundation

/// One request the built-in Browser made or one page it was served, as the
/// Network view lists it.
///
/// WebKit gives an app two views of its traffic, and neither is complete:
/// a navigation's response (status and headers, no body, no request headers)
/// and the page's own `fetch` / `XMLHttpRequest` calls, which a script injected
/// into the page can wrap (headers and bodies, but nothing for images, styles
/// or plain script loads). Entries say which of the two they came from, so the
/// list never claims to be a full capture.
struct NetworkEntry: Identifiable, Equatable {
    enum Source: String {
        /// A page, frame or download the Browser was served.
        case navigation
        case fetch
        case xhr

        var title: String {
            switch self {
            case .navigation: return "page"
            case .fetch: return "fetch"
            case .xhr: return "xhr"
            }
        }
    }

    let id: UUID
    var startedAt: Date
    var source: Source
    var method: String
    var url: String
    var status: Int?
    var mimeType: String
    /// Empty for a navigation: WebKit does not hand the app what it sent.
    var requestHeaders: [HTTPHeaderField]
    var responseHeaders: [HTTPHeaderField]
    var requestBody: String?
    var responseBody: String?
    /// A body was cut at `NetworkCapture.maxBodyCharacters`.
    var bodyTruncated: Bool
    /// Milliseconds, where the page's script measured it.
    var duration: Double?
    /// Why it failed (a blocked or refused request), when it did.
    var failure: String?

    init(
        id: UUID = UUID(),
        startedAt: Date = Date(),
        source: Source,
        method: String,
        url: String,
        status: Int? = nil,
        mimeType: String = "",
        requestHeaders: [HTTPHeaderField] = [],
        responseHeaders: [HTTPHeaderField] = [],
        requestBody: String? = nil,
        responseBody: String? = nil,
        bodyTruncated: Bool = false,
        duration: Double? = nil,
        failure: String? = nil
    ) {
        self.id = id
        self.startedAt = startedAt
        self.source = source
        self.method = method
        self.url = url
        self.status = status
        self.mimeType = mimeType
        self.requestHeaders = requestHeaders
        self.responseHeaders = responseHeaders
        self.requestBody = requestBody
        self.responseBody = responseBody
        self.bodyTruncated = bodyTruncated
        self.duration = duration
        self.failure = failure
    }

    /// The request as the HTTP client's builder takes it. A navigation's request
    /// headers were never seen, so it comes out as a plain GET of its address.
    var requestSpec: HTTPRequestSpec {
        let body = (requestBody?.isEmpty == false) ? requestBody : nil
        return HTTPRequestSpec(
            method: HTTPMethod(method),
            url: url,
            headers: requestHeaders,
            body: body
        )
    }
}

/// Reading what the injected script reports, keeping the list within bounds, and
/// the script itself.
enum NetworkCapture {
    /// Plenty to read a JSON answer, without one large download filling memory.
    static let maxBodyCharacters = 256 * 1024
    static let maxEntries = 500

    /// The name the script posts to: `window.webkit.messageHandlers.<name>`.
    static let handlerName = "itermNetwork"

    /// An entry from what the injected script posted. Nil when it is not a
    /// request at all — a page posting to the same handler name must not be able
    /// to make the app misbehave, so every value is checked rather than trusted.
    static func entry(fromMessage body: Any, now: Date = Date()) -> NetworkEntry? {
        guard let message = body as? [String: Any],
              let kind = message["kind"] as? String,
              let source = NetworkEntry.Source(rawValue: kind), source != .navigation,
              let url = message["url"] as? String, !url.isEmpty else { return nil }
        let method = (message["method"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "GET"
        let status = (message["status"] as? NSNumber).map(\.intValue).flatMap { $0 > 0 ? $0 : nil }
        let duration = (message["duration"] as? NSNumber)?.doubleValue
        let requestBody = clip(message["reqBody"] as? String)
        let responseBody = clip(message["resBody"] as? String)
        let flaggedCut = (message["truncated"] as? Bool) ?? false
        return NetworkEntry(
            startedAt: now,
            source: source,
            method: String(method.prefix(16)).uppercased(),
            url: String(url.prefix(8192)),
            status: status,
            mimeType: String((message["mime"] as? String ?? "").prefix(200)),
            requestHeaders: headers(from: message["reqHeaders"]),
            responseHeaders: headers(from: message["resHeaders"]),
            requestBody: requestBody.text,
            responseBody: responseBody.text,
            bodyTruncated: flaggedCut || requestBody.cut || responseBody.cut,
            duration: duration,
            failure: (message["error"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(300)) }
        )
    }

    /// `[[name, value], …]` as the script builds it; anything else is no headers.
    static func headers(from value: Any?) -> [HTTPHeaderField] {
        guard let pairs = value as? [Any] else { return [] }
        var out: [HTTPHeaderField] = []
        for case let pair as [Any] in pairs.prefix(200) {
            guard pair.count == 2, let name = pair[0] as? String, let text = pair[1] as? String,
                  !name.isEmpty else { continue }
            out.append(HTTPHeaderField(name: String(name.prefix(200)), value: String(text.prefix(8192))))
        }
        return out
    }

    private static func clip(_ text: String?) -> (text: String?, cut: Bool) {
        guard let text else { return (nil, false) }
        guard text.count > maxBodyCharacters else { return (text, false) }
        return (String(text.prefix(maxBodyCharacters)), true)
    }

    /// Entries whose address, method, status, type or headers contain every word
    /// of `query`, case ignored.
    static func filter(_ entries: [NetworkEntry], query: String) -> [NetworkEntry] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return entries }
        return entries.filter { entry in
            let hay = ([entry.url, entry.method, entry.mimeType, entry.source.title,
                        entry.status.map(String.init) ?? ""]
                       + entry.responseHeaders.map { "\($0.name): \($0.value)" }).joined(separator: "\n").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }

    /// The script that wraps `fetch` and `XMLHttpRequest` in a page and posts each
    /// call, with its headers and a size-capped body, to `handlerName`.
    ///
    /// It runs in the page's own world because that is where `fetch` lives, so the
    /// page can see it and can post to the same handler. That is why `entry(fromMessage:)`
    /// checks everything it is given. It records and changes nothing about a call:
    /// every original is still called with the same arguments and its result returned.
    static var hookScript: String {
        #"""
        (function () {
          if (window.__itermNetworkHook) { return; }
          Object.defineProperty(window, '__itermNetworkHook', { value: true });
          var MAX = \#(maxBodyCharacters);
          function post(message) {
            try { window.webkit.messageHandlers.\#(handlerName).postMessage(message); } catch (e) {}
          }
          function clip(text) {
            if (typeof text !== 'string') { return [null, false]; }
            return text.length > MAX ? [text.slice(0, MAX), true] : [text, false];
          }
          function pairs(h) {
            var out = [];
            try {
              if (!h) { return out; }
              if (Array.isArray(h)) {
                h.forEach(function (p) { out.push([String(p[0]), String(p[1])]); });
              } else if (typeof h.forEach === 'function') {
                h.forEach(function (v, k) { out.push([String(k), String(v)]); });
              } else {
                Object.keys(h).forEach(function (k) { out.push([k, String(h[k])]); });
              }
            } catch (e) {}
            return out;
          }
          function absolute(url) {
            try { return new URL(String(url), document.baseURI).href; } catch (e) { return String(url); }
          }
          function parseRaw(raw) {
            var out = [];
            String(raw || '').split(/\r?\n/).forEach(function (line) {
              var i = line.indexOf(':');
              if (i > 0) { out.push([line.slice(0, i).trim(), line.slice(i + 1).trim()]); }
            });
            return out;
          }

          var originalFetch = window.fetch;
          if (typeof originalFetch === 'function') {
            window.fetch = function (input, init) {
              var started = Date.now();
              var method = 'GET', url = '', reqHeaders = [], reqBody = null;
              try {
                var isRequest = (typeof Request !== 'undefined') && (input instanceof Request);
                url = absolute(isRequest ? input.url : input);
                method = (init && init.method) || (isRequest ? input.method : 'GET') || 'GET';
                reqHeaders = pairs((init && init.headers) || (isRequest ? input.headers : null));
                if (init && typeof init.body === 'string') { reqBody = init.body; }
                else if (init && init.body) { reqBody = '[' + Object.prototype.toString.call(init.body) + ' body not captured]'; }
              } catch (e) {}
              var result = originalFetch.apply(this, arguments);
              result.then(function (response) {
                var type = '';
                try { type = response.headers.get('content-type') || ''; } catch (e) {}
                var done = function (text) {
                  var rb = clip(reqBody), res = clip(text);
                  post({ kind: 'fetch', method: String(method).toUpperCase(), url: url, status: response.status,
                         reqHeaders: reqHeaders, resHeaders: pairs(response.headers),
                         reqBody: rb[0], resBody: res[0], truncated: rb[1] || res[1],
                         duration: Date.now() - started, mime: type });
                };
                if (/text|json|xml|javascript|x-www-form|html|svg/i.test(type)) {
                  response.clone().text().then(done, function () { done(null); });
                } else { done(null); }
              }, function (error) {
                post({ kind: 'fetch', method: String(method).toUpperCase(), url: url, status: 0,
                       reqHeaders: reqHeaders, resHeaders: [], reqBody: clip(reqBody)[0],
                       duration: Date.now() - started, error: String(error) });
              });
              return result;
            };
          }

          var XHR = window.XMLHttpRequest;
          if (XHR && XHR.prototype) {
            var open = XHR.prototype.open, send = XHR.prototype.send, setHeader = XHR.prototype.setRequestHeader;
            XHR.prototype.open = function (method, url) {
              this.__iterm = { method: String(method).toUpperCase(), url: absolute(url), reqHeaders: [] };
              return open.apply(this, arguments);
            };
            XHR.prototype.setRequestHeader = function (name, value) {
              if (this.__iterm) { this.__iterm.reqHeaders.push([String(name), String(value)]); }
              return setHeader.apply(this, arguments);
            };
            XHR.prototype.send = function (body) {
              var info = this.__iterm, xhr = this;
              if (info) {
                info.started = Date.now();
                info.reqBody = (typeof body === 'string') ? body : null;
                xhr.addEventListener('loadend', function () {
                  var text = null;
                  try { if (xhr.responseType === '' || xhr.responseType === 'text') { text = xhr.responseText; } } catch (e) {}
                  var rb = clip(info.reqBody), res = clip(text), type = '';
                  try { type = xhr.getResponseHeader('content-type') || ''; } catch (e) {}
                  post({ kind: 'xhr', method: info.method, url: info.url, status: xhr.status,
                         reqHeaders: info.reqHeaders, resHeaders: parseRaw(xhr.getAllResponseHeaders()),
                         reqBody: rb[0], resBody: res[0], truncated: rb[1] || res[1],
                         duration: Date.now() - info.started, mime: type,
                         error: xhr.status === 0 ? 'failed or blocked' : null });
                });
              }
              return send.apply(this, arguments);
            };
          }
        })();
        """#
    }
}

/// Commands for the network tools in the terminal, built from an address in the
/// Network view — and from nothing else.
///
/// These are typed into a terminal, so the host is checked hard: only the
/// characters a hostname or an address can hold get through, and the result is
/// quoted as well. A page controls the addresses it asks for, and an address
/// that reached a shell as written could run anything.
enum NetworkTools {
    struct Target: Equatable {
        var host: String
        var port: Int
        var isAddress: Bool
        var isSecure: Bool
    }

    /// The host and port an address points at, or nil when it is not a web address
    /// with a host that is safe to put on a command line.
    static func target(from address: String) -> Target? {
        guard let components = URLComponents(string: address),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = components.host, !host.isEmpty else { return nil }
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        guard isSafeHost(host) else { return nil }
        let secure = scheme == "https"
        let port = components.port ?? (secure ? 443 : 80)
        guard (1...65535).contains(port) else { return nil }
        return Target(host: host, port: port, isAddress: isAddress(host), isSecure: secure)
    }

    /// Letters, digits, dots, hyphens and (for an IPv6 address) colons — and not
    /// starting with a hyphen, which a command would read as an option.
    static func isSafeHost(_ host: String) -> Bool {
        guard !host.isEmpty, host.count <= 253, !host.hasPrefix("-") else { return false }
        return host.unicodeScalars.allSatisfy { scalar in
            (scalar.value < 128) && (CharacterSet.alphanumerics.contains(scalar) || scalar == "." || scalar == "-" || scalar == ":")
        }
    }

    private static func isAddress(_ host: String) -> Bool {
        if host.contains(":") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { Int($0).map { (0...255).contains($0) } ?? false }
    }

    /// Which services and versions answer on the port the address uses.
    static func nmapCommand(for address: String) -> String? {
        guard let target = target(from: address) else { return nil }
        return "nmap -sV -p \(target.port) \(quoted(target.host))"
    }

    /// The most-used ports of the host, with service versions.
    static func nmapHostCommand(for address: String) -> String? {
        guard let target = target(from: address) else { return nil }
        return "nmap -sV \(quoted(target.host))"
    }

    /// A capture filter for the host and port, in tshark's and Wireshark's own
    /// (BPF) syntax.
    static func captureFilter(for address: String) -> String? {
        guard let target = target(from: address) else { return nil }
        return "host \(target.host) and port \(target.port)"
    }

    /// A display filter that shows the traffic to this host in a capture already made.
    /// A hostname is matched by name the server announced in TLS or sent as `Host`.
    static func displayFilter(for address: String) -> String? {
        guard let target = target(from: address) else { return nil }
        if target.isAddress { return "ip.addr == \(target.host)" }
        return "http.host == \"\(target.host)\" || tls.handshake.extensions_server_name == \"\(target.host)\""
    }

    /// Captures this host's traffic in the terminal. Needs the privileges tshark
    /// asks for on this Mac.
    static func tsharkCommand(for address: String) -> String? {
        guard let filter = captureFilter(for: address) else { return nil }
        return "tshark -f \(quoted(filter))"
    }

    /// Captures this host's traffic in the Wireshark window, starting at once.
    static func wiresharkCommand(for address: String) -> String? {
        guard let filter = captureFilter(for: address) else { return nil }
        return "wireshark -k -f \(quoted(filter))"
    }

    private static func quoted(_ value: String) -> String {
        guard value.contains(where: { !($0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == ":") }) else {
            return value
        }
        return "'" + value.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }
}
