import Foundation
import Network
import Security

/// Lookup's "Check certificate": a TLS handshake with a host, to see the chain
/// it presents and what this Mac makes of it — with no HTTP request sent at all.
///
/// The verify block records the chain and the system's verdict. It then answers
/// with that verdict and nothing else: a certificate the system refuses ends the
/// handshake there, so an expired or self-signed one can be looked at without
/// ever being accepted; one it trusts lets the handshake finish, so the TLS
/// version and protocol chosen can be read, and the connection is closed before
/// a byte of application data goes either way.
final class CertificateProbe {
    struct Result {
        var host: String
        var port: Int
        var certificates: [[UInt8]] = []
        var trust: ConnectionDetails.Trust?
        var tlsVersion: String?
        /// The protocol chosen by ALPN: `h2`, `http/1.1`.
        var applicationProtocol: String?
        /// Why it could not connect at all, when it could not.
        var problem: String?
    }

    private let queue = DispatchQueue(label: "iTERMiNAL.CertificateProbe")
    private var connection: NWConnection?
    private var result: Result
    private var completion: ((Result) -> Void)?

    private init(host: String, port: Int) {
        result = Result(host: host, port: port)
    }

    /// `completion` arrives on the main queue, once.
    static func probe(host: String, port: Int = 443, timeout: TimeInterval = 10, completion: @escaping (Result) -> Void) {
        let probe = CertificateProbe(host: host, port: port)
        probe.start(timeout: timeout, completion: completion)
    }

    private func start(timeout: TimeInterval, completion: @escaping (Result) -> Void) {
        guard let port = NWEndpoint.Port(rawValue: UInt16(clamping: result.port)), result.port > 0, result.port < 65536 else {
            result.problem = "That is not a port."
            DispatchQueue.main.async { completion(self.result) }
            return
        }
        self.completion = completion
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        sec_protocol_options_set_tls_server_name(options, result.host)
        sec_protocol_options_add_tls_application_protocol(options, "h2")
        sec_protocol_options_add_tls_application_protocol(options, "http/1.1")
        sec_protocol_options_set_verify_block(options, { [weak self] _, trustRef, complete in
            let trust = sec_trust_copy_ref(trustRef).takeRetainedValue()
            let chain = (SecTrustCopyCertificateChain(trust) as? [SecCertificate]) ?? []
            var error: CFError?
            let trusted = SecTrustEvaluateWithError(trust, &error)
            self?.result.certificates = chain.map { Array(SecCertificateCopyData($0) as Data) }
            self?.result.trust = trusted
                ? .trusted
                : .refused(error.map { CFErrorCopyDescription($0) as String } ?? "The system did not trust this certificate.")
            // The system's own answer, and no other.
            complete(trusted)
        }, queue)

        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        let connection = NWConnection(host: NWEndpoint.Host(result.host), port: port, using: parameters)
        self.connection = connection
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                if let metadata = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata {
                    let security = metadata.securityProtocolMetadata
                    self.result.tlsVersion = ConnectionDetails.tlsVersionName(
                        sec_protocol_metadata_get_negotiated_tls_protocol_version(security).rawValue
                    )
                    if let chosen = sec_protocol_metadata_get_negotiated_protocol(security) {
                        self.result.applicationProtocol = String(cString: chosen)
                    }
                }
                self.finish()
            case .failed(let error):
                // A refused certificate ends here too; what was recorded stands.
                if self.result.certificates.isEmpty { self.result.problem = error.localizedDescription }
                self.finish()
            case .waiting(let error):
                self.result.problem = error.localizedDescription
                self.finish()
            default:
                break
            }
        }
        connection.start(queue: queue)
        // Holds the probe until the time is up: nothing else does, and a probe
        // let go of mid-handshake would never answer.
        queue.asyncAfter(deadline: .now() + timeout) { [self] in
            guard self.completion != nil else { return }
            if self.result.certificates.isEmpty { self.result.problem = "No answer in \(Int(timeout)) seconds." }
            self.finish()
        }
    }

    /// On the probe's queue: close the connection and report, once.
    private func finish() {
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        guard let completion else { return }
        self.completion = nil
        let result = self.result
        DispatchQueue.main.async { completion(result) }
    }
}
