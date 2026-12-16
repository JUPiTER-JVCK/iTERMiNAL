# Design: TLS and DNS in Web Studio

Status: **implemented**. Kept as the design record; see *What shipped
differently* at the end.

## Goal

Answer the questions that come up when a request behaves oddly, without leaving
Web Studio:

- **Connection:** for a request just sent — which protocol (HTTP/1.1, h2, h3),
  which TLS version and cipher, which address was reached, and where the time
  went (DNS, connect, TLS, waiting, download).
- **Certificate:** the chain the server presented — subject, issuer, names it
  covers, days until expiry, key, fingerprints — and the system's verdict on
  it, in its own words. This includes a certificate the system rejects, which
  is when the question matters most.
- **Security headers:** what the response says about HSTS, CSP, cookies and the
  rest, read as notes, not graded.
- **DNS:** for a name — A, AAAA, CNAME, MX, NS, TXT, CAA, SOA and HTTPS/SVCB
  records, from this Mac's resolver.

## What exists today

- **The pane has three modes** (`HTTPPaneMode`: `request`, `explore`,
  `lookup`), and the response area has two tabs (`HTTPResponseTab`: `body`,
  `extract`).
- **`HTTPRequestExecutor`** sends through `URLSession`. It collects neither
  `URLSessionTaskMetrics` nor the server's certificate chain.
- **Lookup** (`IPLookupModel`, `HostLookup`) shows a name's addresses and an
  address's names through the system resolver, and what kind each address is.
  Geolocation is a separate, opt-in step (`GeoLookup`, `IPIntel`) that sends
  only a public address, and only after you press a button that names the
  service. "Nothing leaves the Mac except the ordinary DNS queries" is
  `HostLookup`'s stated rule.
- **`DNSTextQuery`** already calls `DNSServiceQueryRecord` (mDNSResponder) with
  a time limit, but only for TXT. It follows the system's DNS settings, VPNs
  and caches.
- **`DER.swift`** decodes any ASN.1 into `ASN1Node`s and names common OIDs
  (`sha256WithRSAEncryption`, `emailAddress`, …). The ASN.1 / DER Byte Tool
  uses it. Nothing reads X.509 fields yet.
- **`Digests`** computes SHA-1 and SHA-256, among others, without CryptoKit.
- **Trust evaluation** exists in two places for Proxmox's pinned self-signed
  certificates: `ProxmoxClient` (a `URLSession` delegate) and `BrowserPane`
  (WKWebView's own challenge). Both try the system's verdict first. Those pins
  are the one way a certificate the system rejects is ever accepted, for that
  host and port alone.

## Approach

### 1. Observe, never decide

The inspector **never changes whether a connection is trusted.** It records
what was presented and what the system concluded, and then the request
continues or fails exactly as it does today. In particular:

- The executor's new challenge handler reads `serverTrust`, copies the chain,
  evaluates it with `SecTrustEvaluateWithError` to capture the verdict and
  reason, and then answers `.performDefaultHandling`. That is the answer
  `URLSession` gives when there is no delegate, so behaviour doesn't change.
  This is tested by sending to a host with a bad certificate before and after
  the change.
- Proxmox pins are not involved: Web Studio never consults them.

### 2. Connection tab

`HTTPResponseTab` gains **`.connection`**, beside Body and Extract.

From `urlSession(_:task:didFinishCollecting:)`, for the **last** transaction
(redirects are listed above it as one-line hops):

- **Protocol:** `networkProtocolName` (`http/1.1`, `h2`, `h3`); whether the
  connection was reused; proxy or not.
- **TLS:** `negotiatedTLSProtocolVersion` and `negotiatedTLSCipherSuite`, by
  name.
- **Remote address and port,** each with `HostLookup`'s kind (public, private,
  loopback…). Never geolocated from here: that stays a deliberate step in
  Lookup.
- **Timing:** a horizontal bar of DNS → connect → TLS → request → waiting
  (time to first byte) → download, with milliseconds per segment. A segment
  that didn't happen (reused connection, cached DNS) is shown as "reused", not
  as zero.

These metrics are held with the response, in memory. They are never written to
history: they say nothing a person needs back after relaunch.

### 3. Certificate

Shown in the Connection tab for HTTPS responses, and in Lookup for a probe
(§5).

- **`X509Certificate.swift`** (Foundation only, built on `ASN1Node`) reads:
  version, serial, signature algorithm, issuer and subject (as RDN lists),
  validity, subject public key (algorithm, size, curve), and the extensions
  people look for — subjectAltName (DNS names, IPs), basicConstraints,
  keyUsage, extendedKeyUsage, authorityInfoAccess (OCSP, CA issuers),
  CRL distribution points, and the count of embedded SCTs. An extension it
  doesn't read is listed by OID name with its bytes, so nothing is hidden.
- **The chain** as a vertical list, leaf first. Each certificate shows its
  common name, issuer and expiry, with days remaining. Under 30 days it is
  shown in the warning colour, and once expired in the error colour.
- **Name match:** whether the host requested is covered by the leaf's SANs,
  with wildcards following RFC 6125 (one label only). Computed here and shown
  alongside the system's verdict, never instead of it.
- **System verdict:** "Trusted" or the reason `SecTrustEvaluateWithError`
  gave, word for word.
- **Fingerprints:** SHA-256 and SHA-1 of each certificate, via `Digests`,
  with copy buttons. Also **Export PEM**, and **Open in #HEX** to see the raw
  DER in the #HEX panel's structure view.
- Checked off a Mac with fixtures: a Let's Encrypt leaf, an EC P-256 and an
  RSA-4096 certificate, an IP SAN, a wildcard, a cert with an unknown critical
  extension, and a truncated file (which must be reported, not crash).

### 4. Security headers (in the Connection tab)

A Foundation-only `SecurityHeaders` reads the response headers and writes notes
in the style of `CommandRisk`: advice that names what it saw, never a score or
grade, with a footnote that saying nothing does not mean safe.

- `Strict-Transport-Security`: max-age in days; includeSubDomains; preload.
- `Content-Security-Policy`: present, and whether it includes `'unsafe-inline'`
  or `'unsafe-eval'` in `script-src`. Not a full CSP evaluator.
- `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy`,
  `Cross-Origin-Opener/Embedder/Resource-Policy`, `X-Frame-Options` vs CSP
  `frame-ancestors`.
- **`Set-Cookie`:** per cookie, its **name** and flags (Secure, HttpOnly,
  SameSite, Domain, Path, expiry). **Never its value.** Cookies are already
  masked whole by `HTTPRedaction`, and these notes follow the same rule.

### 5. Lookup: DNS records, and a certificate probe

The Lookup mode keeps what it does and adds two sections under the addresses.

**DNS records.** Generalise `DNSTextQuery` into `DNSRecordQuery`, the same
`DNSServiceQueryRecord` call with a type parameter, and add a Foundation-only
`DNSRecordParser` for the RDATA of A, AAAA, CNAME, MX, NS, TXT, CAA, SOA, SRV
and HTTPS/SVCB (type 65/64: ALPN, port, ipv4hint/ipv6hint, ECH present).
Names inside RDATA are decompressed. Each type is queried in parallel, with
the existing 5 s limit; a type with no answer is simply absent. This keeps
`HostLookup`'s promise: these are ordinary queries to the system resolver, the
same as the address lookup Lookup already makes.

**Certificate probe.** A **Check certificate** button for a name (and port,
default 443) opens a TLS connection with `NWConnection`, using a
`sec_protocol_options_set_verify_block` that **records** the chain and the
system's verdict, then **ends the connection** before any application data is
sent. No HTTP request goes out. This is how an expired or self-signed
certificate can be looked at even though `URLSession` would refuse to send a
request to it. The SNI is the name typed; ALPN offers `h2` and `http/1.1`, and
the one chosen is shown.

### 6. Where it reads

- **Request mode:** after a response, the Connection tab. A small padlock in the
  status line shows the TLS version and days until expiry ("TLS 1.3 · 61 days").
  Clicking it opens the tab.
- **Lookup mode:** addresses (as today), then DNS records, then Check
  certificate.
- The scripting API's `http.sent` event gains `protocol`, `tlsVersion` and
  `certificateExpires` (non-secret, and useful to a script watching expiries).
  The README's event table is updated, as `api-lists-check.py` requires for
  names; these are fields, not new event names.

## Implementation order

1. `X509Certificate` over `ASN1Node`, with fixtures in the logic check; SAN
   name matching.
2. Executor: metrics and the observing challenge handler, with no change in
   trust behaviour (checked against good, expired, self-signed and
   wrong-host test hosts).
3. Connection tab: protocol, TLS, address, timing bar, certificate chain.
4. `SecurityHeaders` notes.
5. `DNSRecordQuery` + `DNSRecordParser` (RDATA fixtures from real responses,
   including compression pointers and a malformed pointer loop), shown in
   Lookup.
6. Certificate probe with `NWConnection`.
7. README: Connection tab, Lookup additions, the `http.sent` fields.

## Out of scope for v1

- Choosing a resolver (`@1.1.1.1`) or DNS over HTTPS. Either sends the name
  somewhere other than where this Mac's settings send it, so it would need its
  own consent step, as geolocation has.
- DNSSEC validation, and checking propagation across resolvers.
- OCSP or CRL fetching (revocation). Those go to the CA's servers, so they
  would need consent too. The URLs are shown; nothing is fetched.
- Certificate Transparency log lookups (crt.sh). SCTs are counted, not
  verified.
- Pinning or trusting a certificate from here. Pinning stays where it is: per
  Proxmox host, with fingerprint confirmation.
- TLS for things other than HTTPS (SMTP STARTTLS, IMAPS) — a natural follow-up
  for the probe.

## What shipped differently

- **No compression pointers in DNS data.** A record's data as mDNSResponder
  hands it over is one record, with no message around it for a pointer to point
  into, so `DNSRecord.Reader.name()` refuses one rather than guessing; names
  inside RDATA arrive uncompressed in practice. The checks cover a pointer, a
  label over 63 bytes and a name over 255.
- **Negative answers come back at once.** `DNSRecordQuery` asks with
  `kDNSServiceFlagsReturnIntermediates`, so a type a name has no records of
  answers "none" straight away instead of waiting out the time limit; a CNAME
  met on the way to another type is dropped.
- **The certificate probe lets a trusted handshake finish** — to read the TLS
  version and the protocol ALPN chose — and closes the connection before any
  data. A refused one ends in the verify block, as designed.
- **Fixtures are made with openssl**, not taken from public sites: an RSA-4096
  and an EC P-256 wildcard certificate, an EC P-384 one with IP addresses and an
  unknown critical extension, and a two-certificate chain. Their fingerprints
  and dates are checked against openssl's own output.
- **`http.sent` does not carry the new fields yet** (§6).
- The connection details live on `HTTPResponseSummary.connection`, an optional
  plain-Foundation value, so the summary stays in the logic check.

## Web Studio naming (Phase 11)

The workspace this document calls "the HTTP client" is now **Web Studio**. What
this record describes lives in two places: a sent request's **Connection** and
**Certificate** details are Requests › Response › **Connection**; a name or
address lookup, DNS records, certificate check and DNS baseline are Network ›
Diagnostics › **Host Lookup**. The "Endpoint" toggle is gone; **View Last HTTP
Connection** goes to Response › Connection. Nothing about what is sent or kept
changed.
