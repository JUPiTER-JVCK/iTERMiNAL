import Foundation

/// MP3 taken apart: the ID3v2 tag at the start and its frames (title, artist, the cover picture), the MPEG audio
/// frames, a Xing or LAME header in the first of them that says how many there are, and an ID3v1 tag at the end.
/// Each audio frame's four-byte header says its bitrate and sample rate, and so how long it is; the frames are
/// walked one after another, and listed when their group is opened.
enum MP3Parser: FormatParser {
    static let identity = FormatIdentity(id: "mp3", name: "an MP3 audio file", detail: "MPEG audio", hasParser: true)
    /// How far past junk the walk looks for the next frame.
    static let resyncLimit: Int64 = 64 * 1024

    /// One audio frame's header, as its four bytes say.
    struct FrameHeader: Equatable {
        /// 1, 2 or 2.5 (written 25).
        let version: Int
        let layer: Int
        let bitrate: Int
        let sampleRate: Int
        let padding: Bool
        let protected: Bool
        let channelMode: Int
        let length: Int
        let samples: Int

        var versionName: String { version == 25 ? "MPEG 2.5" : "MPEG \(version)" }
        var layerName: String { ["", "I", "II", "III"][layer] }
        var isMono: Bool { channelMode == 3 }

        init?(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8) {
            guard b0 == 0xFF, b1 & 0xE0 == 0xE0 else { return nil }
            let versionBits = (b1 >> 3) & 3
            let layerBits = (b1 >> 1) & 3
            let bitrateIndex = Int(b2 >> 4)
            let rateIndex = Int((b2 >> 2) & 3)
            guard versionBits != 1, layerBits != 0, bitrateIndex != 0, bitrateIndex != 15, rateIndex != 3 else { return nil }
            version = versionBits == 3 ? 1 : versionBits == 2 ? 2 : 25
            layer = 4 - Int(layerBits)
            let table: [Int]
            switch (version == 1, layer) {
            case (true, 1): table = [32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448]
            case (true, 2): table = [32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384]
            case (true, _): table = [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
            case (false, 1): table = [32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256]
            case (false, _): table = [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
            }
            bitrate = table[bitrateIndex - 1]
            let rates = version == 1 ? [44100, 48000, 32000] : version == 2 ? [22050, 24000, 16000] : [11025, 12000, 8000]
            sampleRate = rates[rateIndex]
            padding = (b2 >> 1) & 1 == 1
            protected = b1 & 1 == 0
            channelMode = Int(b3 >> 6)
            switch layer {
            case 1:
                samples = 384
                length = (12 * bitrate * 1000 / sampleRate + (padding ? 1 : 0)) * 4
            case 2:
                samples = 1152
                length = 144 * bitrate * 1000 / sampleRate + (padding ? 1 : 0)
            default:
                samples = version == 1 ? 1152 : 576
                length = (version == 1 ? 144 : 72) * bitrate * 1000 / sampleRate + (padding ? 1 : 0)
            }
        }

        init?(_ bytes: ArraySlice<UInt8>) {
            guard bytes.count >= 4 else { return nil }
            let s = bytes.startIndex
            self.init(bytes[s], bytes[s + 1], bytes[s + 2], bytes[s + 3])
        }

        /// The bytes of side information after the header (and its CRC), where a Xing header starts.
        var sideInfo: Int { version == 1 ? (isMono ? 17 : 32) : (isMono ? 9 : 17) }
    }

    static func matches(head: [UInt8], length: Int64) -> Bool {
        if head.count >= 10, head[0] == 0x49, head[1] == 0x44, head[2] == 0x33, (2...4).contains(head[3]), head[4] != 0xFF,
           head[6..<10].allSatisfy({ $0 < 0x80 }) {
            return true
        }
        // No tag: two frames in a row, the second where the first says it ends.
        guard let first = FrameHeader(head.prefix(4)), first.layer == 3 || first.layer == 2 else { return false }
        if Int64(first.length) == length { return true }
        guard first.length + 4 <= head.count, let second = FrameHeader(head[first.length..<(first.length + 4)]) else { return false }
        return second.version == first.version && second.layer == first.layer && second.sampleRate == first.sampleRate
    }

    static let genres = ["Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop", "Jazz", "Metal", "New Age", "Oldies", "Other",
                         "Pop", "R&B", "Rap", "Reggae", "Rock", "Techno", "Industrial", "Alternative", "Ska", "Death Metal", "Pranks", "Soundtrack",
                         "Euro-Techno", "Ambient", "Trip-Hop", "Vocal", "Jazz+Funk", "Fusion", "Trance", "Classical", "Instrumental", "Acid", "House",
                         "Game", "Sound Clip", "Gospel", "Noise", "Alternative Rock", "Bass", "Soul", "Punk", "Space", "Meditative", "Instrumental Pop",
                         "Instrumental Rock", "Ethnic", "Gothic", "Darkwave", "Techno-Industrial", "Electronic", "Pop-Folk", "Eurodance", "Dream",
                         "Southern Rock", "Comedy", "Cult", "Gangsta", "Top 40", "Christian Rap", "Pop/Funk", "Jungle", "Native US", "Cabaret",
                         "New Wave", "Psychedelic", "Rave", "Showtunes", "Trailer", "Lo-Fi", "Tribal", "Acid Punk", "Acid Jazz", "Polka", "Retro",
                         "Musical", "Rock & Roll", "Hard Rock"]

    static func frameName(_ id: String) -> String? {
        let names: [String: String] = [
            "TIT2": "Title", "TT2": "Title", "TPE1": "Artist", "TP1": "Artist", "TALB": "Album", "TAL": "Album", "TRCK": "Track", "TRK": "Track",
            "TYER": "Year", "TYE": "Year", "TDRC": "Recorded", "TCON": "Genre", "TCO": "Genre", "TPE2": "Album artist", "TP2": "Album artist",
            "TCOM": "Composer", "TCM": "Composer", "TPOS": "Disc", "TPA": "Disc", "TSSE": "Encoder settings", "TSS": "Encoder settings",
            "TENC": "Encoded by", "TEN": "Encoded by", "TLEN": "Length (ms)", "TBPM": "Beats per minute", "TCOP": "Copyright", "TPUB": "Publisher",
            "TXXX": "User text", "TXX": "User text", "COMM": "Comment", "COM": "Comment", "APIC": "Picture", "PIC": "Picture",
            "USLT": "Lyrics", "ULT": "Lyrics", "PRIV": "Private", "GEOB": "Object", "UFID": "Unique file ID", "WXXX": "User link",
            "PCNT": "Play count", "POPM": "Popularity", "CHAP": "Chapter", "CTOC": "Table of contents",
        ]
        return names[id]
    }

    /// The text of a text frame: an encoding byte, then the text in it.
    static func frameText(_ bytes: ArraySlice<UInt8>) -> String? {
        guard let encoding = bytes.first else { return nil }
        let body = Array(bytes.dropFirst())
        var text: String
        switch encoding {
        case 0: text = String(body.map { Character(UnicodeScalar($0)) })
        case 1, 2:
            var units: [UInt16] = []
            var bigEndian = encoding == 2
            var index = 0
            if encoding == 1, body.count >= 2 {
                if body[0] == 0xFF, body[1] == 0xFE { bigEndian = false; index = 2 }
                else if body[0] == 0xFE, body[1] == 0xFF { bigEndian = true; index = 2 }
            }
            while index + 1 < body.count {
                units.append(bigEndian ? UInt16(body[index]) << 8 | UInt16(body[index + 1]) : UInt16(body[index + 1]) << 8 | UInt16(body[index]))
                index += 2
            }
            text = String(decoding: units, as: UTF16.self)
        case 3: text = String(decoding: body, as: UTF8.self)
        default: return nil
        }
        // Several values are separated by zeros; a trailing zero ends the text.
        while text.hasSuffix("\0") { text.removeLast() }
        return text.replacingOccurrences(of: "\0", with: " / ")
    }

    /// A syncsafe number: seven bits in each byte.
    static func syncsafe(_ bytes: ArraySlice<UInt8>) -> Int64 {
        bytes.reduce(0) { $0 << 7 | Int64($1 & 0x7F) }
    }

    static func parse(_ source: ByteSource, context: ParseContext) -> ParseOutcome {
        var outcome = ParseOutcome()
        let total = source.count
        var audioStart: Int64 = 0
        var audioEnd = total
        var title: String?
        var artist: String?

        // ID3v2 at the start, and sometimes more than one.
        var tagCount = 0
        while audioStart + 10 <= total, tagCount < 4 {
            let head = source.read(audioStart..<(audioStart + 10))
            guard head.count == 10, head[0] == 0x49, head[1] == 0x44, head[2] == 0x33 else { break }
            tagCount += 1
            let (node, end, found) = id3v2(source, at: audioStart, total: total, index: tagCount, context: context)
            outcome.roots.append(node)
            title = title ?? found.title
            artist = artist ?? found.artist
            outcome.problems += found.problems
            audioStart = end
        }

        // ID3v1 at the end: 128 bytes from "TAG".
        var trailing: [FieldNode] = []
        if total - audioStart >= 128 {
            let tail = source.read((total - 128)..<total)
            if tail.count == 128, tail[0] == 0x54, tail[1] == 0x41, tail[2] == 0x47 {
                audioEnd = total - 128
                let window = ByteWindow(base: total - 128, bytes: tail)
                var f = FieldList(idPrefix: "id3v1", window: window)
                let base = total - 128
                func text(_ name: String, _ offset: Int64, _ length: Int) -> String {
                    let raw = tail[Int(offset)..<(Int(offset) + length)]
                    let value = String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                    f.add(FieldNode(id: f.claimID(name), name: name, offset: base + offset, length: Int64(length), kind: .text, value: value.isEmpty ? "(empty)" : value))
                    return value
                }
                f.text("Signature", at: base, length: 3)
                let v1Title = text("Title", 3, 30)
                let v1Artist = text("Artist", 33, 30)
                _ = text("Album", 63, 30)
                _ = text("Year", 93, 4)
                if tail[125] == 0, tail[126] != 0 {
                    _ = text("Comment", 97, 28)
                    f.uint("Track", at: base + 126, size: 1)
                } else {
                    _ = text("Comment", 97, 30)
                }
                f.uint("Genre", at: base + 127, size: 1, value: { $0 < UInt64(genres.count) ? "\($0) · \(genres[Int($0)])" : $0 == 255 ? "255 · none" : "\($0)" })
                trailing.append(FieldNode(id: "id3v1", name: "ID3v1 tag", offset: base, length: 128, value: v1Title.isEmpty ? nil : v1Title, children: .list(f.nodes)))
                if title == nil, !v1Title.isEmpty { title = v1Title }
                if artist == nil, !v1Artist.isEmpty { artist = v1Artist }
            }
        }

        // The audio frames.
        var frames: [(offset: Int64, length: Int64, header: UInt32)] = []
        var junk: [(offset: Int64, length: Int64)] = []
        var first: FrameHeader?
        var xing: (name: String, frames: UInt64?, bytes: UInt64?, offset: Int64)?
        var window = ByteWindow(base: audioStart, bytes: [])
        var at = audioStart
        var stoppedEarly = false
        func fill(_ offset: Int64) {
            if !window.has(offset, 4) { window = ByteWindow(source: source, at: offset, count: 256 * 1024) }
        }
        func frame(at offset: Int64) -> FrameHeader? {
            guard offset + 4 <= audioEnd else { return nil }
            fill(offset)
            guard let bytes = window.slice(offset, 4), let header = FrameHeader(bytes), offset + Int64(header.length) <= audioEnd else { return nil }
            if let first, header.version != first.version || header.layer != first.layer || header.sampleRate != first.sampleRate { return nil }
            return header
        }
        func resync(from start: Int64) -> Int64? {
            var offset = start
            let limit = min(audioEnd - 4, start + resyncLimit)
            while offset <= limit {
                fill(offset)
                if window.u8(offset) == 0xFF, let header = frame(at: offset) {
                    let next = offset + Int64(header.length)
                    if next == audioEnd || frame(at: next) != nil { return offset }
                }
                offset += 1
            }
            return nil
        }
        while at + 4 <= audioEnd {
            if frames.count >= context.maxRecords * 4 || (frames.count % 4096 == 0 && context.isCancelled()) {
                stoppedEarly = true
                break
            }
            if let header = frame(at: at) {
                if first == nil {
                    // The first frame: confirmed by the one after it, unless it is the only one.
                    let next = at + Int64(header.length)
                    if next + 4 <= audioEnd, frame(at: next) == nil, let skip = resync(from: at + 1) {
                        junk.append((at, skip - at))
                        at = skip
                        continue
                    }
                    first = header
                    xing = xingHeader(source, at: at, header: header)
                }
                fill(at)
                let raw = window.slice(at, 4).map { $0.reduce(UInt32(0)) { $0 << 8 | UInt32($1) } } ?? 0
                frames.append((at, Int64(header.length), raw))
                at += Int64(header.length)
                continue
            }
            guard let next = resync(from: at + 1) else {
                junk.append((at, audioEnd - at))
                at = audioEnd
                break
            }
            junk.append((at, next - at))
            at = next
        }
        if at < audioEnd, stoppedEarly {
            outcome.listingLimit = "The frames are listed to \(FieldText.bytes(at)); the rest of the file is in the dump."
        }

        if let first {
            let audioLast = at
            let frameList = frames
            let junkList = junk
            let xingOffset = xing?.offset
            outcome.roots.append(FieldNode(id: "audio", name: "Audio", offset: frames.first?.offset ?? audioStart, length: max(0, audioLast - (frames.first?.offset ?? audioStart)),
                                           value: "\(frames.count.formatted()) frames",
                                           note: "\(first.versionName) layer \(first.layerName), \(first.sampleRate) Hz. Opened, it lists every frame.",
                                           children: .deferred(DeferredChildren { frameNodes(frameList, junk: junkList, xingOffset: xingOffset, source: source) })))
            for gap in junk where gap.offset < (frames.first?.offset ?? audioEnd) {
                outcome.roots.append(FieldNode(id: "junk\(gap.offset)", name: "Not audio", offset: gap.offset, length: gap.length, kind: .bytes, value: FieldText.bytes(gap.length),
                                               note: "Bytes before the first frame that are not a frame."))
            }
            if junk.contains(where: { $0.offset > (frames.first?.offset ?? 0) }) {
                outcome.problems.append("The frames are broken in places: \(junk.count) runs of bytes are not frames.")
            }
        } else if audioStart < audioEnd {
            outcome.roots.append(FieldNode(id: "audio", name: "Data", offset: audioStart, length: audioEnd - audioStart, kind: .bytes, value: FieldText.bytes(audioEnd - audioStart),
                                           note: "No MPEG audio frames were found here."))
            outcome.problems.append("No MPEG audio frames were found.")
        }
        outcome.roots += trailing
        outcome.roots.sort { $0.offset < $1.offset }

        var summary = "MP3"
        if let first {
            summary = first.layer == 3 ? "MP3" : "\(first.versionName) layer \(first.layerName)"
            let frameCount = xing?.frames.map { Int64($0) } ?? Int64(frames.count)
            let seconds = Double(frameCount * Int64(first.samples)) / Double(first.sampleRate)
            // The frame with a Xing or Info header holds no sound, and its bitrate is the encoder's choice.
            let audible = frames.dropFirst(xing == nil ? 0 : 1).prefix(2000)
            let bitrates = Set(audible.map { ($0.header >> 12) & 0xF })
            summary += ", \(first.sampleRate) Hz, \(first.isMono ? "mono" : "stereo"), "
            if bitrates.count > 1 || xing?.name == "Xing" || xing?.name == "VBRI" {
                summary += "variable bitrate"
            } else {
                let raw = audible.first?.header
                let shown = raw.flatMap { FrameHeader(UInt8($0 >> 24), UInt8(($0 >> 16) & 0xFF), UInt8(($0 >> 8) & 0xFF), UInt8($0 & 0xFF)) } ?? first
                summary += "\(shown.bitrate) kbit/s"
            }
            summary += ", " + audioDuration(seconds)
            if let xing { summary += ", \(xing.name) header" }
        }
        if let title { summary += ", \"\(title)\"" + (artist.map { " by \($0)" } ?? "") }
        outcome.summary = summary
        return outcome
    }

    /// A Xing, Info or VBRI header in the first frame: how many frames and bytes the file has.
    static func xingHeader(_ source: ByteSource, at offset: Int64, header: FrameHeader) -> (name: String, frames: UInt64?, bytes: UInt64?, offset: Int64)? {
        let window = ByteWindow(source: source, at: offset, count: min(header.length, 200))
        let start = offset + 4 + (header.protected ? 2 : 0) + Int64(header.sideInfo)
        if let tag = window.slice(start, 4), tag.elementsEqual("Xing".utf8) || tag.elementsEqual("Info".utf8) {
            let flags = window.u32(start + 4, .big) ?? 0
            var at = start + 8
            var frames: UInt64?
            var bytes: UInt64?
            if flags & 1 != 0 { frames = window.u32(at, .big).map { UInt64($0) }; at += 4 }
            if flags & 2 != 0 { bytes = window.u32(at, .big).map { UInt64($0) } }
            return (String(decoding: tag, as: UTF8.self), frames, bytes, start)
        }
        if let tag = window.slice(offset + 36, 4), tag.elementsEqual("VBRI".utf8) {
            return ("VBRI", window.u32(offset + 36 + 14, .big).map { UInt64($0) }, window.u32(offset + 36 + 10, .big).map { UInt64($0) }, offset + 36)
        }
        return nil
    }

    static func frameNodes(_ frames: [(offset: Int64, length: Int64, header: UInt32)], junk: [(offset: Int64, length: Int64)], xingOffset: Int64?,
                           source: ByteSource) -> [FieldNode] {
        var nodes: [FieldNode] = []
        let firstOffset = frames.first?.offset ?? 0
        var junkIndex = junk.firstIndex { $0.offset > firstOffset } ?? junk.count
        for (index, frame) in frames.enumerated() {
            while junkIndex < junk.count, junk[junkIndex].offset < frame.offset {
                let gap = junk[junkIndex]
                nodes.append(FieldNode(id: "audio/junk\(gap.offset)", name: "Not a frame", offset: gap.offset, length: gap.length, kind: .problem,
                                       value: FieldText.bytes(gap.length), note: "Bytes between frames that are not a frame."))
                junkIndex += 1
            }
            let raw = frame.header
            guard let header = FrameHeader(UInt8(raw >> 24), UInt8((raw >> 16) & 0xFF), UInt8((raw >> 8) & 0xFF), UInt8(raw & 0xFF)) else { continue }
            let id = "audio/frame\(index + 1)"
            let window = ByteWindow(base: frame.offset, bytes: [UInt8(raw >> 24), UInt8((raw >> 16) & 0xFF), UInt8((raw >> 8) & 0xFF), UInt8(raw & 0xFF)])
            var f = FieldList(idPrefix: id, window: window, endianness: .big)
            f.bits("Sync", at: frame.offset, size: 4, shift: 21, width: 11, kind: .magic, value: { _ in "11 bits set" })
            f.bits("Version", at: frame.offset, size: 4, shift: 19, width: 2, value: { _ in header.versionName })
            f.bits("Layer", at: frame.offset, size: 4, shift: 17, width: 2, value: { _ in header.layerName })
            f.bits("CRC", at: frame.offset, size: 4, shift: 16, width: 1, value: { $0 == 0 ? "follows the header" : "none" })
            f.bits("Bitrate", at: frame.offset, size: 4, shift: 12, width: 4, value: { _ in "\(header.bitrate) kbit/s" })
            f.bits("Sample rate", at: frame.offset, size: 4, shift: 10, width: 2, value: { _ in "\(header.sampleRate) Hz" })
            f.bits("Padding", at: frame.offset, size: 4, shift: 9, width: 1, value: { $0 == 1 ? "one byte" : "none" })
            f.bits("Channels", at: frame.offset, size: 4, shift: 6, width: 2, value: { ["stereo", "joint stereo", "dual channel", "mono"][Int($0)] })
            f.bits("Copyright", at: frame.offset, size: 4, shift: 3, width: 1, value: { $0 == 1 ? "yes" : "no" })
            f.bits("Original", at: frame.offset, size: 4, shift: 2, width: 1, value: { $0 == 1 ? "yes" : "no" })
            var children = [FieldNode(id: id + "/header", name: "Header", offset: frame.offset, length: 4, value: FieldText.hexNumber(UInt64(raw), size: 4),
                                      children: .list(f.nodes))]
            if let xingOffset, xingOffset > frame.offset, xingOffset < frame.offset + frame.length {
                if xingOffset > frame.offset + 4 {
                    children.append(FieldNode(id: id + "/side", name: "Side information", offset: frame.offset + 4, length: xingOffset - frame.offset - 4, kind: .bytes))
                }
                let tag = String(decoding: source.read(xingOffset..<(xingOffset + 4)), as: UTF8.self)
                children.append(FieldNode(id: id + "/xing", name: "\(tag) header", offset: xingOffset, length: frame.offset + frame.length - xingOffset, kind: .bytes,
                                          note: "Says how many frames and bytes the file has, for a player to show its length and seek. This frame holds no sound."))
            } else if frame.length > 4 {
                children.append(FieldNode(id: id + "/data", name: "Data", offset: frame.offset + 4, length: frame.length - 4, kind: .bytes, value: FieldText.bytes(frame.length - 4)))
            }
            nodes.append(FieldNode(id: id, name: "Frame \(index + 1)", offset: frame.offset, length: frame.length,
                                   value: "\(header.bitrate) kbit/s, \(FieldText.bytes(frame.length))", children: .list(children)))
        }
        return nodes
    }

    /// An ID3v2 tag: its header, its frames, and the padding after them. Each frame is read on its own, so a tag
    /// with a picture of many megabytes is read no more than one with none.
    static func id3v2(_ source: ByteSource, at start: Int64, total: Int64, index: Int, context: ParseContext)
        -> (node: FieldNode, end: Int64, found: (title: String?, artist: String?, problems: [String])) {
        let head = source.read(start..<(start + 10))
        let major = Int(head[3])
        let flags = head[5]
        let size = syncsafe(head[6..<10])
        let hasFooter = major == 4 && flags & 0x10 != 0
        let end = min(total, start + 10 + size + (hasFooter ? 10 : 0))
        let id = index == 1 ? "id3" : "id3-\(index)"
        var problems: [String] = []
        var title: String?
        var artist: String?
        var f = FieldList(idPrefix: id, window: ByteWindow(base: start, bytes: head), endianness: .big)
        f.group("Header", at: start, length: 10, value: "ID3v2.\(major).\(head[4])") { h in
            h.text("Signature", at: start, length: 3)
            h.uint("Version", at: start + 3, size: 1, value: { "2.\($0)" })
            h.uint("Revision", at: start + 4, size: 1)
            h.uint("Flags", at: start + 5, size: 1, kind: .flags, value: { raw in
                let names = [(0x80, "unsynchronised"), (0x40, "extended header"), (0x20, "experimental"), (0x10, "footer")]
                let set = names.filter { raw & UInt64($0.0) != 0 }.map { $0.1 }
                return set.isEmpty ? "none" : set.joined(separator: ", ")
            })
            h.uint("Size", at: start + 6, size: 4, value: { _ in FieldText.bytes(size) }, note: { _ in "Seven bits in each byte, so no byte of it looks like the start of an audio frame." })
        }
        if start + 10 + size > total { problems.append("The ID3 tag says it is \(FieldText.bytes(size)) and the file ends first.") }
        var at = start + 10
        let framesEnd = max(at, end - (hasFooter ? 10 : 0))
        if flags & 0x40 != 0 {
            let extended = ByteWindow(source: source, at: at, count: 4)
            if let bytes = extended.slice(at, 4) {
                let length = major == 4 ? syncsafe(bytes) : Int64(extended.u32(at, .big) ?? 0) + 4
                if length >= 4, at + length <= framesEnd {
                    f.add(FieldNode(id: f.claimID("Extended header"), name: "Extended header", offset: at, length: length, kind: .bytes, value: FieldText.bytes(length)))
                    at += length
                }
            }
        }
        let unsynchronised = flags & 0x80 != 0
        let idLength: Int64 = major == 2 ? 3 : 4
        let headerLength: Int64 = major == 2 ? 6 : 10
        var count = 0
        while at + headerLength <= framesEnd, count < context.maxRecords {
            let frameHead = ByteWindow(source: source, at: at, count: Int(headerLength))
            guard let idBytes = frameHead.slice(at, Int(idLength)), idBytes.allSatisfy({ (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) }) else { break }
            let frameID = String(decoding: idBytes, as: UTF8.self)
            let length: Int64
            if major == 2 {
                length = Int64(frameHead.uint(at + 3, size: 3, .big) ?? 0)
            } else if major == 4 {
                length = syncsafe(frameHead.slice(at + 4, 4) ?? [])
            } else {
                length = Int64(frameHead.u32(at + 4, .big) ?? 0)
            }
            count += 1
            let dataStart = at + headerLength
            let nodeID = f.claimID(frameID)
            guard dataStart + length <= framesEnd else {
                f.add(FieldNode(id: nodeID, name: frameID, offset: at, length: framesEnd - at, kind: .problem,
                                note: "The \(frameID) frame says it is \(FieldText.bytes(length)) and the tag ends first."))
                problems.append("The \(frameID) frame runs past the end of the ID3 tag.")
                at = framesEnd
                break
            }
            // Enough of the data for its text, or for a picture's type and description.
            let data = ArraySlice(source.read(dataStart..<(dataStart + min(length, 64 * 1024))))
            var value: String?
            var export: FieldExport?
            if frameID.first == "T", !unsynchronised { value = frameText(data) }
            if ["COMM", "COM", "USLT", "ULT"].contains(frameID), data.count > 4, !unsynchronised {
                // Encoding, language, a description ended by a zero, then the text.
                let body = Array(data.dropFirst(4))
                var split = 0
                if data.first == 1 || data.first == 2 {
                    while split + 1 < body.count, body[split] != 0 || body[split + 1] != 0 { split += 2 }
                    split = min(body.count, split + 2)
                } else {
                    split = min(body.count, (body.firstIndex(of: 0) ?? body.count) + 1)
                }
                value = frameText(ArraySlice([data[data.startIndex]] + body[split...]))
            }
            if frameID == "APIC" || frameID == "PIC", data.count > 4, !unsynchronised {
                var p = data.startIndex + 1
                var mime: String
                if frameID == "APIC" {
                    let mimeEnd = data[p...].firstIndex(of: 0) ?? data.endIndex
                    mime = String(decoding: data[p..<mimeEnd], as: UTF8.self)
                    p = min(data.endIndex, mimeEnd + 1)
                } else {
                    mime = String(decoding: data[p..<min(data.endIndex, p + 3)], as: UTF8.self)
                    p = min(data.endIndex, p + 3)
                }
                p = min(data.endIndex, p + 1) // the picture's type: cover, back, artist…
                if data[data.startIndex] == 1 || data[data.startIndex] == 2 {
                    while p + 1 < data.endIndex, data[p] != 0 || data[p + 1] != 0 { p += 2 }
                    p = min(data.endIndex, p + 2)
                } else {
                    p = min(data.endIndex, (data[p...].firstIndex(of: 0) ?? data.endIndex) + 1)
                }
                let imageStart = dataStart + Int64(p - data.startIndex)
                let imageLength = dataStart + length - imageStart
                if mime.isEmpty { mime = "image" }
                value = "\(mime), \(FieldText.bytes(imageLength))"
                let lower = mime.lowercased()
                let ext = lower.contains("png") ? "png" : lower.contains("gif") ? "gif" : "jpg"
                export = FieldExport(suggestedName: "cover.\(ext)", what: "Picture", content: .range(imageStart..<(imageStart + imageLength)))
            }
            if frameID == "TIT2" || frameID == "TT2" { title = value }
            if frameID == "TPE1" || frameID == "TP1" { artist = value }
            let shown = value.map { String($0.prefix(200)) }
            var children = [
                FieldNode(id: nodeID + "/id", name: "Frame ID", offset: at, length: idLength, kind: .text, value: frameID),
                FieldNode(id: nodeID + "/size", name: "Size", offset: at + idLength, length: major == 2 ? 3 : 4, kind: .integer, value: FieldText.bytes(length)),
            ]
            if major != 2 {
                children.append(FieldNode(id: nodeID + "/flags", name: "Flags", offset: at + 8, length: 2, kind: .flags,
                                          value: FieldText.hexNumber(UInt64(frameHead.u16(at + 8, .big) ?? 0), size: 2)))
            }
            if length > 0 {
                children.append(FieldNode(id: nodeID + "/data", name: "Data", offset: dataStart, length: length, kind: value == nil ? .bytes : .text,
                                          value: shown ?? FieldText.bytes(length), export: export))
            }
            f.add(FieldNode(id: nodeID, name: frameName(frameID).map { "\(frameID) · \($0)" } ?? frameID, offset: at, length: headerLength + length,
                            value: shown ?? FieldText.bytes(length), children: .list(children)))
            at = dataStart + length
        }
        if at < framesEnd {
            let zeros = source.read(at..<min(framesEnd, at + 4096)).allSatisfy { $0 == 0 }
            f.add(FieldNode(id: f.claimID("Padding"), name: zeros ? "Padding" : "Not a frame", offset: at, length: framesEnd - at, kind: zeros ? .padding : .bytes,
                            value: FieldText.bytes(framesEnd - at), note: zeros ? "Room for the tag to grow without the audio being moved." : nil))
        }
        if hasFooter, end - 10 >= framesEnd {
            f.add(FieldNode(id: f.claimID("Footer"), name: "Footer", offset: end - 10, length: 10, kind: .bytes, note: "The header again, as \"3DI\", for reading the tag from the end."))
        }
        let node = FieldNode(id: id, name: "ID3v2 tag", offset: start, length: end - start, value: "v2.\(major), \(count) \(count == 1 ? "frame" : "frames")",
                             children: .list(f.nodes))
        return (node, end, (title, artist, problems))
    }
}
