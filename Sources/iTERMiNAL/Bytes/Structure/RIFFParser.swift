import Foundation

/// RIFF taken apart: WAV audio and AVI video, and any other RIFF form but WebP, which has a parser of its own.
/// A RIFF file is chunks: a four-letter id, a little-endian length, the data, and a pad byte to an even length.
/// LIST chunks hold more chunks. A WAV's `fmt ` chunk says how its samples are stored, and is read field by field.
enum RIFFParser: FormatParser {
    static let identity = FormatIdentity(id: "wav", name: "a WAV audio file", detail: "RIFF waveform", hasParser: true)
    static var alsoParses: [String] { ["avi", "riff"] }
    static let maxDepth = 8

    static func matches(head: [UInt8], length: Int64) -> Bool {
        guard head.count >= 12, Array(head[0..<4]) == Array("RIFF".utf8) else { return false }
        let form = Array(head[8..<12])
        return form != Array("WEBP".utf8) && form.allSatisfy { (0x20...0x7E).contains($0) }
    }

    static func formatTagName(_ tag: UInt64) -> String {
        switch tag {
        case 1: return "1 · PCM"
        case 2: return "2 · Microsoft ADPCM"
        case 3: return "3 · IEEE float"
        case 6: return "6 · A-law"
        case 7: return "7 · μ-law"
        case 0x11: return "0x11 · IMA ADPCM"
        case 0x50: return "0x50 · MPEG"
        case 0x55: return "0x55 · MP3"
        case 0xFFFE: return "0xFFFE · extensible: the subformat says"
        default: return FieldText.hexNumber(tag, size: 2)
        }
    }

    static func chunkNote(_ id: String) -> String? {
        switch id {
        case "fmt ": return "How the samples are stored: channels, rate, bits."
        case "data": return "The samples."
        case "fact": return "How many samples there are, for compressed audio."
        case "LIST": return "A list of more chunks."
        case "INFO": return "Text about the file: title, artist, software."
        case "id3 ", "ID3 ": return "An ID3 tag, as MP3 files have."
        case "bext": return "Broadcast WAV: who made it, and when."
        case "cue ": return "Points in the audio."
        case "smpl": return "Sampler settings: loops and the root note."
        case "JUNK", "PAD ": return "Filler, to align what follows."
        case "hdrl": return "AVI: the headers."
        case "movi": return "AVI: the audio and video data."
        case "idx1": return "AVI: an index of the data chunks."
        case "avih": return "AVI: the main header."
        case "strl": return "AVI: one stream's headers."
        case "strh": return "AVI: a stream header."
        case "strf": return "AVI: a stream's format."
        default: return nil
        }
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        let head = ByteWindow(source: source, at: 0, count: 12)
        let declared = Int64(head.u32(4, .little) ?? 0)
        let form = head.slice(8, 4).map { String(decoding: $0, as: UTF8.self) } ?? "????"
        let end = min(total, 8 + declared)
        var counted = 0
        var facts: (channels: UInt64, rate: UInt64, bits: UInt64, tag: UInt64)?
        var dataLength: Int64 = 0
        var problems: [String] = []

        func chunks(from start: Int64, to limit: Int64, prefix: String, depth: Int) -> [FieldNode] {
            var nodes: [FieldNode] = []
            var at = start
            var index = 0
            while at + 8 <= limit {
                if counted >= context.maxRecords || context.isCancelled() {
                    outcome.listingLimit = "Only the first \(context.maxRecords) chunks are listed."
                    break
                }
                counted += 1
                index += 1
                let window = ByteWindow(source: source, at: at, count: 12)
                let fourCC = window.slice(at, 4).map { String(decoding: $0.map(HexGeometry.textByte), as: UTF8.self) } ?? "????"
                let size = Int64(window.u32(at + 4, .little) ?? 0)
                let dataStart = at + 8
                let available = min(size, limit - dataStart)
                let padded = size + (size & 1)
                let id = prefix + "/" + FieldList.slug(fourCC) + "\(index)"
                var children: [FieldNode] = [
                    FieldNode(id: id + "/id", name: "Chunk ID", offset: at, length: 4, kind: .text, value: fourCC),
                    FieldNode(id: id + "/size", name: "Size", offset: at + 4, length: 4, kind: .integer, value: FieldText.bytes(size)),
                ]
                var value = FieldText.bytes(size)
                if size > limit - dataStart {
                    problems.append("The \(fourCC.trimmingCharacters(in: .whitespaces)) chunk at \(at) says it is \(FieldText.bytes(size)) and only \(FieldText.bytes(max(0, limit - dataStart))) are left.")
                }
                if (fourCC == "LIST" || fourCC == "RIFF"), available >= 4, depth < maxDepth {
                    let listType = source.read(dataStart..<(dataStart + 4))
                    let type = String(decoding: listType.map(HexGeometry.textByte), as: UTF8.self)
                    children.append(FieldNode(id: id + "/type", name: "List type", offset: dataStart, length: 4, kind: .text, value: type, note: chunkNote(type)))
                    children += chunks(from: dataStart + 4, to: dataStart + available, prefix: id, depth: depth + 1)
                    value = type
                } else if fourCC == "fmt ", available >= 16 {
                    let window = ByteWindow(source: source, at: dataStart, count: Int(min(available, 64)))
                    var f = FieldList(idPrefix: id, window: window, endianness: .little)
                    let tag = f.uint("Format", at: dataStart, size: 2, value: { formatTagName($0) }) ?? 0
                    let channels = f.uint("Channels", at: dataStart + 2, size: 2) ?? 0
                    let rate = f.uint("Sample rate", at: dataStart + 4, size: 4, value: { "\($0) Hz" }) ?? 0
                    f.uint("Byte rate", at: dataStart + 8, size: 4, value: { "\($0) bytes a second" })
                    f.uint("Block align", at: dataStart + 12, size: 2, value: { "\($0) bytes a frame" }, note: { _ in "The bytes of one sample of every channel." })
                    let bits = f.uint("Bits per sample", at: dataStart + 14, size: 2) ?? 0
                    if available >= 18 {
                        let extra = f.uint("Extension size", at: dataStart + 16, size: 2) ?? 0
                        if tag == 0xFFFE, extra >= 22, available >= 40 {
                            f.uint("Valid bits per sample", at: dataStart + 18, size: 2)
                            f.uint("Channel mask", at: dataStart + 20, size: 4, kind: .flags, value: { FieldText.hexNumber($0, size: 4) },
                                   note: { _ in "Which speakers the channels are for: 1 front left, 2 front right, 4 centre, 8 low frequency…" })
                            f.bytes("Subformat", at: dataStart + 24, length: 16, note: "A GUID whose first two bytes are the format: 01 00 for PCM, 03 00 for float.")
                        } else if extra > 0 {
                            f.bytes("Extension", at: dataStart + 18, length: min(Int64(extra), available - 18))
                        }
                    }
                    children += f.nodes
                    facts = (channels, rate, bits, tag)
                    value = "\(formatTagName(tag).components(separatedBy: " · ").last ?? ""), \(channels) ch, \(rate) Hz, \(bits)-bit"
                } else if available > 0 {
                    if fourCC == "data" { dataLength += available }
                    let isText = depth > 0 && fourCC.first.map { $0.isUppercase } == true && fourCC != "data" && available <= 4096
                    let text = isText ? source.read(dataStart..<(dataStart + available)) : []
                    let readable = isText && text.prefix { $0 != 0 }.count > 0 && text.drop { $0 != 0 }.allSatisfy { $0 == 0 }
                        && text.prefix { $0 != 0 }.allSatisfy { (0x20...0x7E).contains($0) || $0 >= 0x80 }
                    if readable {
                        value = String(decoding: text.prefix { $0 != 0 }, as: UTF8.self)
                    }
                    children.append(FieldNode(id: id + "/data", name: "Data", offset: dataStart, length: available, kind: readable ? .text : .bytes,
                                              value: readable ? value : FieldText.bytes(available)))
                }
                if padded > size, dataStart + padded <= limit {
                    children.append(FieldNode(id: id + "/pad", name: "Pad byte", offset: dataStart + size, length: 1, kind: .padding, note: "Chunks are padded to an even length."))
                }
                let chunkEnd = min(limit, dataStart + padded)
                nodes.append(FieldNode(id: id, name: fourCC.trimmingCharacters(in: .whitespaces).isEmpty ? "Chunk" : fourCC, offset: at, length: chunkEnd - at,
                                       value: value, note: chunkNote(fourCC), children: .list(children)))
                if outcome.listingLimit != nil { break }
                at = chunkEnd
                if dataStart + size > limit { break }
            }
            if at < limit, limit - at < 8, outcome.listingLimit == nil {
                nodes.append(FieldNode(id: prefix + "/leftover", name: "Leftover", offset: at, length: limit - at, kind: .problem, value: FieldText.bytes(limit - at),
                                       note: "Too few bytes for another chunk header."))
            }
            return nodes
        }

        var header: [FieldNode] = [
            FieldNode(id: "riff/magic", name: "Signature", offset: 0, length: 4, kind: .magic, value: "RIFF"),
            FieldNode(id: "riff/size", name: "Size", offset: 4, length: 4, kind: .integer, value: FieldText.bytes(declared), note: "The bytes after these eight."),
            FieldNode(id: "riff/form", name: "Form type", offset: 8, length: 4, kind: .text, value: form),
        ]
        header += chunks(from: 12, to: max(12, end), prefix: "riff", depth: 0)
        outcome.roots = [FieldNode(id: "riff", name: "RIFF " + form.trimmingCharacters(in: .whitespaces), offset: 0, length: end, value: FieldText.bytes(end), children: .list(header))]
        if 8 + declared > total {
            problems.append("The header says the file is \(FieldText.bytes(8 + declared)) and it is \(FieldText.bytes(total)).")
        } else if 8 + declared < total {
            outcome.roots.append(FieldNode(id: "riff/after", name: "Data after the RIFF", offset: 8 + declared, length: total - 8 - declared, kind: .bytes,
                                           value: FieldText.bytes(total - 8 - declared)))
        }
        outcome.problems = Array(problems.prefix(20))
        switch form {
        case "WAVE":
            var summary = "WAV audio"
            if let facts {
                summary += ", \(formatTagName(facts.tag).components(separatedBy: " · ").last ?? ""), \(facts.channels) ch, \(facts.rate) Hz, \(facts.bits)-bit"
                let frame = facts.channels * max(facts.bits, 1) / 8
                if facts.tag == 1 || facts.tag == 3 || facts.tag == 0xFFFE, frame > 0, facts.rate > 0 {
                    let seconds = Double(dataLength) / Double(frame) / Double(facts.rate)
                    summary += String(format: ", %.2f s", seconds)
                }
            }
            outcome.summary = summary
            outcome.identity = identity
        case "AVI ":
            outcome.summary = "AVI video, \(counted) chunks"
            outcome.identity = FormatIdentity(id: "avi", name: "an AVI video", detail: "RIFF audio video interleave", hasParser: true)
        default:
            outcome.summary = "RIFF \(form.trimmingCharacters(in: .whitespaces)), \(counted) chunks"
            outcome.identity = FormatIdentity(id: "riff", name: "a RIFF file", detail: "chunked container", hasParser: true)
        }
        return outcome
    }
}
