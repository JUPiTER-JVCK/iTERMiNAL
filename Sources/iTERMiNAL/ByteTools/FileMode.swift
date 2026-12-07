import Foundation

/// A Unix file's mode: who may read, write and run it, the setuid, setgid and sticky bits, and, when it is known,
/// what kind of file it is. Read from octal (`755`, `4755`, `100644` as `stat` gives it) or from `ls -l`'s
/// `-rwxr-xr-x`, and changed by `chmod`'s symbolic clauses (`u+x,go-w`).
struct FileMode: Equatable {
    enum Kind: String, CaseIterable, Equatable {
        case regular, directory, symlink, fifo, socket, block, character

        /// The `S_IFMT` bits `stat` puts above the permissions.
        var typeBits: UInt32 {
            switch self {
            case .fifo: return 0o010000
            case .character: return 0o020000
            case .directory: return 0o040000
            case .block: return 0o060000
            case .regular: return 0o100000
            case .symlink: return 0o120000
            case .socket: return 0o140000
            }
        }

        /// The first character of `ls -l`.
        var letter: Character {
            switch self {
            case .regular: return "-"
            case .directory: return "d"
            case .symlink: return "l"
            case .fifo: return "p"
            case .socket: return "s"
            case .block: return "b"
            case .character: return "c"
            }
        }

        var title: String {
            switch self {
            case .regular: return "Regular file"
            case .directory: return "Directory"
            case .symlink: return "Symbolic link"
            case .fifo: return "Named pipe (FIFO)"
            case .socket: return "Socket"
            case .block: return "Block device"
            case .character: return "Character device"
            }
        }

        init?(typeBits: UInt32) {
            guard let kind = Kind.allCases.first(where: { $0.typeBits == typeBits & 0o170000 }) else { return nil }
            self = kind
        }

        init?(letter: Character) {
            guard let kind = Kind.allCases.first(where: { $0.letter == letter }) else { return nil }
            self = kind
        }
    }

    /// The three classes a mode gives permissions to.
    enum Who: Int, CaseIterable {
        case user, group, other

        var title: String {
            switch self {
            case .user: return "Owner"
            case .group: return "Group"
            case .other: return "Others"
            }
        }

        var letter: Character {
            switch self {
            case .user: return "u"
            case .group: return "g"
            case .other: return "o"
            }
        }

        /// How far this class's `rwx` is shifted: 6 for the owner, 3 for the group, 0 for others.
        var shift: UInt16 { UInt16(6 - rawValue * 3) }
    }

    static let setUID: UInt16 = 0o4000
    static let setGID: UInt16 = 0o2000
    static let sticky: UInt16 = 0o1000
    static let read: UInt16 = 4
    static let write: UInt16 = 2
    static let execute: UInt16 = 1

    /// The low twelve bits: permissions and the three special bits.
    var permissions: UInt16
    /// What kind of file it is, when the input said: `stat`'s type bits, or `ls`'s first letter.
    var kind: Kind?

    init(permissions: UInt16, kind: Kind? = nil) {
        self.permissions = permissions & 0o7777
        self.kind = kind
    }

    /// The `rwx` bits of one class, as 0 to 7.
    func bits(_ who: Who) -> UInt16 { (permissions >> who.shift) & 7 }

    func has(_ who: Who, _ bit: UInt16) -> Bool { bits(who) & bit != 0 }

    var isSetUID: Bool { permissions & FileMode.setUID != 0 }
    var isSetGID: Bool { permissions & FileMode.setGID != 0 }
    var isSticky: Bool { permissions & FileMode.sticky != 0 }

    // MARK: Writing

    /// `755`, or `4755` when a special bit is set.
    var octal: String {
        let digits = String(permissions, radix: 8)
        let width = permissions >= 0o1000 ? 4 : 3
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }

    /// The mode as `stat -c %f` would have it in octal: the type bits too, `100644`. Nil when the kind is not known.
    var fullOctal: String? {
        guard let kind else { return nil }
        let digits = String(kind.typeBits | UInt32(permissions), radix: 8)
        return String(repeating: "0", count: max(0, 6 - digits.count)) + digits
    }

    /// `-rwxr-xr-x`, as `ls -l` writes it: `s` and `t` stand in for `x` when a special bit is set, `S` and `T`
    /// when the special bit is set without the `x` under it.
    var lsString: String {
        var text = String(kind?.letter ?? "-")
        for who in Who.allCases {
            text.append(has(who, FileMode.read) ? "r" : "-")
            text.append(has(who, FileMode.write) ? "w" : "-")
            let x = has(who, FileMode.execute)
            let special: Bool
            let mark: Character
            switch who {
            case .user: special = isSetUID; mark = "s"
            case .group: special = isSetGID; mark = "s"
            case .other: special = isSticky; mark = "t"
            }
            if special {
                text.append(x ? mark : Character(mark.uppercased()))
            } else {
                text.append(x ? "x" : "-")
            }
        }
        return text
    }

    /// `u=rwx,g=rx,o=rx`: the same mode as `chmod` clauses, which set it whatever the file had before.
    var symbolic: String {
        Who.allCases.map { who -> String in
            var letters = ""
            if has(who, FileMode.read) { letters += "r" }
            if has(who, FileMode.write) { letters += "w" }
            if has(who, FileMode.execute) { letters += "x" }
            if who == .user && isSetUID || who == .group && isSetGID { letters += "s" }
            if who == .other && isSticky { letters += "t" }
            return String(who.letter) + "=" + letters
        }.joined(separator: ",")
    }

    /// What each special bit means for this kind of file, one sentence a bit; empty when none is set.
    var specialNotes: [String] {
        var notes: [String] = []
        let isDirectory = kind == .directory
        if isSetUID {
            notes.append(isDirectory ? "Set-user-ID on a directory: most systems ignore it."
                : "Set-user-ID: the program runs as the file's owner, whoever starts it.")
            if !has(.user, FileMode.execute) { notes.append("The owner cannot run it, so set-user-ID does nothing (ls shows S).") }
        }
        if isSetGID {
            notes.append(isDirectory ? "Set-group-ID on a directory: files made in it take the directory's group."
                : "Set-group-ID: the program runs with the file's group.")
        }
        if isSticky {
            notes.append(isDirectory ? "Sticky on a directory: only a file's owner can delete or rename it, as in /tmp."
                : "Sticky on a file: modern systems ignore it.")
        }
        return notes
    }

    // MARK: Reading

    /// A mode in octal (`644`, `0o4755`, `100644`) or as `ls -l` shows it (`-rw-r--r--`, `drwxrwxrwt`, or the nine
    /// letters alone). `ls` on macOS adds `@` or `+` for extended attributes and ACLs; they are allowed and dropped.
    static func parse(_ input: String) -> Result<FileMode, ByteFormatProblem> {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .failure(ByteFormatProblem(message: "Type a mode: 755, or -rwxr-xr-x.")) }
        if text.hasPrefix("0o") || text.hasPrefix("0O") { text.removeFirst(2) }
        if text.allSatisfy({ $0.isASCII && $0.isNumber }) {
            guard text.allSatisfy({ $0 != "8" && $0 != "9" }) else {
                return .failure(ByteFormatProblem(message: "An octal mode has only the digits 0 to 7."))
            }
            guard let value = UInt32(text, radix: 8), value <= 0o177777 else {
                return .failure(ByteFormatProblem(message: "That is more than a mode holds: 7777, or 177777 with the file type."))
            }
            if value > 0o7777 {
                guard let kind = Kind(typeBits: value) else {
                    return .failure(ByteFormatProblem(message: "The digits above the last four name no kind of file."))
                }
                return .success(FileMode(permissions: UInt16(value & 0o7777), kind: kind))
            }
            return .success(FileMode(permissions: UInt16(value)))
        }
        if text.last == "@" || text.last == "+" || text.last == "." { text.removeLast() }
        let letters = Array(text)
        guard letters.count == 9 || letters.count == 10 else {
            return .failure(ByteFormatProblem(message: "Not a mode: give octal digits (755) or the ten letters ls shows (-rwxr-xr-x)."))
        }
        var kind: Kind?
        var rest = letters[...]
        if letters.count == 10 {
            guard let found = Kind(letter: letters[0]) else {
                return .failure(ByteFormatProblem(message: "“\(letters[0])” is not a kind of file ls shows: - d l p s b c."))
            }
            kind = found
            rest = letters[1...]
        }
        var permissions: UInt16 = 0
        for (index, letter) in rest.enumerated() {
            let who = Who.allCases[index / 3]
            let place = index % 3
            let expected: Character = ["r", "w", "x"][place]
            if letter == "-" { continue }
            if letter == expected {
                permissions |= (place == 0 ? FileMode.read : place == 1 ? FileMode.write : FileMode.execute) << who.shift
                continue
            }
            guard place == 2 else {
                return .failure(ByteFormatProblem(message: "“\(letter)” cannot stand where ls puts \(expected) or -."))
            }
            let special: UInt16
            switch (who, letter) {
            case (.user, "s"), (.user, "S"): special = FileMode.setUID
            case (.group, "s"), (.group, "S"): special = FileMode.setGID
            case (.other, "t"), (.other, "T"): special = FileMode.sticky
            default:
                let place = who == .user ? "the owner’s" : who == .group ? "the group’s" : "others’"
                return .failure(ByteFormatProblem(message: "“\(letter)” cannot stand in \(place) execute place."))
            }
            permissions |= special
            if letter == "s" || letter == "t" { permissions |= FileMode.execute << who.shift }
        }
        return .success(FileMode(permissions: permissions, kind: kind))
    }

    // MARK: Changing

    /// The mode after `chmod` with `change`: octal digits, which set the whole mode, or symbolic clauses such as
    /// `u+x`, `go-w`, `a=r` and `g=u`, as POSIX describes them. With no `u`, `g`, `o` or `a` in a clause, `chmod`
    /// does not add or remove the bits `umask` clears, and so does this; `=` with no class still clears them.
    func applying(_ change: String, umask: UInt16 = 0o022) -> Result<FileMode, ByteFormatProblem> {
        let text = change.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .success(self) }
        if text.allSatisfy({ $0.isASCII && $0.isNumber }) {
            guard text.count <= 4, text.allSatisfy({ $0 != "8" && $0 != "9" }), let value = UInt16(text, radix: 8) else {
                return .failure(ByteFormatProblem(message: "A number for chmod is up to four octal digits: 755, 4755."))
            }
            return .success(FileMode(permissions: value, kind: kind))
        }
        var mode = permissions
        for clause in text.split(separator: ",", omittingEmptySubsequences: false) {
            let letters = Array(clause)
            var index = 0
            var who: Set<Who> = []
            var whoGiven = false
            while index < letters.count, "ugoa".contains(letters[index]) {
                whoGiven = true
                switch letters[index] {
                case "u": who.insert(.user)
                case "g": who.insert(.group)
                case "o": who.insert(.other)
                default: who.formUnion(Who.allCases)
                }
                index += 1
            }
            if !whoGiven { who = Set(Who.allCases) }
            guard index < letters.count else {
                return .failure(ByteFormatProblem(message: "“\(clause)” needs +, - or = and what to change: u+x."))
            }
            while index < letters.count {
                let op = letters[index]
                guard op == "+" || op == "-" || op == "=" else {
                    return .failure(ByteFormatProblem(message: "“\(letters[index])” in “\(clause)”: expected +, - or =."))
                }
                index += 1
                // Bits named after the operator, spread over each class named before it.
                var add: UInt16 = 0
                let before = mode
                if index < letters.count, "ugo".contains(letters[index]) {
                    let source: Who = letters[index] == "u" ? .user : letters[index] == "g" ? .group : .other
                    let copied = (before >> source.shift) & 7
                    for target in who { add |= copied << target.shift }
                    index += 1
                } else {
                    while index < letters.count, "rwxXst".contains(letters[index]) {
                        let letter = letters[index]
                        for target in who {
                            switch letter {
                            case "r": add |= FileMode.read << target.shift
                            case "w": add |= FileMode.write << target.shift
                            case "x": add |= FileMode.execute << target.shift
                            case "X":
                                if kind == .directory || before & 0o111 != 0 { add |= FileMode.execute << target.shift }
                            case "s":
                                if target == .user { add |= FileMode.setUID }
                                if target == .group { add |= FileMode.setGID }
                            default:
                                if target == .other { add |= FileMode.sticky }
                            }
                        }
                        index += 1
                    }
                }
                if !whoGiven { add &= ~(umask & 0o777) }
                switch op {
                case "+": mode |= add
                case "-": mode &= ~add
                default:
                    var cleared: UInt16 = 0
                    for target in who {
                        cleared |= 7 << target.shift
                        if target == .user { cleared |= FileMode.setUID }
                        if target == .group { cleared |= FileMode.setGID }
                        if target == .other { cleared |= FileMode.sticky }
                    }
                    // `=` with no class clears every class, and sets only what umask lets through.
                    mode = (mode & ~cleared) | add
                }
            }
        }
        return .success(FileMode(permissions: mode, kind: kind))
    }

    /// What `umask` leaves of a new file's 666 and a new directory's 777, or nil when it is not up to four octal digits.
    static func created(umask text: String) -> (umask: UInt16, file: FileMode, directory: FileMode)? {
        var digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if digits.hasPrefix("0o") { digits.removeFirst(2) }
        guard !digits.isEmpty, digits.count <= 4, digits.allSatisfy({ ("0"..."7").contains($0) }), let mask = UInt16(digits, radix: 8) else { return nil }
        return (mask & 0o777, FileMode(permissions: 0o666 & ~mask, kind: .regular), FileMode(permissions: 0o777 & ~mask, kind: .directory))
    }
}
