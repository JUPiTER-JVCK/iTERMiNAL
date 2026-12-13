import SwiftUI
import AppKit

/// Settings → Backup: where state lives on this Mac, and snapshot export /
/// import for moving it to another one.
///
/// This page used to offer an iCloud mode alongside the local one. CloudKit
/// needs an Apple Developer iCloud container, which an unsigned or self-built
/// copy does not have — so the mode was visible to everyone and usable by
/// almost nobody, and the status text existed mostly to explain why it was
/// switched off. Snapshots do the same job without an account.
struct BackupSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: WorkspaceStore
    @State private var savedMessage: String?

    var body: some View {
        Form {
            Section("Where your setup lives") {
                LabeledContent("Stored on", value: LocalStateStore.displayName)
                Text(LocalStateStore.statusDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                LabeledContent("State file") {
                    Text(store.stateFileURL.path)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                HStack {
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([store.stateFileURL])
                    }
                    // Layout saves are debounced, so the file on disk can lag
                    // the window by a second. Anyone copying it by hand wants
                    // the current one.
                    Button("Save Now") {
                        LocalStateStore.flush()
                        savedMessage = store.stateSaveIssue == nil ? "Saved to disk." : nil
                    }
                }
                if let problem = store.stateSaveIssue {
                    Text(problem).foregroundStyle(.orange)
                } else if let savedMessage {
                    Text(savedMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Snapshots") {
                HStack {
                    Button("Export Spaces…") {
                        WorkspaceArchiveIO.promptExport(store: store, settings: settings)
                    }
                    Button("Import Spaces…") {
                        WorkspaceArchiveIO.promptImport(store: store, settings: settings)
                    }
                }
                Text("A snapshot carries your spaces, tabs, split layout, and preferences — but no secrets. Importing keeps a recovery copy of the previous layout, then closes its running shells and opens the imported spaces.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("What a snapshot leaves out") {
                Text("""
                Secrets never travel: the API token stays in the keychain, SSH has no passwords to carry, and machine-local paths such as the composer shell are left out so importing on another Mac cannot point the app at a shell that isn't there.

                Terminal scrollback is excluded too. Transcripts stay in their own files on this Mac at 0600, and a snapshot you hand to someone else should not contain what your shells printed. The same goes for the composer's session history.
                """)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Everything the keyboard does, from the same catalog as the Keyboard
/// Shortcuts window (Help menu, ⌘/), which adds a search box.
struct ShortcutsSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var captureID: String?
    @State private var captureMonitor: Any?
    @State private var captureError: String?

    var body: some View {
        Form {
            Section {
                Text("Select Change, then press a Command shortcut. Escape cancels. Terminal and system keys are fixed.")
                    .foregroundStyle(.secondary)
                Button("Reset All Shortcuts") {
                    endCapture()
                    captureError = nil
                    settings.shortcutOverrides = [:]
                }
                .disabled(settings.shortcutOverrides.isEmpty)
                if let captureError {
                    Text(captureError).foregroundStyle(.red)
                }
            }
            ForEach(ShortcutCatalog.groups(matching: "", overrides: settings.shortcutOverrides)) { group in
                Section(group.section.title) {
                    ForEach(group.entries) { entry in
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.title)
                                if let detail = entry.detail {
                                    Text(detail)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 12)
                            ShortcutKeys(chords: entry.chords)
                            if ShortcutCatalog.editableMenuIDs.contains(entry.id) {
                                Button(captureID == entry.id ? "Press shortcut…" : "Change…") {
                                    beginCapture(entry)
                                }
                                .accessibilityLabel("Change \(entry.title) shortcut")
                                if settings.shortcutOverrides[entry.id] != nil {
                                    Button("Reset") {
                                        endCapture()
                                        captureError = nil
                                        settings.shortcutOverrides.removeValue(forKey: entry.id)
                                    }
                                    .accessibilityLabel("Reset \(entry.title) shortcut")
                                }
                            }
                        }
                    }
                }
            }

        }
        .formStyle(.grouped)
        .onDisappear { endCapture() }
    }

    private func beginCapture(_ entry: ShortcutEntry) {
        endCapture()
        captureError = nil
        captureID = entry.id
        let window = NSApp.keyWindow
        captureMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
            guard let window, event.window === window else { return event }
            if event.keyCode == 53 {
                endCapture()
                return nil
            }
            guard let chord = ShortcutChord(event: event), let value = chord.overrideValue else {
                captureError = "Use Command with a letter, number or punctuation key."
                return nil
            }
            if let conflict = ShortcutCatalog.conflict(for: chord, id: entry.id, overrides: settings.shortcutOverrides) {
                captureError = "\(chord.display) is reserved for \(conflict)."
                return nil
            }
            if chord == ShortcutCatalog.defaultChord(for: entry.id) {
                settings.shortcutOverrides.removeValue(forKey: entry.id)
            } else {
                settings.shortcutOverrides[entry.id] = value
            }
            captureError = nil
            endCapture()
            return nil
        }
    }

    private func endCapture() {
        if let captureMonitor { NSEvent.removeMonitor(captureMonitor) }
        captureMonitor = nil
        captureID = nil
    }
}
