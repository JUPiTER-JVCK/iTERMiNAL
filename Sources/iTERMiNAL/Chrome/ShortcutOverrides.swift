import AppKit
import SwiftUI

enum AppMenuShortcuts {
    /// SwiftUI can retain a native menu item's old equivalent when a binding
    /// returns to its original value. Apply the transition to mounted items as
    /// well. Defaults stay reserved while an override is active, so each
    /// previous chord identifies at most one app menu action.
    static func refresh(previous: [String: String], current: [String: String]) {
        let ids = ShortcutCatalog.editableMenuIDs.filter { previous[$0] != current[$0] }
        guard !ids.isEmpty else { return }
        let menus = NSApp?.mainMenu?.items.compactMap(\.submenu) ?? []
        let items = menus.flatMap(\.items)
        let modifierMask: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
        for id in ids {
            guard let old = ShortcutCatalog.resolvedChord(for: id, overrides: previous),
                  let new = ShortcutCatalog.resolvedChord(for: id, overrides: current),
                  let key = new.eventKey,
                  let item = items.first(where: {
                      $0.keyEquivalent.lowercased() == old.eventKey
                          && $0.keyEquivalentModifierMask.intersection(modifierMask) == old.appKitModifiers
                  }) else { continue }
            item.keyEquivalent = key
            item.keyEquivalentModifierMask = new.appKitModifiers
        }
    }
}

extension ShortcutChord {
    var eventKey: String? {
        guard case .character(let key) = key else { return nil }
        return String(key)
    }

    var appKitModifiers: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        return flags
    }

    init?(event: NSEvent) {
        guard let characters = event.characters(byApplyingModifiers: []),
              characters.count == 1, let key = characters.first,
              let ascii = key.asciiValue, (33...126).contains(ascii),
              event.modifierFlags.contains(.command) else { return nil }
        var modifiers: Modifiers = .command
        if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
        if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        self.init(key, modifiers)
    }
}

extension AppSettings {
    func menuShortcut(_ id: String) -> KeyboardShortcut? {
        guard let chord = ShortcutCatalog.resolvedChord(for: id, overrides: shortcutOverrides),
              case .character(let key) = chord.key else { return nil }
        var modifiers: EventModifiers = []
        if chord.modifiers.contains(.command) { modifiers.insert(.command) }
        if chord.modifiers.contains(.control) { modifiers.insert(.control) }
        if chord.modifiers.contains(.option) { modifiers.insert(.option) }
        if chord.modifiers.contains(.shift) { modifiers.insert(.shift) }
        return KeyboardShortcut(KeyEquivalent(key), modifiers: modifiers)
    }
}
