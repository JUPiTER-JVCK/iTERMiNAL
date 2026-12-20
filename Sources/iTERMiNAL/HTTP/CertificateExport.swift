import Foundation

/// A certificate chain written out in the forms other tools take: one PEM file
/// holding the whole chain, one certificate as DER, or a PKCS #12 trust store.
///
/// What is written is exactly the chain the server presented, in its order, the
/// server's own certificate first. Nothing is fetched to complete it: a server
/// that leaves out an intermediate gives a chain without it.
///
/// The trust store holds certificates only, never a private key (there is
/// none to hold). Its password protects it against changes, not against
/// reading: everything in it is public. Each certificate is marked as trusted
/// for any purpose in the way Java's `keytool` marks one it imports, so a JVM
/// reads the file as a trust store, and `openssl pkcs12` reads it as well. The
/// integrity check is HMAC-SHA1, as RFC 7292 defines it and as every tool that
/// reads PKCS #12 accepts; the certificates themselves are not encrypted.
///
/// Foundation only, so it is checked off a Mac — against openssl and keytool.
enum CertificateExport {
    /// Every certificate's PEM, one after another, the server's own first.
    static func pemChain(_ certificates: [X509Certificate]) -> String {
        certificates.map(\.pem).joined()
    }

    /// Keep the existing chain and trust store names. A single wildcard
    /// certificate gets a readable domain and a suffix in the Save panel.
    static func fileStem(_ certificate: X509Certificate, individual: Bool = false) -> String {
        fileStem(name: certificate.commonName ?? certificate.subject.last?.value, individual: individual)
    }

    static func fileStem(name: String?, individual: Bool) -> String {
        let name = name ?? ""
        let wildcard = individual && name.hasPrefix("*.")
        let base = wildcard ? String(name.dropFirst(2)) : name
        let suffix = wildcard ? "-certificate" : ""
        let cleaned = base.replacingOccurrences(of: "*", with: "wildcard")
            .map { "/:\\".contains($0) || $0.isNewline ? "-" : String($0) }.joined()
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "certificate" : String(cleaned.prefix(80 - suffix.count)) + suffix
    }

    /// The names each certificate goes by in a trust store (`keytool -list`
    /// shows them, in lower case): its common name, made unique with `(2)`.
    static func aliases(_ certificates: [X509Certificate]) -> [String] {
        var used: [String: Int] = [:]
        return certificates.map { certificate in
            let base = certificate.commonName ?? X509Certificate.text(of: certificate.subject)
            let name = base.isEmpty ? "certificate" : base
            let count = (used[name.lowercased()] ?? 0) + 1
            used[name.lowercased()] = count
            return count == 1 ? name : "\(name) (\(count))"
        }
    }

    // MARK: PKCS #12

    /// The default a JVM's own trust store uses, offered so the file works with
    /// tools that expect it.
    static let defaultPassword = "changeit"
    static let iterations = 10_000

    /// Whether a trust store can be locked with `password` and opened by every
    /// tool: printable ASCII, not empty. Java refuses any other character
    /// ("Password is not ASCII"), and an empty password is read differently by
    /// different tools, so a file made with one opens in some and not others.
    static func isUsablePassword(_ password: String) -> Bool {
        !password.isEmpty && password.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value < 0x7F }
    }

    /// A PKCS #12 trust store holding `certificates`, or nil when there are none
    /// or the password is not one `isUsablePassword` allows. `salt` is random in
    /// use and fixed in the checks.
    static func pkcs12TrustStore(_ certificates: [X509Certificate], password: String, salt: [UInt8], iterations: Int = iterations) -> [UInt8]? {
        guard !certificates.isEmpty, isUsablePassword(password), !salt.isEmpty, iterations > 0 else { return nil }
        let names = aliases(certificates)
        let bags = zip(certificates, names).map { certificateBag($0.der, friendlyName: $1) }
        let safeContents = sequence(bags.flatMap { $0 })
        let authenticatedSafe = sequence(contentInfo(safeContents))

        let key = pkcs12Key(password: password, salt: salt, iterations: iterations, id: 3, length: 20)
        guard let mac = DigestAlgorithm.sha1.hmac(key: key, message: authenticatedSafe) else { return nil }
        let macData = sequence(
            sequence(sequence(oid(sha1OID) + [0x05, 0x00]) + octets(mac))
                + octets(salt)
                + integer(iterations)
        )
        return sequence(integer(3) + contentInfo(authenticatedSafe) + macData)
    }

    /// RFC 7292 appendix B.2, over SHA-1: the key the integrity check is made
    /// with (`id` 3), from the password as a BMPString with its two zero bytes.
    static func pkcs12Key(password: String, salt: [UInt8], iterations: Int, id: UInt8, length: Int) -> [UInt8] {
        let u = 20, v = 64
        var passwordBytes: [UInt8] = []
        for unit in password.utf16 { passwordBytes += [UInt8(unit >> 8), UInt8(unit & 0xFF)] }
        passwordBytes += [0, 0]
        func stretched(_ bytes: [UInt8]) -> [UInt8] {
            guard !bytes.isEmpty else { return [] }
            let total = v * ((bytes.count + v - 1) / v)
            return (0..<total).map { bytes[$0 % bytes.count] }
        }
        let diversifier = [UInt8](repeating: id, count: v)
        var input = stretched(salt) + stretched(passwordBytes)
        var out: [UInt8] = []
        let rounds = (length + u - 1) / u
        for round in 1...rounds {
            var a = SHA1.hash(diversifier + input)
            for _ in 1..<max(iterations, 1) { a = SHA1.hash(a) }
            out += a
            guard round < rounds else { break }
            let b = (0..<v).map { a[$0 % u] }
            // Each v-byte block of the input becomes block + b + 1.
            for start in stride(from: 0, to: input.count, by: v) {
                var carry: UInt16 = 1
                for offset in (0..<v).reversed() {
                    let sum = UInt16(input[start + offset]) + UInt16(b[offset]) + carry
                    input[start + offset] = UInt8(sum & 0xFF)
                    carry = sum >> 8
                }
            }
        }
        return Array(out.prefix(length))
    }

    // MARK: DER

    private static let dataOID = "1.2.840.113549.1.7.1"
    private static let certBagOID = "1.2.840.113549.1.12.10.1.3"
    private static let x509CertificateOID = "1.2.840.113549.1.9.22.1"
    private static let friendlyNameOID = "1.2.840.113549.1.9.20"
    /// Oracle's "trusted key usage" attribute: what `keytool` writes on a
    /// certificate it imports as trusted, and what a JVM looks for.
    private static let trustedKeyUsageOID = "2.16.840.1.113894.746875.1.1"
    private static let anyExtendedKeyUsageOID = "2.5.29.37.0"
    private static let sha1OID = "1.3.14.3.2.26"

    private static func certificateBag(_ der: [UInt8], friendlyName: String) -> [UInt8] {
        let certBag = sequence(oid(x509CertificateOID) + explicit(octets(der)))
        var nameBytes: [UInt8] = []
        for unit in friendlyName.utf16 { nameBytes += [UInt8(unit >> 8), UInt8(unit & 0xFF)] }
        let attributes = [
            sequence(oid(friendlyNameOID) + set([ASN1.tlv(tag: 0x1E, nameBytes)])),
            sequence(oid(trustedKeyUsageOID) + set([oid(anyExtendedKeyUsageOID)])),
        ]
        return sequence(oid(certBagOID) + explicit(certBag) + set(attributes))
    }

    /// A ContentInfo of type data, holding `content` in an OCTET STRING.
    private static func contentInfo(_ content: [UInt8]) -> [UInt8] {
        sequence(oid(dataOID) + explicit(octets(content)))
    }

    private static func sequence(_ content: [UInt8]) -> [UInt8] { ASN1.tlv(tag: 0x30, content) }
    private static func octets(_ content: [UInt8]) -> [UInt8] { ASN1.tlv(tag: 0x04, content) }
    private static func explicit(_ content: [UInt8]) -> [UInt8] { ASN1.tlv(tag: 0xA0, content) }

    /// A SET OF, its members in DER's order: sorted by their encodings.
    private static func set(_ members: [[UInt8]]) -> [UInt8] {
        ASN1.tlv(tag: 0x31, members.sorted { $0.lexicographicallyPrecedes($1) }.flatMap { $0 })
    }

    private static func oid(_ dotted: String) -> [UInt8] {
        ASN1.objectIdentifier(dotted) ?? []
    }

    /// A non-negative INTEGER in its shortest form.
    private static func integer(_ value: Int) -> [UInt8] {
        var bytes: [UInt8] = []
        var rest = value
        repeat {
            bytes.insert(UInt8(rest & 0xFF), at: 0)
            rest >>= 8
        } while rest > 0
        if bytes[0] & 0x80 != 0 { bytes.insert(0, at: 0) }
        return ASN1.tlv(tag: 0x02, bytes)
    }
}
