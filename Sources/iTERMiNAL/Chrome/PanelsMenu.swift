import SwiftUI

/// The one button at the top right of the window. It replaces the row of
/// toggles that used to sit there — each bundled tool, the dock, every panel,
/// and Settings — with a menu that lists the same things, plus a way to open a
/// panel in "full view" (across the whole content area) instead of beside the
/// terminal.
struct PanelsMenuButton: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var isOpen = false
    @State private var hovering = false

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        // Something is showing that this menu put there.
        let anythingOpen = store.rightRegionOpen || store.bottomDockOpen
        Button {
            isOpen.toggle()
        } label: {
            Image(systemName: "plus.square")
                .font(.system(size: 14))
                .foregroundStyle(anythingOpen || isOpen ? theme.textPrimary : theme.textSecondary)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isOpen ? theme.surface : theme.surface.opacity(hovering ? 0.6 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.hover, value: hovering)
        .animation(Motion.hover, value: isOpen)
        .onHover { hovering = $0 }
        .help("Panels and tools")
        .accessibilityLabel("Panels and tools")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            PanelsMenuContent(dismiss: { isOpen = false })
                .focusRingOnlyByKeyboard()
                .environmentObject(store)
                .environmentObject(settings)
        }
    }
}

private struct PanelsMenuContent: View {
    let dismiss: () -> Void

    @EnvironmentObject private var store: WorkspaceStore
    /// Which panels already have a window, so their button can say so.
    @ObservedObject private var popped = PoppedPanels.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(alignment: .leading, spacing: 2) {
            sectionLabel("Panels", theme: theme)
            ForEach(SidePanel.alphabetical) { panel in
                panelRow(panel)
            }

            FadedDivider()
                .padding(.vertical, 4)

            PanelsMenuRow(
                icon: "rectangle.bottomthird.inset.filled",
                title: "Terminal dock",
                shortcut: ShortcutCatalog.hint(for: "dock.toggle"),
                isActive: store.bottomDockOpen,
                action: {
                    store.toggleBottomDock()
                    dismiss()
                }
            )

            PanelsMenuRow(
                icon: "keyboard",
                title: "Keyboard shortcuts",
                shortcut: ShortcutCatalog.hint(for: "shortcuts.open"),
                action: {
                    dismiss()
                    // The popover is still closing as this runs.
                    store.showShortcuts(afterPresentation: true)
                }
            )

            PanelsMenuRow(
                icon: "gearshape",
                title: "Settings…",
                shortcut: "⌘,",
                action: {
                    dismiss()
                    openSettings()
                }
            )
        }
        .padding(6)
        .frame(width: 270)
    }

    private func sectionLabel(_ title: String, theme: Theme) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 2)
    }

    private func panelRow(_ panel: SidePanel) -> some View {
        PanelsMenuRow(
            icon: panel.icon,
            title: panel.title,
            isActive: store.rightRegionOpen && store.openPanels.contains(panel),
            onOwnWindow: {
                store.openPanelInOwnWindow(panel)
                dismiss()
            },
            inOwnWindow: popped.contains(panel),
            onFullView: {
                store.openPanelExpanded(panel)
                dismiss()
            },
            action: {
                store.togglePanel(panel)
                dismiss()
            }
        )
    }
}

/// One row of the menu. The title acts on click. A panel's row also carries two
/// small buttons on the right, in place of the shortcut the other rows show: the
/// first opens the panel in a window of its own, the second in full view.
private struct PanelsMenuRow: View {
    let icon: String
    let title: String
    var shortcut: String? = nil
    var isActive = false
    var onOwnWindow: (() -> Void)? = nil
    /// The panel is already in a window of its own, so the first button has
    /// nothing left to do.
    var inOwnWindow = false
    var onFullView: (() -> Void)? = nil
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 2) {
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundStyle(isActive ? theme.textPrimary : theme.textSecondary)
                        .frame(width: 18)
                    Text(title)
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textPrimary)
                    Spacer(minLength: 12)
                    if let shortcut {
                        Text(shortcut)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Both or neither: a panel's row has the pair, any other row none.
            if let onOwnWindow, let onFullView {
                PanelRowButtons(
                    title: title,
                    rowHovering: hovering,
                    inOwnWindow: inOwnWindow,
                    onOwnWindow: onOwnWindow,
                    onFullView: onFullView
                )
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isActive ? theme.surface : theme.surface.opacity(hovering ? 0.7 : 0))
        )
        .animation(Motion.hover, value: hovering)
        .onHover { hovering = $0 }
    }
}

/// The two buttons at the end of a panel's row, wherever panels are listed — the
/// panels menu and what an empty region offers: the first opens the panel in a
/// window of its own, the second in full view.
///
/// One view for both lists so the icons, the wording and the hover cannot drift
/// apart. The row they sit on is what shows its own highlight; it passes in
/// whether the pointer is over it.
struct PanelRowButtons: View {
    /// The panel's title, for the tooltips and the accessibility labels.
    let title: String
    /// The pointer is somewhere in the row these are on.
    let rowHovering: Bool
    /// The panel is already in a window of its own, so the first button has
    /// nothing left to do.
    var inOwnWindow = false
    let onOwnWindow: () -> Void
    let onFullView: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            PanelsMenuIconButton(
                symbol: "arrow.up.right.square",
                help: inOwnWindow
                    ? "\(title) is already in its own window"
                    : "Open \(title) in its own window",
                rowHovering: rowHovering,
                action: onOwnWindow
            )
            .disabled(inOwnWindow)

            PanelsMenuIconButton(
                symbol: "arrow.up.left.and.arrow.down.right",
                help: "Open \(title) in full view",
                rowHovering: rowHovering,
                action: onFullView
            )
        }
    }
}

/// A small icon button on a panel's row.
///
/// Three states, so it is clear which one a click will land on: at rest the icon
/// is muted; with the pointer anywhere in the row it lifts a little (the row's
/// own highlight is showing too); with the pointer on the button itself its
/// background dims — darker than the row's highlight, so the button reads as a
/// target within it — and the icon goes to full brightness.
private struct PanelsMenuIconButton: View {
    let symbol: String
    let help: String
    /// The pointer is somewhere in the row this button is on.
    let rowHovering: Bool
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        let pointerOn = hovering && isEnabled
        // Black at an opacity, one for dark and one for light, as the theme's
        // own translucent colours are: it darkens the row's highlight on any
        // theme's ground without being a colour of its own.
        let dimmed = Color.black.opacity(colorScheme == .dark ? 0.28 : 0.07)
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(pointerOn ? theme.textPrimary : theme.textSecondary)
                .opacity(!isEnabled ? 0.3 : pointerOn ? 1 : rowHovering ? 0.85 : 0.65)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(pointerOn ? dimmed : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.hover, value: pointerOn)
        .animation(Motion.hover, value: rowHovering)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}
