import AppKit
import SwiftUI

/// The response area's Connection tab: how the response came — each hop's
/// protocol, TLS and address, where the time went, the certificates and the
/// system's verdict on them — and notes on its security headers.
struct ConnectionTabView: View {
    let response: HTTPResponseSummary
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
                    }
                    TimingBar(timing: hop.timing, theme: theme)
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
                        .foregroundStyle(note.level == .warning ? Color.orange : theme.textSecondary)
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
            Text("Notes on what the headers say, not a grade: no note does not mean safe. Cookies are named, never shown.")
                .font(.system(size: 10))
                .foregroundStyle(theme.textSecondary)
        }
    }
}

/// A connection's time, as one bar: DNS, connect, TLS, request, waiting,
/// download. A part that did not happen is left out, and named as skipped.
private struct TimingBar: View {
    let timing: ConnectionDetails.Timing
    let theme: Theme

    private var parts: [(String, TimeInterval?, Color)] {
        [("DNS", timing.dns, .teal), ("Connect", timing.connect, .blue), ("TLS", timing.tls, .purple),
         ("Request", timing.request, .gray), ("Waiting", timing.waiting, .orange), ("Download", timing.download, .green)]
    }

    var body: some View {
        let total = max(timing.total, 0.001)
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                HStack(spacing: 1) {
                    ForEach(parts.filter { ($0.1 ?? 0) > 0 }, id: \.0) { part in
                        Rectangle()
                            .fill(part.2.opacity(0.75))
                            .frame(width: max(2, proxy.size.width * CGFloat((part.1 ?? 0) / total)))
                    }
                }
            }
            .frame(height: 8)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            HStack(spacing: 10) {
                ForEach(parts, id: \.0) { part in
                    HStack(spacing: 3) {
                        Circle().fill(part.2.opacity(0.75)).frame(width: 6, height: 6)
                        Text(part.1.map { "\(part.0) \(String(format: "%.0f", $0 * 1000)) ms" } ?? "\(part.0) —")
                    }
                }
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(theme.textSecondary)
            .help("A part shown as — did not happen: a reused connection, or a name already known")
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
                    .foregroundStyle(.green)
            case .refused(let reason)?:
                Label(reason, systemImage: "xmark.seal")
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            case nil:
                EmptyView()
            }
            if let host, let leaf = certificates.first {
                let covered = leaf.covers(host: host)
                Label(covered ? "Covers \(host)" : "Does not cover \(host)", systemImage: covered ? "checkmark" : "exclamationmark.triangle")
                    .font(.system(size: 12))
                    .foregroundStyle(covered ? theme.textSecondary : Color.orange)
            }
            ForEach(Array(certificates.enumerated()), id: \.offset) { index, certificate in
                certificateRow(certificate, index: index, theme: theme)
            }
            if undecodable > 0 {
                Text("\(undecodable) more could not be read.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
        }
    }

    private func certificateRow(_ certificate: X509Certificate, index: Int, theme: Theme) -> some View {
        let days = certificate.daysRemaining()
        let dayColor: Color = days < 0 ? .red : (days < 30 ? .orange : theme.textSecondary)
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
                    Text(days < 0 ? "expired \(-days) days ago" : "\(days) days left")
                        .font(.system(size: 11))
                        .foregroundStyle(dayColor)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
                    HStack(spacing: 12) {
                        Button("Copy SHA-256") { copy(certificate.fingerprint(.sha256)) }
                        Button("Copy PEM") { copy(certificate.pem) }
                        Button("Export PEM…") { export(certificate) }
                        Button("Open in Bytes") { openInBytes(certificate) }
                    }
                    .controlSize(.small)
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
        let panel = NSSavePanel()
        panel.nameFieldStringValue = (certificate.commonName ?? "certificate").replacingOccurrences(of: "*", with: "wildcard") + ".pem"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? Data(certificate.pem.utf8).write(to: url, options: .atomic)
    }

    /// The certificate's DER in the Bytes panel, whose structure view reads ASN.1.
    private func openInBytes(_ certificate: X509Certificate) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("iTERMiNAL-certificate-\(UUID().uuidString).der")
        do {
            try Data(certificate.der).write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            WorkspaceStore.shared.openInBytes(path: file.path)
        } catch {}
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
