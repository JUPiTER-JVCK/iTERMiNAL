import Foundation

/// What in a PDF is worth a look before it is opened in a reader: JavaScript, actions that run when it is
/// opened, programs it can start, files it carries, and names spelt so that a plain search misses them.
///
/// None of this is wrong with a file, and most PDFs that have one of these are harmless: a form that adds up
/// its fields runs JavaScript. These are the things a harmful PDF needs, so they are where to look. They are
/// found by the names a PDF uses for them, in every object and in every object stream that can be decoded,
/// the way peepdf and pdfid find them, and nothing found is ever run.
struct PDFFindingsTally {
    struct Rule {
        let key: String
        let names: Set<String>
        let level: StructureFinding.Level
        let title: String
        let explanation: String
    }

    /// In the order they are listed: what can run code or start things first.
    static let rules: [Rule] = [
        Rule(key: "javascript", names: ["JavaScript", "JS"], level: .caution, title: "Runs JavaScript",
             explanation: "A reader runs this JavaScript when the document, a page or a form field asks it to."),
        Rule(key: "launch", names: ["Launch"], level: .caution, title: "Can start a program or open a file",
             explanation: "A Launch action asks the reader to run a program or open a file on this computer."),
        Rule(key: "richmedia", names: ["RichMedia", "Flash"], level: .caution, title: "Holds embedded media",
             explanation: "Rich media is played by a plug-in inside the reader, and was how Flash got into PDFs."),
        Rule(key: "openaction", names: ["OpenAction"], level: .notice, title: "Acts when it is opened",
             explanation: "OpenAction says what happens as the document opens: usually going to a page, but it can be any action."),
        Rule(key: "aa", names: ["AA"], level: .notice, title: "Acts on events",
             explanation: "Additional actions run when a page opens or closes, or a field is entered, left or changed."),
        Rule(key: "embedded", names: ["EmbeddedFile", "EmbeddedFiles", "FileAttachment"], level: .notice, title: "Carries attached files",
             explanation: "Files kept inside the document, which a reader can save or open."),
        Rule(key: "submit", names: ["SubmitForm"], level: .notice, title: "Can send its form somewhere",
             explanation: "A SubmitForm action sends what is typed into the form to an address."),
        Rule(key: "goto", names: ["GoToR", "GoToE"], level: .notice, title: "Opens other documents",
             explanation: "These actions open another PDF, or one attached to this one."),
        Rule(key: "uri", names: ["URI"], level: .notice, title: "Links to web addresses",
             explanation: "A URI action opens a web address."),
        Rule(key: "xfa", names: ["XFA"], level: .notice, title: "Has an XFA form",
             explanation: "XFA forms are XML that can hold scripts of their own."),
        Rule(key: "jbig2", names: ["JBIG2Decode"], level: .notice, title: "Uses JBIG2 images",
             explanation: "Images compressed with JBIG2, a decoder with a long history of security holes."),
    ]

    private static let ruleIndex: [String: Int] = {
        var index: [String: Int] = [:]
        for (position, rule) in rules.enumerated() { for name in rule.names { index[name] = position } }
        return index
    }()

    /// One object where something was found.
    struct Place: Equatable {
        let number: Int64
        let revision: Int
        let nodeID: String
        let offset: Int64
        let length: Int64
        /// The object stream it was decoded out of, when it was in one.
        let insideStream: Int64?
    }

    static let maxPlaces = 1000

    private var places: [[Place]] = Array(repeating: [], count: rules.count)
    private var counts: [Int] = Array(repeating: 0, count: rules.count)
    private var disguised: [String] = []
    private var disguisedPlaces: [Place] = []
    private var disguisedCount = 0

    /// Counts the names `hits` holds as found at `place`, each rule once for the place.
    mutating func add(_ hits: [PDFNames.Hit], at place: Place) {
        var seen = Set<Int>()
        var disguisedHere = false
        for hit in hits {
            if hit.disguised {
                if disguised.count < 8, !disguised.contains(hit.name) { disguised.append(hit.name) }
                disguisedHere = true
            }
            guard let rule = PDFFindingsTally.ruleIndex[hit.name], seen.insert(rule).inserted else { continue }
            counts[rule] += 1
            if places[rule].count < PDFFindingsTally.maxPlaces { places[rule].append(place) }
        }
        if disguisedHere {
            disguisedCount += 1
            if disguisedPlaces.count < PDFFindingsTally.maxPlaces { disguisedPlaces.append(place) }
        }
    }

    /// The findings, for a file of `revisions` revisions, and what could not be looked through.
    func findings(revisions: Int, unreadObjectStreams: Int, unreadPlace: Place?) -> [StructureFinding] {
        var out: [StructureFinding] = []
        if let first = disguisedPlaces.first {
            let names = disguised.map { "/" + $0 }.joined(separator: ", ")
            out.append(StructureFinding(level: .caution, title: "Hides names with escapes",
                                        detail: "Names spelt with # escapes for plain letters (here \(names)) mean the same to a reader but slip past a search for them. Writers have no need to do it. "
                                            + PDFFindingsTally.whereWords(disguisedPlaces, total: disguisedCount, revisions: revisions),
                                        nodeID: first.nodeID, offset: first.offset, length: first.length))
        }
        for (index, rule) in PDFFindingsTally.rules.enumerated() {
            guard let first = places[index].first else { continue }
            out.append(StructureFinding(level: rule.level, title: rule.title,
                                        detail: rule.explanation + " " + PDFFindingsTally.whereWords(places[index], total: counts[index], revisions: revisions),
                                        nodeID: first.nodeID, offset: first.offset, length: first.length))
        }
        // A caution before a notice, and otherwise in the order above.
        out.sort { $0.level == .caution && $1.level != .caution }
        if unreadObjectStreams > 0, let place = unreadPlace {
            out.append(StructureFinding(level: .notice, title: "Not everything could be looked through",
                                        detail: "\(unreadObjectStreams) object \(unreadObjectStreams == 1 ? "stream" : "streams") could not be decoded, so the objects packed into \(unreadObjectStreams == 1 ? "it" : "them") are not looked through for any of this. The first is object \(place.number).",
                                        nodeID: place.nodeID, offset: place.offset, length: place.length))
        }
        return out
    }

    /// "In objects 12, 15 (revision 2) and 40." The first eight places, and how many more.
    static func whereWords(_ places: [Place], total: Int, revisions: Int) -> String {
        func word(_ place: Place) -> String {
            var notes: [String] = []
            if revisions > 1 { notes.append("revision \(place.revision)") }
            if let stream = place.insideStream { notes.append("in object stream \(stream)") }
            return "\(place.number)" + (notes.isEmpty ? "" : " (" + notes.joined(separator: ", ") + ")")
        }
        let shown = places.prefix(8).map(word)
        let more = total - shown.count
        var list: String
        if shown.count == 1, more == 0 {
            list = "In object " + shown[0] + "."
        } else if more > 0 {
            list = "In objects " + shown.joined(separator: ", ") + " and \(more) more."
        } else {
            list = "In objects " + shown.dropLast().joined(separator: ", ") + " and " + shown[shown.count - 1] + "."
        }
        if revisions > 1, places.allSatisfy({ $0.revision > 1 }) {
            list += " Only in what later updates added to the file."
        }
        return list
    }
}
