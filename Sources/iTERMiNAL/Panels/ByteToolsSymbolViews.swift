import SwiftUI

// MARK: - Symbol demangler

struct DemangleToolView: View {
    @ObservedObject var model: ByteToolsModel
    let ui: BTStyle

    private let tool = ByteTool.demangle

    var body: some View {
        let input = model.value(tool, "input")
        let verbose = model.value(tool, "verbose") != "0"
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let isOneName = !trimmed.isEmpty && !trimmed.contains(where: { $0.isWhitespace })
        VStack(alignment: .leading, spacing: 12) {
            BTCard(ui: ui) {
                BTInput(ui: ui, title: "A mangled name, or text with them in: a backtrace, the output of nm", text: model.binding(tool, "input"),
                        placeholder: "_ZNSt6vectorIiSaIiEE9push_backERKi", lines: 4)
                BTChoice(ui: ui, title: "Show", selection: model.binding(tool, "verbose"),
                         options: [("1", "All, as c++filt does"), ("0", "Without hashes")])
            }
            if trimmed.isEmpty {
                EmptyView()
            } else if isOneName {
                single(trimmed, verbose: verbose)
            } else {
                many(input, verbose: verbose)
            }
        }
    }

    @ViewBuilder
    private func single(_ symbol: String, verbose: Bool) -> some View {
        if let demangled = Demangler.demangle(symbol, verbose: verbose) {
            BTCard(ui: ui, title: "Name") {
                HStack {
                    BTBadge(text: demangled.scheme.title.uppercased(), color: ui.accent)
                    Spacer()
                }
                BTValueRow(ui: ui, label: "Demangled", value: demangled.text, tint: ui.accent)
            }
            HStack {
                BTSendMenu(ui: ui, from: tool, bytes: Array(demangled.text.utf8), model: model)
                Spacer()
            }
        } else {
            BTCard(ui: ui) {
                BTNote(ui: ui, text: Self.unreadNote(symbol))
            }
        }
    }

    private func many(_ text: String, verbose: Bool) -> some View {
        let result = Demangler.demangleAll(in: text, verbose: verbose)
        return VStack(alignment: .leading, spacing: 12) {
            BTCard(ui: ui, title: result.count == 1 ? "1 name read" : "\(result.count) names read") {
                BTValueRow(ui: ui, label: "Text", value: result.text, tint: ui.accent)
                if result.count == 0 {
                    BTNote(ui: ui, text: "No word here is a C++ or Rust name this can read. A mangled name starts with _Z or _R.")
                }
            }
            HStack {
                BTSendMenu(ui: ui, from: tool, bytes: Array(result.text.utf8), model: model)
                Spacer()
            }
        }
    }

    /// Why a word was not read, naming the manglings people most often mistake for these.
    static func unreadNote(_ symbol: String) -> String {
        if symbol.hasPrefix("?") {
            return "This looks like a Microsoft Visual C++ name (they start with ?). Only the Itanium C++ and Rust manglings are read here."
        }
        if symbol.hasPrefix("$s") || symbol.hasPrefix("_$s") || symbol.hasPrefix("$S") || symbol.hasPrefix("_T0") {
            return "This looks like a Swift name. Only the Itanium C++ and Rust manglings are read here; swift demangle reads Swift's."
        }
        if symbol.hasPrefix("_Z") || symbol.hasPrefix("__Z") || symbol.hasPrefix("_R") || symbol.hasPrefix("__R") {
            return "This starts like a mangled name but could not be read: it may be cut short, or use a part of the mangling not read here (an expression in a template argument, decltype)."
        }
        return "Not a mangled name. C++ names start with _Z (__Z on macOS) and Rust's with _R or _ZN."
    }
}

// MARK: - File permissions

struct FileModeToolView: View {
    @ObservedObject var model: ByteToolsModel
    let ui: BTStyle

    private let tool = ByteTool.fileMode

    var body: some View {
        let input = model.value(tool, "input")
        VStack(alignment: .leading, spacing: 12) {
            BTCard(ui: ui) {
                BTInput(ui: ui, title: "Mode: octal, or as ls -l shows it", text: model.binding(tool, "input"), placeholder: "755  or  -rwxr-xr-x")
            }
            switch FileMode.parse(input) {
            case .failure(let problem):
                BTCard(ui: ui) { BTNote(ui: ui, text: problem.message) }
            case .success(let mode):
                permissionsCard(mode)
                valuesCard(mode)
                changeCard(mode)
            }
            umaskCard()
        }
    }

    // MARK: Who may do what

    private func permissionsCard(_ mode: FileMode) -> some View {
        BTCard(ui: ui, title: "Who may do what") {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("").frame(width: 64, alignment: .leading)
                    ForEach(["Read", "Write", "Execute"], id: \.self) { title in
                        BTLabel(ui: ui, text: title).frame(width: 64)
                    }
                    BTLabel(ui: ui, text: "Octal").frame(width: 40)
                }
                ForEach(FileMode.Who.allCases, id: \.rawValue) { who in
                    HStack(spacing: 6) {
                        Text(who.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(ui.primary)
                            .frame(width: 64, alignment: .leading)
                        ForEach(0..<3, id: \.self) { place in
                            let bit: UInt16 = 4 >> UInt16(place)
                            cell(["r", "w", "x"][place], isOn: mode.has(who, bit)) {
                                toggle(mode, bit << who.shift)
                            }
                        }
                        Text(String(mode.bits(who)))
                            .font(ui.mono)
                            .foregroundStyle(ui.secondary)
                            .frame(width: 40)
                    }
                }
                HStack(spacing: 6) {
                    Text("Special")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ui.primary)
                        .frame(width: 64, alignment: .leading)
                    cell("setuid", isOn: mode.isSetUID) { toggle(mode, FileMode.setUID) }
                    cell("setgid", isOn: mode.isSetGID) { toggle(mode, FileMode.setGID) }
                    cell("sticky", isOn: mode.isSticky) { toggle(mode, FileMode.sticky) }
                    Text(String(mode.permissions >> 9))
                        .font(ui.mono)
                        .foregroundStyle(ui.secondary)
                        .frame(width: 40)
                }
            }
            ForEach(mode.specialNotes, id: \.self) { note in
                BTNote(ui: ui, text: note)
            }
        }
    }

    private func cell(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(isOn ? title : "–")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(isOn ? Color.white : ui.secondary)
                .frame(width: 64, height: 26)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isOn ? ui.accent : ui.theme.surfaceHover))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(isOn ? "on" : "off")")
    }

    /// The mode with `bit` flipped, written back the way the person wrote it: octal stays octal, ls letters stay letters.
    private func toggle(_ mode: FileMode, _ bit: UInt16) {
        let changed = FileMode(permissions: mode.permissions ^ bit, kind: mode.kind)
        model.set(tool, "input", to: written(changed, like: model.value(tool, "input")))
    }

    private func written(_ mode: FileMode, like input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.first, first.isNumber {
            return trimmed.count >= 5 ? (mode.fullOctal ?? mode.octal) : mode.octal
        }
        return mode.kind == nil ? String(mode.lsString.dropFirst()) : mode.lsString
    }

    // MARK: The same mode, written each way

    private func valuesCard(_ mode: FileMode) -> some View {
        BTCard(ui: ui, title: "Written") {
            BTValueRow(ui: ui, label: "Octal", value: mode.octal, tint: ui.accent)
            if let full = mode.fullOctal {
                BTValueRow(ui: ui, label: "With file type (stat)", value: full)
            }
            BTValueRow(ui: ui, label: "ls -l", value: mode.lsString)
            BTValueRow(ui: ui, label: "Symbolic", value: mode.symbolic)
            BTValueRow(ui: ui, label: "Command", value: "chmod \(mode.octal) file")
            if let kind = mode.kind {
                BTValueRow(ui: ui, label: "File type", value: kind.title)
            }
        }
    }

    // MARK: chmod

    private func changeCard(_ mode: FileMode) -> some View {
        let change = model.value(tool, "change")
        let mask = FileMode.created(umask: model.value(tool, "umask"))?.umask ?? 0o022
        return BTCard(ui: ui, title: "Change it") {
            BTInput(ui: ui, title: "chmod with (u+x, go-w, a=r, g=u, or octal)", text: model.binding(tool, "change"), placeholder: "g+w,o-rx")
            if !change.trimmingCharacters(in: .whitespaces).isEmpty {
                switch mode.applying(change, umask: mask) {
                case .failure(let problem):
                    BTNote(ui: ui, text: problem.message)
                case .success(let after):
                    BTValueRow(ui: ui, label: "After", value: after.octal + "   " + after.lsString, tint: ui.accent,
                               onUse: { model.set(tool, "input", to: written(after, like: model.value(tool, "input"))) })
                    if !change.contains(where: { "ugoa".contains($0) }), !change.allSatisfy({ $0.isNumber }) {
                        BTNote(ui: ui, text: "With no u, g, o or a, chmod does not add or remove the bits the umask below clears.")
                    }
                }
            }
        }
    }

    // MARK: umask

    private func umaskCard() -> some View {
        BTCard(ui: ui, title: "New files") {
            BTInput(ui: ui, title: "umask", text: model.binding(tool, "umask"), placeholder: "022")
            if let created = FileMode.created(umask: model.value(tool, "umask")) {
                BTValueRow(ui: ui, label: "A new file", value: created.file.octal + "   " + created.file.lsString)
                BTValueRow(ui: ui, label: "A new directory", value: created.directory.octal + "   " + created.directory.lsString)
                BTNote(ui: ui, text: "Programs ask for 666 for a file and 777 for a directory; the umask takes bits away. Most programs make files that cannot be run, whatever the umask.")
            } else {
                BTNote(ui: ui, text: "A umask is up to four octal digits: 022, 077, 0002.")
            }
        }
    }
}
