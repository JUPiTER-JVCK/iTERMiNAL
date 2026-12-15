import Foundation
import XCTest
@testable import iTERMiNAL

/// Phase 1 (display naming): the workspace is shown as "Web Studio" everywhere,
/// while every identity a saved layout, preference, shortcut override or API
/// client depends on stays what it was (V01, V06, V49).
@MainActor
final class WebStudioNamingTests: XCTestCase {

    // V01, V06: one title, derived everywhere; the raw identity is untouched.
    func testTitleIsWebStudioAndRawIdentityIsUnchanged() {
        XCTAssertEqual(RailItem.http.title, "Web Studio")
        XCTAssertEqual(SidePanel.http.title, "Web Studio")
        XCTAssertEqual(SettingsSection.http.title, "Web Studio")
        XCTAssertEqual(ShortcutSection.http.title, "Web Studio")

        XCTAssertEqual(RailItem.http.rawValue, "http")
        XCTAssertEqual(SidePanel.http.rawValue, "http")
        XCTAssertEqual(RailItem(rawValue: "http"), .http)
        XCTAssertEqual(SidePanel(rawValue: "http"), .http)
        XCTAssertEqual(HTTPPaneMode.allCases.map(\.rawValue), ["request", "explore", "lookup"])
    }

    // V01: a layout saved before the rename restores the same panel, now titled
    // Web Studio.
    func testLegacyLayoutRestoresUnderTheNewTitle() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "ws-legacy-state-v1", withExtension: "json"))
        let state = try JSONDecoder().decode(AppStateSnapshot.self, from: Data(contentsOf: url))
        let front = try XCTUnwrap(state.panels?.frontPanel)
        XCTAssertEqual(front, "http")
        XCTAssertEqual(SidePanel(rawValue: front)?.title, "Web Studio")
    }

    // V06: shortcut IDs and default chords are what overrides are keyed on.
    func testShortcutIDsAndChordsAreUnchanged() throws {
        let byID = Dictionary(uniqueKeysWithValues: ShortcutCatalog.all.map { ($0.id, $0) })
        let panel = try XCTUnwrap(byID["panel.http"])
        XCTAssertEqual(panel.chords, [ShortcutChord("r", [.option, .command])])
        XCTAssertEqual(panel.title, "Web Studio panel")
        XCTAssertEqual(try XCTUnwrap(byID["http.send"]).chords, [ShortcutChord(.return, .command)])
        XCTAssertEqual(try XCTUnwrap(byID["http.save"]).chords, [ShortcutChord("s", .command)])
        XCTAssertEqual(try XCTUnwrap(byID["http.history"]).chords, [ShortcutChord(.return)])
        for id in ["http.send", "http.save", "http.history"] {
            XCTAssertEqual(byID[id]?.section, .http, id)
        }
    }

    // V06: the palette's own search finds both Web Studio actions by the new
    // name and by the old ones, with their IDs unchanged.
    func testPaletteFindsWebStudioByOldAndNewNames() {
        let store = WorkspaceStore.shared   // building an action runs nothing
        let actions = [CommandPaletteView.splitWebStudio(store), CommandPaletteView.toggleWebStudio(store)]
        XCTAssertEqual(actions.map(\.id), ["split.http", "panel.http"])
        XCTAssertEqual(actions.map(\.title), ["Split with Web Studio", "Toggle Web Studio Panel"])

        for query in ["http", "HTTP Client", "Network Inspector", "Web Studio"] {
            for action in actions {
                XCTAssertTrue(CommandPaletteView.finds(action, query: query), "\"\(query)\" should find \(action.id)")
            }
        }
    }

    // V06 (§5.3 row 1): a customized panel.http shortcut still applies after the
    // rename. split.http has no shortcut of its own to customize (N/A).
    func testSavedOverrideStillApplies() throws {
        let custom = ShortcutChord("r", [.option, .command, .shift])
        let saved = ["panel.http": try XCTUnwrap(custom.overrideValue)]
        XCTAssertEqual(ShortcutCatalog.resolvedChord(for: "panel.http", overrides: saved), custom)
        XCTAssertEqual(ShortcutCatalog.resolvedChord(for: "panel.http", overrides: [:]), ShortcutChord("r", [.option, .command]))
        XCTAssertFalse(ShortcutCatalog.editableMenuIDs.contains("split.http"))
    }

    // Old names still find the Settings page (spec §5 1.3); other pages are not
    // pulled in by them.
    func testSettingsSearchFindsWebStudioByOldNames() {
        for query in ["Web Studio", "HTTP Client", "http", "Network Inspector", "REST"] {
            XCTAssertTrue(SettingsSection.http.matches(query), query)
        }
        XCTAssertFalse(SettingsSection.http.matches("Keychain"))
        XCTAssertEqual(SettingsSection.allCases.filter { $0.matches("HTTP Client") }, [.http])
    }

    // Only names of pages already here: Endpoint and IP / CIDR joined in Phase 3,
    // when Network's pages moved; Explore and Cache join with theirs.
    func testAliasesAreOnlyPagesAlreadyHere() {
        XCTAssertEqual(CommandPaletteView.webStudioAliases,
                       ["HTTP Client", "REST Client", "Network Inspector", "Endpoint", "IP / CIDR"])
    }
}
