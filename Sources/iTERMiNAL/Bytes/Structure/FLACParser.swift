import Foundation

/// FLAC taken apart: the "fLaC" signature, the metadata blocks (the stream's facts, Vorbis comments with the
/// title and artist, a seek table, pictures, padding), and the audio frames after them.
enum FLACParser: FormatParser {
    static let identity = FormatIdentity(id: "flac", name: "a FLAC audio file", detail: "Free Lossless Audio Codec", hasParser: true)
    static let maxBlocks = 10_000

    static func matches(head: [UInt8], length: Int64) -> Bool {
        head.count >= 8 && Array(head[0..<4]) == Array("fLaC".utf8) && head[4] & 0x7F == 0
    }

    static func blockName(_ type: UInt8) -> String {
        switch type {
        case 0: return "Stream info"
        case 1: return "Padding"
        case 2: return "Application"
        case 3: return "Seek table"
        case 4: return "Vorbis comment"
        case 5: return "Cue sheet"
        case 6: return "Picture"
        case 127: return "Invalid"
        default: return "Reserved type \(type)"
        }
    }

    static let pictureTypes = ["Other", "32×32 file icon", "Other file icon", "Front cover", "Back cover", "Leaflet page", "Media", "Lead artist",
                               "Artist", "Conductor", "Band", "Composer", "Lyricist", "Recording location", "During recording", "During performance",
                               "Screen capture", "A bright coloured fish", "Illustration", "Band logo", "Publisher logo"]

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        var roots = [FieldNode(id: "flac/magic", name: "Signature", offset: 0, length: 4, kind: .magic, value: "fLaC")]
        var at: Int64 = 4
        var index = 0
        var info: (rate: UInt64, channels: UInt64, bits: UInt64, samples: UInt64)?
        var title: String?
        var artist: String?
        var last = false
        while !last, at + 4 <= total, index < maxBlocks {
            if context.isCancelled() { break }
            let head = ByteWindow(source: source, at: at, count: 4)
            guard let flagByte = head.u8(at), let length24 = head.uint(at + 1, size: 3, .big) else { break }
            last = flagByte & 0x80 != 0
            let type = flagByte & 0x7F
            let length = Int64(length24)
            index += 1
            let id = "flac/block\(index)"
            let dataStart = at + 4
            let available = min(length, total - dataStart)
            if type == 127 || (index == 1 && type != 0) {
                outcome.problems.append(type == 127 ? "Block \(index) has the invalid type 127." : "The first metadata block is not the stream info, as it must be.")
            }
            var fields: [FieldNode] = [
                FieldNode(id: id + "/header", name: "Header", offset: at, length: 4, value: blockName(type), children: .list([
                    FieldNode(id: id + "/header/last", name: "Last block", offset: at, length: 1, kind: .flags, value: last ? "yes" : "no",
                              note: "The top bit: whether the audio follows this block."),
                    FieldNode(id: id + "/header/type", name: "Type", offset: at, length: 1, kind: .integer, value: "\(type) · \(blockName(type))"),
                    FieldNode(id: id + "/header/length", name: "Length", offset: at + 1, length: 3, kind: .integer, value: FieldText.bytes(length)),
                ])),
            ]
            var value = FieldText.bytes(length)
            // Reading at most 4 MB of a block; a picture can be bigger, and its data is not read.
            let window = ByteWindow(source: source, at: dataStart, count: Int(min(available, Int64(type == 6 ? 64 * 1024 : ByteWindow.maxBytes))))
            switch type {
            case 0 where available >= 34:
                var f = FieldList(idPrefix: id, window: window, endianness: .big)
                f.uint("Minimum block size", at: dataStart, size: 2, value: { "\($0) samples" })
                f.uint("Maximum block size", at: dataStart + 2, size: 2, value: { "\($0) samples" })
                f.uint("Minimum frame size", at: dataStart + 4, size: 3, value: { $0 == 0 ? "0 · not known" : FieldText.bytes(Int64($0)) })
                f.uint("Maximum frame size", at: dataStart + 7, size: 3, value: { $0 == 0 ? "0 · not known" : FieldText.bytes(Int64($0)) })
                let rate = f.bits("Sample rate", at: dataStart + 10, size: 8, shift: 44, width: 20, value: { "\($0) Hz" }) ?? 0
                let channels = (f.bits("Channels", at: dataStart + 10, size: 8, shift: 41, width: 3, value: { "\($0 + 1)" }, note: "Stored as one less.") ?? 0) + 1
                let bits = (f.bits("Bits per sample", at: dataStart + 10, size: 8, shift: 36, width: 5, value: { "\($0 + 1)" }, note: "Stored as one less.") ?? 0) + 1
                let samples = f.bits("Total samples", at: dataStart + 10, size: 8, shift: 0, width: 36, value: { $0 == 0 ? "0 · not known" : "\($0)" },
                                     note: "Per channel. The four fields share these eight bytes.") ?? 0
                f.bytes("MD5 of the audio", at: dataStart + 18, length: 16, kind: .checksum, note: "Of the decoded samples. All zeros when the encoder did not work it out.")
                fields += f.nodes
                info = (rate, channels, bits, samples)
                value = "\(rate) Hz, \(channels) ch, \(bits)-bit"
            case 1:
                value = FieldText.bytes(length) + " of padding"
                if available > 0 {
                    fields.append(FieldNode(id: id + "/data", name: "Padding", offset: dataStart, length: available, kind: .padding, value: FieldText.bytes(available),
                                            note: "Room for the tags to grow without the audio being moved."))
                }
            case 2 where available >= 4:
                var f = FieldList(idPrefix: id, window: window, endianness: .big)
                let app = f.text("Application ID", at: dataStart, length: 4)
                if available > 4 { f.bytes("Data", at: dataStart + 4, length: available - 4) }
                fields += f.nodes
                value = app.map { FieldText.ascii($0) } ?? value
            case 3:
                let points = available / 18
                value = "\(points) seek points"
                fields.append(FieldNode(id: id + "/points", name: "Seek points", offset: dataStart, length: points * 18, value: "\(points)",
                                        note: "Each 18 bytes: a sample number, the offset of its frame from the first frame, and the samples in that frame.",
                                        children: .deferred(DeferredChildren { seekPoints(source, at: dataStart, count: points, id: id + "/points") })))
            case 4:
                var f = FieldList(idPrefix: id, window: window, endianness: .little)
                var p = dataStart
                if let vendorLength = f.uint("Vendor length", at: p, size: 4) {
                    p += 4
                    f.text("Vendor", at: p, length: Int64(vendorLength), note: "The encoder that wrote the file.")
                    p += Int64(vendorLength)
                    if let count = f.uint("Comment count", at: p, size: 4) {
                        p += 4
                        var shown = 0
                        while shown < Int(min(count, UInt64(context.maxRecords))), !f.truncated {
                            guard let length = window.u32(p, .little), let text = window.slice(p + 4, Int(length)) else {
                                f.problem("The comments end before the count says.", at: p, length: dataStart + available - p)
                                break
                            }
                            let comment = String(decoding: text, as: UTF8.self)
                            let parts = comment.split(separator: "=", maxSplits: 1).map(String.init)
                            let key = parts.first?.uppercased() ?? ""
                            if key == "TITLE", title == nil { title = parts.count > 1 ? parts[1] : nil }
                            if key == "ARTIST", artist == nil { artist = parts.count > 1 ? parts[1] : nil }
                            f.add(FieldNode(id: f.claimID(key.isEmpty ? "Comment" : key), name: parts.first ?? "Comment", offset: p, length: 4 + Int64(length), kind: .text,
                                            value: parts.count > 1 ? String(parts[1].prefix(200)) : "", note: "A little-endian length, then NAME=value in UTF-8."))
                            p += 4 + Int64(length)
                            shown += 1
                        }
                        value = "\(count) comments"
                    }
                }
                fields += f.nodes
            case 6 where available >= 32:
                var f = FieldList(idPrefix: id, window: window, endianness: .big)
                var p = dataStart
                let kind = f.uint("Picture type", at: p, size: 4, value: { $0 < UInt64(pictureTypes.count) ? "\($0) · \(pictureTypes[Int($0)])" : "\($0)" }) ?? 0
                p += 4
                var mime = ""
                if let mimeLength = f.uint("MIME type length", at: p, size: 4) {
                    p += 4
                    mime = f.text("MIME type", at: p, length: Int64(mimeLength)).map { String(decoding: $0, as: UTF8.self) } ?? ""
                    p += Int64(mimeLength)
                }
                if let descriptionLength = f.uint("Description length", at: p, size: 4) {
                    p += 4
                    if descriptionLength > 0 { f.text("Description", at: p, length: Int64(descriptionLength)) }
                    p += Int64(descriptionLength)
                }
                let width = f.uint("Width", at: p, size: 4, value: { "\($0) px" }) ?? 0
                let height = f.uint("Height", at: p + 4, size: 4, value: { "\($0) px" }) ?? 0
                f.uint("Colour depth", at: p + 8, size: 4, value: { "\($0) bits per pixel" })
                f.uint("Colours", at: p + 12, size: 4, value: { $0 == 0 ? "0 · not indexed" : "\($0)" })
                p += 16
                if let dataLength = f.uint("Data length", at: p, size: 4) {
                    p += 4
                    let held = max(0, min(Int64(dataLength), dataStart + available - p))
                    let lower = mime.lowercased()
                    let ext = lower.contains("png") ? "png" : lower.contains("gif") ? "gif" : "jpg"
                    f.add(FieldNode(id: f.claimID("Picture"), name: "Picture", offset: p, length: held, kind: held < Int64(dataLength) ? .problem : .bytes,
                                    value: FieldText.bytes(held), note: held < Int64(dataLength) ? "Cut off: the length says \(FieldText.bytes(Int64(dataLength)))." : nil,
                                    export: FieldExport(suggestedName: "picture-\(index).\(ext)", what: "Picture", content: .range(p..<(p + held)))))
                }
                fields += f.nodes
                value = "\(kind < UInt64(pictureTypes.count) ? pictureTypes[Int(kind)] : "picture"), \(mime), \(width) × \(height)"
            default:
                if available > 0 {
                    fields.append(FieldNode(id: id + "/data", name: "Data", offset: dataStart, length: available, kind: .bytes, value: FieldText.bytes(available)))
                }
            }
            if dataStart + length > total {
                outcome.problems.append("The \(blockName(type).lowercased()) block says it is \(FieldText.bytes(length)) and the file ends first.")
            }
            roots.append(FieldNode(id: id, name: blockName(type), offset: at, length: 4 + available, value: value, children: .list(fields.filter { $0.end <= dataStart + available })))
            at = dataStart + available
        }
        if !last, at < total {
            outcome.problems.append("No metadata block is marked the last before the audio.")
        }
        if at < total {
            let head = ByteWindow(source: source, at: at, count: 2)
            let synced = head.u8(at) == 0xFF && (head.u8(at + 1) ?? 0) & 0xFE == 0xF8
            roots.append(FieldNode(id: "flac/audio", name: "Audio frames", offset: at, length: total - at, kind: .bytes, value: FieldText.bytes(total - at),
                                   note: synced ? "Each frame starts with the sync code FF F8 or FF F9 and a header that says its block size; the frames are not listed one by one."
                                       : "This does not start with a frame's sync code, FF F8."))
            if !synced { outcome.problems.append("The audio does not start with a frame's sync code.") }
        }
        outcome.roots = roots
        var summary = "FLAC"
        if let info {
            summary += ", \(info.rate) Hz, \(info.channels) ch, \(info.bits)-bit"
            if info.rate > 0, info.samples > 0 {
                summary += ", " + audioDuration(Double(info.samples) / Double(info.rate))
            }
        }
        if let title { summary += ", \"\(title)\"" + (artist.map { " by \($0)" } ?? "") }
        outcome.summary = summary
        return outcome
    }

    static func seekPoints(_ source: ByteSource, at start: Int64, count: Int64, id: String) -> [FieldNode] {
        let shown = min(count, 100_000)
        let window = ByteWindow(source: source, at: start, count: Int(shown * 18))
        var nodes: [FieldNode] = []
        for index in 0..<shown {
            let at = start + index * 18
            guard let sample = window.u64(at, .big), let offset = window.u64(at + 8, .big), let samples = window.u16(at + 16, .big) else { break }
            let placeholder = sample == UInt64.max
            nodes.append(FieldNode(id: id + "/\(index + 1)", name: "Point \(index + 1)", offset: at, length: 18, kind: placeholder ? .padding : .integer,
                                   value: placeholder ? "placeholder" : "sample \(sample) at +\(offset), \(samples) samples"))
        }
        return nodes
    }
}

/// A length of time as a player shows it: "0.25 s" under a minute, "3:07" over.
func audioDuration(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "?" }
    if seconds < 60 { return String(format: "%.2f s", seconds) }
    let whole = Int(seconds.rounded())
    return whole >= 3600 ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60) : String(format: "%d:%02d", whole / 60, whole % 60)
}
