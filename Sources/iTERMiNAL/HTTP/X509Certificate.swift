import Foundation

/// An X.509 certificate, read from its DER bytes over `ASN1Node`: what the HTTP
/// client's Connection tab and Lookup's certificate probe show.
///
/// It reads what people look at — subject, issuer, validity, the names it
/// covers, the key, constraints and usages, where to check revocation, how many
/// Certificate Transparency timestamps it carries — and lists every extension it
/// does not read by OID name with its bytes, so nothing is hidden. It decides
/// nothing about trust: that is the system's verdict, shown beside this.
///
/// Foundation only, so it is checked off a Mac against certificates made with
/// openssl.
struct X509Certificate: Equatable {
    struct Attribute: Equatable {
        /// `CN`, `O`… or the OID when there is no short name.
        let name: String
        let value: String
    }

    enum AltName: Equatable {
        case dns(String)
        case ip(String)
        case email(String)
        case uri(String)

        var text: String {
            switch self {
            case .dns(let name): return name
            case .ip(let address): return address
            case .email(let address): return address
            case .uri(let uri): return uri
            }
        }
    }

    struct PublicKey: Equatable {
        /// `RSA`, `EC`, `Ed25519`…
        let algorithm: String
        let bits: Int?
        /// `P-256` and the like, for an EC key.
        let curve: String?

        var text: String {
            var parts = [algorithm]
            if let curve { parts.append(curve) }
            if let bits { parts.append("\(bits) bits") }
            return parts.joined(separator: " ")
        }
    }

    struct Extension: Equatable {
        let oid: String
        let name: String?
        let critical: Bool
        /// Whether this reader understood it; one it did not is still listed.
        let understood: Bool
        let value: [UInt8]
    }

    let der: [UInt8]
    let version: Int
    let serialHex: String
    let signatureAlgorithm: String
    let issuer: [Attribute]
    let subject: [Attribute]
    let notBefore: Date
    let notAfter: Date
    let publicKey: PublicKey
    var altNames: [AltName] = []
    var isCA: Bool?
    var pathLength: Int?
    var keyUsage: [String] = []
    var extendedKeyUsage: [String] = []
    var ocspURLs: [String] = []
    var caIssuerURLs: [String] = []
    var crlURLs: [String] = []
    /// Signed Certificate Timestamps embedded in it, counted, not verified.
    var embeddedSCTs: Int?
    var subjectKeyID: String?
    var extensions: [Extension] = []

    // MARK: How it reads

    var commonName: String? { subject.last { $0.name == "CN" }?.value }
    var issuerCommonName: String? { issuer.last { $0.name == "CN" }?.value }

    /// `CN=api.example.com, O=Example Org, C=US`, most specific first.
    static func text(of name: [Attribute]) -> String {
        name.reversed().map { "\($0.name)=\($0.value)" }.joined(separator: ", ")
    }

    var isSelfIssued: Bool { issuer == subject }

    /// Whole days until it expires, negative once it has.
    func daysRemaining(now: Date = Date()) -> Int {
        Int((notAfter.timeIntervalSince(now) / 86_400).rounded(.down))
    }

    func fingerprint(_ algorithm: DigestAlgorithm) -> String {
        algorithm.digest(der).map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    var pem: String {
        let base64 = Data(der).base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        return "-----BEGIN CERTIFICATE-----\n\(base64)\n-----END CERTIFICATE-----\n"
    }

    /// Whether `host` is one of the names it covers, by RFC 6125: a DNS name
    /// exactly, ignoring case and a trailing dot, or a `*.` wildcard standing for
    /// exactly one whole label; an IP address only against an IP entry. Only the
    /// subject alternative names count — macOS no longer reads a common name.
    func covers(host: String) -> Bool {
        var name = host.lowercased()
        if name.hasSuffix(".") { name.removeLast() }
        if name.hasPrefix("[") && name.hasSuffix("]") { name = String(name.dropFirst().dropLast()) }
        if let address = Self.ipBytes(name) {
            return altNames.contains { if case .ip(let text) = $0 { return Self.ipBytes(text) == address } else { return false } }
        }
        return altNames.contains { alt in
            guard case .dns(var pattern) = alt else { return false }
            pattern = pattern.lowercased()
            if pattern.hasSuffix(".") { pattern.removeLast() }
            if pattern == name { return true }
            guard pattern.hasPrefix("*."), !pattern.dropFirst(2).contains("*") else { return false }
            let suffix = String(pattern.dropFirst(1))
            guard name.hasSuffix(suffix) else { return false }
            let label = name.dropLast(suffix.count)
            return !label.isEmpty && !label.contains(".")
        }
    }

    // MARK: Reading

    struct Problem: Error, Equatable {
        let message: String
    }

    static func parse(_ der: [UInt8]) -> Result<X509Certificate, Problem> {
        guard case .success(let nodes) = ASN1.parse(der), let certificate = nodes.first,
              certificate.isUniversal(16), certificate.children.count >= 3 else {
            return .failure(Problem(message: "This is not a certificate in DER form."))
        }
        let tbs = certificate.children[0]
        guard tbs.isUniversal(16) else { return .failure(Problem(message: "The certificate has no body.")) }
        var fields = tbs.children[...]
        var version = 1
        if let first = fields.first, first.tagClass == .contextSpecific, first.tagNumber == 0 {
            if let number = first.children.first, number.isUniversal(2), let value = number.value.last {
                version = Int(value) + 1
            }
            fields = fields.dropFirst()
        }
        guard fields.count >= 6 else { return .failure(Problem(message: "The certificate's body is cut short.")) }
        let items = Array(fields)
        let serial = items[0], validity = items[3], keyInfo = items[5]
        guard serial.isUniversal(2), validity.isUniversal(16), validity.children.count == 2,
              let notBefore = date(validity.children[0]), let notAfter = date(validity.children[1]),
              keyInfo.isUniversal(16) else {
            return .failure(Problem(message: "The certificate's serial number, dates or key could not be read."))
        }

        var certificateValue = X509Certificate(
            der: der,
            version: version,
            serialHex: serial.value.map { String(format: "%02X", $0) }.joined(separator: ":"),
            signatureAlgorithm: algorithmName(certificate.children[1]),
            issuer: name(items[2]),
            subject: name(items[4]),
            notBefore: notBefore,
            notAfter: notAfter,
            publicKey: publicKey(keyInfo)
        )
        if let extensionsNode = items.dropFirst(6).first(where: { $0.tagClass == .contextSpecific && $0.tagNumber == 3 }),
           let list = extensionsNode.children.first {
            for ext in list.children { certificateValue.read(ext) }
        }
        return .success(certificateValue)
    }

    /// A certificate's DER from PEM text: every `CERTIFICATE` block, in order.
    static func derBlocks(fromPEM text: String) -> [[UInt8]] {
        var out: [[UInt8]] = []
        var rest = Substring(text)
        while let begin = rest.range(of: "-----BEGIN CERTIFICATE-----"),
              let end = rest[begin.upperBound...].range(of: "-----END CERTIFICATE-----") {
            let body = rest[begin.upperBound..<end.lowerBound].filter { !$0.isWhitespace }
            if let data = Data(base64Encoded: String(body)) { out.append(Array(data)) }
            rest = rest[end.upperBound...]
        }
        return out
    }

    // MARK: Parts

    private static let attributeNames: [String: String] = [
        "2.5.4.3": "CN", "2.5.4.6": "C", "2.5.4.7": "L", "2.5.4.8": "ST", "2.5.4.10": "O", "2.5.4.11": "OU",
        "2.5.4.5": "serialNumber", "2.5.4.97": "organizationIdentifier", "1.2.840.113549.1.9.1": "emailAddress",
        "0.9.2342.19200300.100.1.25": "DC", "2.5.4.9": "street", "2.5.4.17": "postalCode",
    ]

    private static func name(_ node: ASN1Node) -> [Attribute] {
        var out: [Attribute] = []
        for set in node.children {
            for pair in set.children where pair.children.count >= 2 {
                let oid = ASN1.oidString(pair.children[0].value)
                out.append(Attribute(name: attributeNames[oid] ?? oid, value: string(pair.children[1]) ?? "(not text)"))
            }
        }
        return out
    }

    /// The text of a string element: UTF8String, PrintableString, IA5String,
    /// T61String (read as Latin-1), or BMPString (UTF-16).
    private static func string(_ node: ASN1Node) -> String? {
        guard node.tagClass == .universal else { return String(bytes: node.value, encoding: .utf8) }
        switch node.tagNumber {
        case 12, 19, 22, 26: return String(bytes: node.value, encoding: .utf8)
        case 20: return String(bytes: node.value, encoding: .isoLatin1)
        case 30: return String(bytes: node.value, encoding: .utf16BigEndian)
        default: return String(bytes: node.value, encoding: .utf8)
        }
    }

    private static func date(_ node: ASN1Node) -> Date? {
        guard node.tagClass == .universal, node.tagNumber == 23 || node.tagNumber == 24,
              let text = String(bytes: node.value, encoding: .ascii), text.hasSuffix("Z") else { return nil }
        var digits = Array(text.dropLast())
        guard digits.allSatisfy(\.isNumber) else { return nil }
        var components = DateComponents()
        components.timeZone = TimeZone(identifier: "UTC")
        if node.tagNumber == 23 {
            guard digits.count == 12 else { return nil }
            let yy = Int(String(digits[0..<2])) ?? 0
            components.year = yy >= 50 ? 1900 + yy : 2000 + yy
            digits.removeFirst(2)
        } else {
            guard digits.count == 14 else { return nil }
            components.year = Int(String(digits[0..<4]))
            digits.removeFirst(4)
        }
        func pair(_ i: Int) -> Int? { Int(String(digits[i..<(i + 2)])) }
        components.month = pair(0)
        components.day = pair(2)
        components.hour = pair(4)
        components.minute = pair(6)
        components.second = pair(8)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: components)
    }

    private static func algorithmName(_ node: ASN1Node) -> String {
        guard let oid = node.children.first, oid.isUniversal(6) else { return "unknown" }
        let dotted = ASN1.oidString(oid.value)
        return ASN1.oidNames[dotted] ?? dotted
    }

    private static func publicKey(_ info: ASN1Node) -> PublicKey {
        guard info.children.count == 2, let algorithm = info.children[0].children.first, algorithm.isUniversal(6) else {
            return PublicKey(algorithm: "unknown", bits: nil, curve: nil)
        }
        let oid = ASN1.oidString(algorithm.value)
        let key = info.children[1].value.dropFirst()  // the BIT STRING's unused-bits byte
        switch oid {
        case "1.2.840.113549.1.1.1":
            // A SEQUENCE of the modulus and the exponent.
            if case .success(let nodes) = ASN1.parse(Array(key)), let modulus = nodes.first?.children.first, modulus.isUniversal(2) {
                let bytes = modulus.value.drop { $0 == 0 }
                let leading = bytes.first.map { 8 - $0.leadingZeroBitCount } ?? 0
                return PublicKey(algorithm: "RSA", bits: max(0, (bytes.count - 1) * 8 + leading), curve: nil)
            }
            return PublicKey(algorithm: "RSA", bits: nil, curve: nil)
        case "1.2.840.10045.2.1":
            let curveOID = info.children[0].children.dropFirst().first.map { ASN1.oidString($0.value) }
            let curves = ["1.2.840.10045.3.1.7": ("P-256", 256), "1.3.132.0.34": ("P-384", 384), "1.3.132.0.35": ("P-521", 521),
                          "1.3.132.0.10": ("secp256k1", 256)]
            let curve = curveOID.flatMap { curves[$0] }
            return PublicKey(algorithm: "EC", bits: curve?.1, curve: curve?.0 ?? curveOID)
        case "1.3.101.112": return PublicKey(algorithm: "Ed25519", bits: 256, curve: nil)
        case "1.3.101.113": return PublicKey(algorithm: "Ed448", bits: 456, curve: nil)
        default: return PublicKey(algorithm: ASN1.oidNames[oid] ?? oid, bits: nil, curve: nil)
        }
    }

    private static let keyUsageNames = [
        "Digital signature", "Non-repudiation", "Key encipherment", "Data encipherment",
        "Key agreement", "Certificate signing", "CRL signing", "Encipher only", "Decipher only",
    ]

    private static let extendedKeyUsageNames = [
        "1.3.6.1.5.5.7.3.1": "TLS server", "1.3.6.1.5.5.7.3.2": "TLS client", "1.3.6.1.5.5.7.3.3": "Code signing",
        "1.3.6.1.5.5.7.3.4": "Email", "1.3.6.1.5.5.7.3.8": "Time stamping", "1.3.6.1.5.5.7.3.9": "OCSP signing",
        "2.5.29.37.0": "Any",
    ]

    private mutating func read(_ ext: ASN1Node) {
        guard let oidNode = ext.children.first, oidNode.isUniversal(6), let valueNode = ext.children.last,
              valueNode.isUniversal(4) else { return }
        let oid = ASN1.oidString(oidNode.value)
        let critical = ext.children.count == 3 && ext.children[1].isUniversal(1) && ext.children[1].value.first.map { $0 != 0 } == true
        let inner: ASN1Node? = {
            if case .success(let nodes) = ASN1.parse(valueNode.value) { return nodes.first }
            return nil
        }()
        var understood = true
        switch oid {
        case "2.5.29.17":
            for general in inner?.children ?? [] where general.tagClass == .contextSpecific {
                switch general.tagNumber {
                case 1: altNames.append(.email(String(decoding: general.value, as: UTF8.self)))
                case 2: altNames.append(.dns(String(decoding: general.value, as: UTF8.self)))
                case 6: altNames.append(.uri(String(decoding: general.value, as: UTF8.self)))
                case 7: if let text = Self.ipText(general.value) { altNames.append(.ip(text)) }
                default: break
                }
            }
        case "2.5.29.19":
            let children = inner?.children ?? []
            isCA = children.first { $0.isUniversal(1) }?.value.first.map { $0 != 0 } ?? false
            pathLength = children.first { $0.isUniversal(2) }.flatMap { $0.value.last.map(Int.init) }
        case "2.5.29.15":
            if let bits = inner, bits.isUniversal(3), bits.value.count >= 2 {
                for (index, name) in Self.keyUsageNames.enumerated() {
                    let byte = 1 + index / 8
                    if byte < bits.value.count, bits.value[byte] & (0x80 >> (index % 8)) != 0 { keyUsage.append(name) }
                }
            }
        case "2.5.29.37":
            extendedKeyUsage = (inner?.children ?? []).filter { $0.isUniversal(6) }.map {
                let dotted = ASN1.oidString($0.value)
                return Self.extendedKeyUsageNames[dotted] ?? dotted
            }
        case "1.3.6.1.5.5.7.1.1":
            for description in inner?.children ?? [] where description.children.count == 2 {
                let method = ASN1.oidString(description.children[0].value)
                let location = description.children[1]
                guard location.tagClass == .contextSpecific, location.tagNumber == 6 else { continue }
                let url = String(decoding: location.value, as: UTF8.self)
                if method == "1.3.6.1.5.5.7.48.1" { ocspURLs.append(url) }
                if method == "1.3.6.1.5.5.7.48.2" { caIssuerURLs.append(url) }
            }
        case "2.5.29.31":
            crlURLs = inner.map { Self.uris(in: $0) } ?? []
        case "1.3.6.1.4.1.11129.2.4.2":
            // An OCTET STRING holding a TLS-encoded list: a 2-byte length, then
            // each timestamp behind a 2-byte length of its own.
            if let list = inner?.value, list.count >= 2 {
                var index = 2
                var count = 0
                let end = min(list.count, 2 + (Int(list[0]) << 8 | Int(list[1])))
                while index + 2 <= end {
                    let length = Int(list[index]) << 8 | Int(list[index + 1])
                    index += 2 + length
                    if index <= end { count += 1 }
                }
                embeddedSCTs = count
            }
        case "2.5.29.14":
            subjectKeyID = inner?.value.map { String(format: "%02X", $0) }.joined(separator: ":")
        case "2.5.29.35", "2.5.29.32":
            break
        default:
            understood = false
        }
        extensions.append(Extension(oid: oid, name: ASN1.oidNames[oid], critical: critical, understood: understood, value: valueNode.value))
    }

    /// Every URI (`[6]`) anywhere under `node`.
    private static func uris(in node: ASN1Node) -> [String] {
        if node.tagClass == .contextSpecific, node.tagNumber == 6, node.children.isEmpty {
            return [String(decoding: node.value, as: UTF8.self)]
        }
        return node.children.flatMap(uris(in:))
    }

    static func ipText(_ bytes: [UInt8]) -> String? {
        switch bytes.count {
        case 4: return bytes.map(String.init).joined(separator: ".")
        case 16:
            let groups = stride(from: 0, to: 16, by: 2).map { String(Int(bytes[$0]) << 8 | Int(bytes[$0 + 1]), radix: 16) }
            return groups.joined(separator: ":")
        default: return nil
        }
    }

    /// An address's bytes, for comparing two spellings of one address.
    static func ipBytes(_ text: String) -> [UInt8]? {
        if text.contains(":") {
            var address = in6_addr()
            guard inet_pton(AF_INET6, text, &address) == 1 else { return nil }
            return withUnsafeBytes(of: &address) { Array($0) }
        }
        var address = in_addr()
        guard inet_pton(AF_INET, text, &address) == 1 else { return nil }
        return withUnsafeBytes(of: &address) { Array($0) }
    }
}

extension ASN1Node {
    /// A universal element with tag number `tag`.
    func isUniversal(_ tag: Int) -> Bool {
        tagClass == .universal && tagNumber == tag
    }
}
