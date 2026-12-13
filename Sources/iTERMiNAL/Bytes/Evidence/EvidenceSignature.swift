import Foundation

struct EvidenceSignature {
    let signature: String
    let extensionFinding: String

    private static let aliases: [String: Set<String>] = [
        "png": ["png"], "jpeg": ["jpg", "jpeg", "jpe", "jfif"], "gif": ["gif"],
        "tiff": ["tif", "tiff"], "pdf": ["pdf"], "zip": ["zip", "docx", "xlsx", "pptx", "jar", "apk", "epub", "odt", "ods", "odp"],
        "gzip": ["gz", "tgz"], "bzip2": ["bz2", "tbz", "tbz2"], "xz": ["xz", "txz"],
        "zstd": ["zst"], "lz4": ["lz4"], "7z": ["7z"], "rar": ["rar"], "tar": ["tar"],
        "ar": ["a", "ar", "deb"], "elf": ["elf", "so"], "macho": ["dylib", "o", "macho"],
        "class": ["class"], "cfb": ["doc", "xls", "ppt", "msg", "msi"], "sqlite": ["sqlite", "sqlite3", "db"],
        "matroska": ["mkv", "mka", "webm"], "mp3": ["mp3"], "ogg": ["ogg", "oga", "ogv", "opus"],
        "flac": ["flac"], "midi": ["mid", "midi"], "wasm": ["wasm"], "pcap": ["pcap", "cap"],
        "pcapng": ["pcapng", "cap"], "rtf": ["rtf"], "ps": ["ps", "eps"], "woff": ["woff"],
        "woff2": ["woff2"], "otf": ["otf"], "wav": ["wav", "wave"], "avi": ["avi"], "webp": ["webp"],
        "jp2": ["jp2", "j2k"], "jxl": ["jxl"], "avif": ["avif"], "heic": ["heic", "heif"],
        "mp4": ["mp4", "m4a", "m4v", "mov", "qt", "3gp", "heic", "heif", "avif"],
        "bmp": ["bmp", "dib"], "ico": ["ico"], "pe": ["exe", "dll", "sys", "scr"],
        "dos": ["exe", "dll", "sys", "scr"], "html": ["html", "htm"],
        "text": ["txt", "csv", "tsv", "log", "json", "md"], "bplist": ["plist"],
        "xml": ["xml", "svg", "plist"], "script": ["sh", "zsh", "bash", "py", "rb"]
    ]

    private static let knownExtensions = Set(aliases.values.flatMap { $0 })
    private static let containers: Set<String> = ["zip", "cfb", "ar", "matroska", "ogg", "mp4"]
    private static let ambiguous: Set<String> = ["macho", "class", "dos", "pe", "mp3", "text", "xml", "script"]

    static func inspect(_ source: ByteSource, name: String) -> EvidenceSignature {
        let head = source.read(0..<min(source.count, 4096))
        let suffix = (name as NSString).pathExtension.lowercased()
        let identity = FormatDetector.identify(head: head, length: source.count)
        let signature = identity.map { "Looks like \($0.name). \($0.detail)." } ?? "No recognized signature."
        let finding: String
        if suffix.isEmpty {
            finding = "The source name has no extension."
        } else if let id = identity?.id, let expected = aliases[id],
                  !ambiguous.contains(id), head.count >= 16 {
            if expected.contains(suffix) {
                finding = containers.contains(id)
                    ? "The .\(suffix) extension is consistent with the container signature. The subtype is inconclusive."
                    : "The .\(suffix) extension is consistent with the signature."
            } else if knownExtensions.contains(suffix) {
                finding = "Possible mismatch. The .\(suffix) extension differs from the signature (\(expected.sorted().joined(separator: ", ")))."
            } else {
                finding = "The .\(suffix) extension has no comparison rule."
            }
        } else {
            finding = "The .\(suffix) extension is inconclusive from this signature."
        }
        return EvidenceSignature(signature: signature, extensionFinding: finding)
    }
}
