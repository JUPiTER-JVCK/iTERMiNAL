import AppKit
import SwiftUI

/// The response area's Connection tab: how the response came — each hop's
/// protocol, TLS and address, where the time went, the certificates and the
/// system's verdict on them — and notes on its security headers.
struct ConnectionTabView: View {
    let response: HTTPResponseSummary
    /// Puts a hop's address in Network → IP Calculator, when the pane offers it.
    var inspectAddress: ((String) -> Void)?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let connection = response.connection, !connection.hops.isEmpty {
                    hops(connection, theme: theme)
                    if !connection.certificates.isEmpty {
                        CertificateChainView(
                            certificates: connection.chain,
                            host: connection.host,
                            trust: connection.trust,
                            undecodable: connection.certificates.count - connection.chain.count
                        )
                    }
                } else {
                    Text("Nothing was recorded about this connection.")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                }
                headers(theme: theme)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Hops

    @ViewBuilder
    private func hops(_ connection: ConnectionDetails, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ConnectionSectionTitle(text: connection.hops.count == 1 ? "Connection" : "Connection, \(connection.hops.count) hops")
            if connection.waterfallDuration > 0 {
                HStack {
                    Text("0 ms")
                    Spacer()
                    Text("\(Int((connection.waterfallDuration * 1000).rounded())) ms")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.textSecondary)
            }
            ForEach(Array(connection.hops.enumerated()), id: \.offset) { index, hop in
                VStack(alignment: .leading, spacing: 4) {
                    if connection.hops.count > 1 {
                        Text("\(index + 1). \(hop.status.map { "\($0) " } ?? "")\(hop.url)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    ConnectionFactRow(label: "Protocol", value: [hop.protocolName, hop.reusedConnection ? "reused connection" : nil, hop.proxy ? "through a proxy" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                    if let version = hop.tlsVersion {
                        ConnectionFactRow(label: "TLS", value: [version, hop.cipherSuite].compactMap { $0 }.joined(separator: " · "))
                    }
                    if let address = hop.remoteAddress {
                        let kind = HostLookup.classify(address).map { " · \($0.kind.label)" } ?? ""
                        ConnectionFactRow(label: "Address", value: "\(address)\(hop.remotePort.map { " port \($0)" } ?? "")\(kind)")
                        if let inspectAddress {
                            Button("Open in IP Calculator") { inspectAddress(address) }
                                .controlSize(.small)
                                .help("Puts \(address) in Network › IP Calculator. Nothing is looked up.")
                        }
                    }
                    TimingBar(timing: hop.timing, axis: connection.waterfallDuration, theme: theme)
                }
            }
        }
    }

    // MARK: Headers

    @ViewBuilder
    private func headers(theme: Theme) -> some View {
        let isHTTPS = response.finalURL.lowercased().hasPrefix("https:")
        let notes = SecurityHeaders.notes(for: response.headers, isHTTPS: isHTTPS)
        VStack(alignment: .leading, spacing: 6) {
            ConnectionSectionTitle(text: "Security headers")
            ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: note.level == .warning ? "exclamationmark.triangle" : "info.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(note.level == .warning ? Color.ink(.caution) : theme.textSecondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(note.header)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                        Text(note.text)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text("Notes on what the headers say, not a grade: no note does not mean safe. In these notes cookies are named, never shown.")
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
        }
    }
}

/// A connection's time, as one bar: DNS, connect, TLS, request, waiting,
/// download. A part that did not happen is left out, and named as skipped.
private struct TimingBar: View {
    let timing: ConnectionDetails.Timing
    let axis: TimeInterval
    let theme: Theme

    private static let colors: [Color] = [.teal, .blue, .purple, .gray, .orange, .green]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if timing.intervals.isEmpty {
                Text("No phase times measured").font(.caption).foregroundStyle(theme.textSecondary)
            } else if axis > 0 {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2).fill(theme.surface)
                        ForEach(Array(ConnectionDetails.Phase.allCases.enumerated()), id: \.offset) { index, phase in
                            if let interval = timing.intervals[phase], interval.duration > 0 {
                                Rectangle().fill(Self.colors[index])
                                    .frame(width: proxy.size.width * interval.duration / axis, height: 3)
                                    .offset(x: proxy.size.width * interval.start / axis, y: index.isMultiple(of: 2) ? -1.5 : 1.5)
                            }
                        }
                    }
                    .clipped()
                }
                .frame(height: 8)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), alignment: .leading)], alignment: .leading) {
                    ForEach(Array(ConnectionDetails.Phase.allCases.enumerated()), id: \.offset) { index, phase in
                        let duration = timing.intervals[phase]?.duration
                        Label(duration.map { "\(phase.rawValue) \(String(format: "%.0f", $0 * 1000)) ms" } ?? "\(phase.rawValue) —",
                              systemImage: "circle.fill")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(duration == nil ? .secondary : Self.colors[index])
                    }
                }
                .help("All hops use elapsed time from the start of this request. A dash marks an unavailable phase.")
            }
        }
    }
}

/// A certificate chain, the server's own first: what each is, the system's
/// verdict, whether the name asked for is covered, and fingerprints.
struct CertificateChainView: View {
    let certificates: [X509Certificate]
    let host: String?
    let trust: ConnectionDetails.Trust?
    /// Certificates that were presented but could not be read.
    var undecodable = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var expanded: Set<Int> = [0]

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(alignment: .leading, spacing: 8) {
            ConnectionSectionTitle(text: "Certificates")
            switch trust {
            case .trusted?:
                Label("This Mac trusts it", systemImage: "checkmark.seal")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.ink(.good))
            case .refused(let reason)?:
                Label(reason, systemImage: "xmark.seal")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.ink(.danger))
                    .fixedSize(horizontal: false, vertical: true)
            case nil:
                EmptyView()
            }
            if let host, let leaf = certificates.first {
                let covered = leaf.covers(host: host)
                Label(covered ? "Covers \(host)" : "Does not cover \(host)", systemImage: covered ? "checkmark" : "exclamationmark.triangle")
                    .font(.system(size: 12))
                    .foregroundStyle(covered ? theme.textSecondary : Color.ink(.caution))
            }
            ForEach(Array(certificates.enumerated()), id: \.offset) { index, certificate in
                certificateRow(certificate, index: index, theme: theme)
            }
            if let last = certificates.last, last.issuer != last.subject {
                Text("The final certificate’s issuer is outside the displayed chain.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
            if undecodable > 0 {
                Text("\(undecodable) more could not be read.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
            if !certificates.isEmpty {
                FlowLayout(spacing: PanelMetrics.compact) {
                    Button("Copy Chain PEM") { copy(CertificateExport.pemChain(certificates)) }
                        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8))
                        .help("Every certificate above as PEM, the server's own first")
                    Menu("Export Chain") {
                        Button("PEM, One File…", action: exportChainPEM)
                        Button("PKCS #12 Trust Store…", action: exportTrustStore)
                    }
                    .menuStyle(.button)
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8))
                    .fixedSize()
                    .help("The chain exactly as the server presented it. Nothing is fetched to complete it.")
                }
                .controlSize(.small)
            }
        }
    }

    static func validityLabel(days: Int) -> String {
        let unit = days.magnitude == 1 ? "day" : "days"
        return days < 0 ? "expired \(days.magnitude) \(unit) ago" : "\(days) \(unit) left"
    }

    private func certificateRow(_ certificate: X509Certificate, index: Int, theme: Theme) -> some View {
        let days = certificate.daysRemaining()
        let dayColor: Color = days < 0 ? .ink(.danger) : (days < 30 ? .ink(.caution) : theme.textSecondary)
        let isOpen = expanded.contains(index)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                if isOpen { expanded.remove(index) } else { expanded.insert(index) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                    Text(certificate.commonName ?? X509Certificate.text(of: certificate.subject))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(Self.validityLabel(days: days))
                        .font(.system(size: 11))
                        .foregroundStyle(dayColor)
                }
                .frame(minHeight: PanelMetrics.iconTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(PanelPressStyle())
            if isOpen {
                VStack(alignment: .leading, spacing: 3) {
                    ConnectionFactRow(label: "Subject", value: X509Certificate.text(of: certificate.subject))
                    ConnectionFactRow(label: "Issuer", value: X509Certificate.text(of: certificate.issuer))
                    ConnectionFactRow(label: "Valid", value: "\(certificate.notBefore.formatted(date: .abbreviated, time: .shortened)) – \(certificate.notAfter.formatted(date: .abbreviated, time: .shortened))")
                    if !certificate.altNames.isEmpty {
                        ConnectionFactRow(label: "Names", value: certificate.altNames.map(\.text).joined(separator: ", "))
                    }
                    ConnectionFactRow(label: "Key", value: certificate.publicKey.text)
                    ConnectionFactRow(label: "Signature", value: certificate.signatureAlgorithm)
                    if let isCA = certificate.isCA {
                        ConnectionFactRow(label: "CA", value: isCA ? "Yes" + (certificate.pathLength.map { ", path length \($0)" } ?? "") : "No")
                    }
                    if !certificate.keyUsage.isEmpty {
                        ConnectionFactRow(label: "Key usage", value: certificate.keyUsage.joined(separator: ", "))
                    }
                    if !certificate.extendedKeyUsage.isEmpty {
                        ConnectionFactRow(label: "For", value: certificate.extendedKeyUsage.joined(separator: ", "))
                    }
                    if let scts = certificate.embeddedSCTs {
                        ConnectionFactRow(label: "CT", value: "\(scts) timestamp\(scts == 1 ? "" : "s") embedded (counted, not verified)")
                    }
                    if !certificate.ocspURLs.isEmpty {
                        ConnectionFactRow(label: "OCSP", value: certificate.ocspURLs.joined(separator: ", "))
                    }
                    if !certificate.crlURLs.isEmpty {
                        ConnectionFactRow(label: "CRL", value: certificate.crlURLs.joined(separator: ", "))
                    }
                    ConnectionFactRow(label: "Serial", value: certificate.serialHex)
                    ConnectionFactRow(label: "SHA-256", value: certificate.fingerprint(.sha256))
                    ConnectionFactRow(label: "SHA-1", value: certificate.fingerprint(.sha1))
                    let unread = certificate.extensions.filter { !$0.understood }
                    if !unread.isEmpty {
                        ConnectionFactRow(label: "Also", value: unread.map { "\($0.name ?? $0.oid)\($0.critical ? " (critical)" : "") \($0.value.count) bytes" }.joined(separator: "; "))
                    }
                    FlowLayout(spacing: PanelMetrics.compact) {
                        Button("Copy SHA-256") { copy(certificate.fingerprint(.sha256)) }
                        Button("Copy PEM") { copy(certificate.pem) }
                        Button("Export PEM…") { export(certificate) }
                        Button("Export DER…") { exportDER(certificate) }
                        Button("Open in #HEX") { openInBytes(certificate) }
                    }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8))
                    .padding(.top, 2)
                }
                .padding(.leading, 16)
            }
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func export(_ certificate: X509Certificate) {
        save(Data(certificate.pem.utf8), suggesting: CertificateExport.fileStem(certificate, individual: true) + ".pem")
    }

    private func exportDER(_ certificate: X509Certificate) {
        save(Data(certificate.der), suggesting: CertificateExport.fileStem(certificate, individual: true) + ".der")
    }

    private func exportChainPEM() {
        guard let leaf = certificates.first else { return }
        save(Data(CertificateExport.pemChain(certificates).utf8), suggesting: CertificateExport.fileStem(leaf) + "-chain.pem")
    }

    /// The chain as a PKCS #12 trust store, after asking for its password.
    private func exportTrustStore() {
        guard let leaf = certificates.first else { return }
        let alert = NSAlert()
        alert.messageText = "Export a PKCS #12 Trust Store"
        alert.informativeText = "The \(certificates.count == 1 ? "certificate" : "\(certificates.count) certificates"), marked as trusted, the way Java's keytool marks them. The file holds no private key: its password guards against changes, not against reading. \(CertificateExport.defaultPassword) is the password Java's own trust store uses. Letters, digits and ASCII symbols only: Java refuses any other character."
        let field = NSTextField(string: CertificateExport.defaultPassword)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let password = field.stringValue
        var salt = [UInt8](repeating: 0, count: 16)
        var generator = SystemRandomNumberGenerator()
        for index in salt.indices { salt[index] = generator.next() }
        guard let store = CertificateExport.pkcs12TrustStore(certificates, password: password, salt: salt) else {
            let refusal = NSAlert()
            refusal.messageText = "That password can't be used"
            refusal.informativeText = "Use at least one character, and only letters, digits, spaces and ASCII symbols, so every tool can open the file."
            refusal.runModal()
            return
        }
        save(Data(store), suggesting: CertificateExport.fileStem(leaf) + "-truststore.p12")
    }

    private func save(_ data: Data, suggesting name: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let problem = CertificateFiles.write(data, to: url) {
            CertificateFiles.tell("The certificate wasn't saved", problem)
        }
    }

    /// The certificate's DER in the #HEX panel, whose structure view reads ASN.1.
    private func openInBytes(_ certificate: X509Certificate) {
        do {
            let file = try CertificateFiles.bytesFile(for: Data(certificate.der))
            WorkspaceStore.shared.openInBytes(path: file.path)
        } catch {
            CertificateFiles.tell("The certificate couldn't be opened in #HEX", error.localizedDescription)
        }
    }
}

/// Writing certificates out (A56, D59): a failed export says so instead of
/// failing silently, and the #HEX panel's copy is one private temporary file
/// at a time — the previous one is removed when the next is written, as the
/// response's own copy is.
enum CertificateFiles {
    /// The one certificate file written for #HEX, if any.
    private(set) static var lastBytesFile: URL?

    /// Writes `data` to `url`; nil when it worked, else what went wrong.
    static func write(_ data: Data, to url: URL) -> String? {
        do {
            try data.write(to: url, options: .atomic)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// A private (0600) temporary copy of `der`, replacing the previous one.
    static func bytesFile(for der: Data, in folder: URL = FileManager.default.temporaryDirectory) throws -> URL {
        if let old = lastBytesFile {
            try? FileManager.default.removeItem(at: old)
            lastBytesFile = nil
        }
        let file = folder.appendingPathComponent("iTERMiNAL-certificate-\(UUID().uuidString).der")
        try der.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        lastBytesFile = file
        return file
    }

    static func tell(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
}

struct ConnectionSectionTitle: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.current(for: colorScheme, themeID: appThemeID).textPrimary)
    }
}

struct ConnectionFactRow: View {
    let label: String
    let value: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 70, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
