import SwiftUI
import AppKit

struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: $settings.launchAtLogin)
                Toggle("Restore spaces on launch", isOn: $settings.restoreSession)
                Text("When off, the next launch uses temporary spaces and keeps your saved layout and history.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Menu bar") {
                Toggle("Show in menu bar", isOn: $settings.showMenuBarItem)
                Toggle("Keep running with no window", isOn: $settings.menuBarKeepsRunning)
                    .disabled(!settings.showMenuBarItem)
                Text("The menu bar item lists what needs attention, what is running, your tunnels and saved hosts. With the second switch on, closing the window also hides the Dock icon; shells and tunnels go on running until you quit from the menu bar item.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Shell") {
                Picker("Shell", selection: $settings.shellPath) {
                    Text("Automatic (login shell)").tag("")
                    Text("zsh").tag("/bin/zsh")
                    Text("bash").tag("/bin/bash")
                    Text("fish (Homebrew)").tag("/opt/homebrew/bin/fish")
                }
                Toggle("Run as login shell", isOn: $settings.loginShell)
                HStack {
                    TextField("Default directory", text: $settings.defaultDirectory, prompt: Text("~"))
                    Button("Choose…") { chooseDirectory() }
                }
                Text("Shell changes apply to new terminals.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ProfilesSection()
            Section("Editor") {
                Picker("Editor", selection: $settings.editorChoiceTag) {
                    ForEach(EditorChoice.allCases) { choice in
                        Text(choice.label).tag(choice.rawValue)
                    }
                }
                if settings.editorChoice == .custom {
                    TextField("Command", text: $settings.editorCustomCommand, prompt: Text("code -w"))
                }
                Text(editorNote)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    /// What "Edit in Terminal" in the file browser will run, found the way it
    /// will be found: so a missing editor is known here, not on the first try.
    private var editorNote: String {
        let choice = settings.editorChoice
        if choice == .custom {
            return "Runs in a new terminal tab beside the file, with the file's path added at the end of the command."
        }
        for name in choice.candidates {
            if let path = SessionLaunch.resolveExecutable(name) {
                return "Edit in Terminal (right-click a file in the file browser) opens it with \(path), in a new terminal tab."
            }
        }
        let how = choice.installHint.map { " Install it with \($0)." } ?? ""
        return "\(choice.label) isn't installed on this Mac.\(how)"
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.defaultDirectory = url.path
        }
    }
}

struct AppearanceSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    /// The Custom tint as a `Color` for the picker, stored as "#RRGGBB".
    private var customTint: Binding<Color> {
        Binding(
            get: { Color(hex: settings.frameCustomValue) },
            set: { color in
                guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                func byte(_ component: CGFloat) -> UInt32 {
                    UInt32((min(max(component, 0), 1) * 255).rounded())
                }
                let hex = (byte(rgb.redComponent) << 16)
                    | (byte(rgb.greenComponent) << 8)
                    | byte(rgb.blueComponent)
                settings.frameCustomHex = FrameStyle.hexString(hex)
            }
        )
    }

    var body: some View {
        Form {
            Section("Theme") {
                PillSegmentedPicker(
                    title: "Appearance",
                    selection: $settings.theme,
                    values: AppSettings.ThemeChoice.allCases,
                    label: { $0.label }
                )
                AppThemePicker()
                Text("A theme sets the colours of the window, its panels and its menus, in light and in dark; Appearance still decides which of the two you see. A terminal set to Match app theme takes the theme's own colour scheme.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Spaces density") {
                Picker("Density", selection: $settings.interfaceDensity) {
                    ForEach(InterfaceDensity.allCases, id: \.self) { density in
                        Text(density.title).tag(density)
                    }
                }
                Text("Changes the rows and buttons of the Spaces sidebar only. Terminal padding and the workspace frame have settings of their own.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Accent") {
                HStack(spacing: 10) {
                    ForEach(Accents.all) { option in
                        Button {
                            settings.accentID = option.id
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 22, height: 22)
                                if settings.accentID == option.id {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help(option.name)
                    }
                }
                .padding(.vertical, 2)
                CustomAccentRow()
            }
            Section("Window") {
                HStack {
                    Text("Terminal opacity")
                    Slider(value: $settings.backgroundOpacity, in: BackgroundOpacity.range)
                    Text(BackgroundOpacity.percentText(settings.backgroundOpacity))
                        .monospacedDigit()
                        .frame(width: 42, alignment: .trailing)
                }
                Text("Lets the desktop show through a terminal's background, softly blurred. Text and the cursor stay solid. btop and superfile keep a solid background.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("Workspace frame") {
                FramePreview()

                Toggle("Translucent frame", isOn: $settings.sidebarTranslucent)
                Text("Off by default, matching the flat chrome of the app this one is modelled on. On, the top bar, the icon rail and the spaces panel pick up the desktop behind them the way most macOS apps do.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Tint", selection: $settings.frameTintSource) {
                    ForEach(FrameTintSource.allCases) { source in
                        Text(source.label).tag(source)
                    }
                }
                if settings.frameTintSource == .custom {
                    ColorPicker("Color", selection: customTint, supportsOpacity: false)
                }
                if settings.frameTintSource != .none {
                    HStack {
                        Text("Strength")
                        Slider(value: $settings.frameTintStrength, in: FrameStyle.strengthRange)
                        Text("\(Int((settings.frameTintStrength * 100).rounded()))%")
                            .monospacedDigit()
                            .frame(width: 42, alignment: .trailing)
                    }
                }
                Text("Mixes the color into the theme's own, rather than replacing it, so the icons and text on the bars stay readable in light and dark.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack {
                    Text("Corner radius")
                    Slider(value: $settings.frameCornerRadius, in: FrameStyle.radiusRange, step: 1)
                    Text("\(Int(settings.frameCornerRadius)) pt")
                        .monospacedDigit()
                        .frame(width: 42, alignment: .trailing)
                }
                HStack {
                    Text("Edge thickness")
                    Slider(value: $settings.frameGap, in: FrameStyle.gapRange, step: 1)
                    Text("\(Int(settings.frameGap)) pt")
                        .monospacedDigit()
                        .frame(width: 42, alignment: .trailing)
                }
                Toggle("Outline around the content", isOn: $settings.frameShowsBorder)

                Button("Reset Frame") { settings.resetFrame() }
            }

            Section("Interface font") {
                PillSegmentedPicker(
                    title: "Typeface",
                    selection: $settings.uiFontDesign,
                    values: FrameFontDesign.allCases,
                    label: { $0.label }
                )
                Text("The bars, panels, menus and settings. The terminal has its own font under Terminal.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            EffectsSection()
            Section("Status") {
                Toggle("Status bar", isOn: $settings.showStatusBar)
                Text("A line at the bottom left of the window about the focused terminal: who and where you are, the current directory, the git branch, and whether the last command failed.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("Quick reference", isOn: $settings.showQuickReference)
                Text("A line above it with the keys for what is in front of the focused terminal — Vim, Helix, nano, man, less, tmux, top, Python, psql, fzf, lazygit and others — or the shell's own keys at a prompt, and the flags of a command as you type it. Click a key to type it; a return at the end is left for you to press. Click the program's name, at the end of the line, or press ⌥⌘/ for the rest. On this Mac the app asks the system which program it is; over ssh it goes by what you typed.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("Shell keys at a prompt", isOn: $settings.showQuickReferenceShellKeys)
                    .disabled(!settings.showQuickReference)
                Text("⌃R, ⌃A, ⌃E and the rest while the shell is waiting for a command. Off leaves the line empty there; it stays, so the terminal keeps its size.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("App monitor", isOn: $settings.showAppMetrics)
                Text("Live CPU and memory for iTERMiNAL, in the sidebar footer or, when that panel is closed or floating, in the strip along the bottom of the window. Off stops the sampling as well as hiding the figures.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("System monitor", isOn: $settings.showSystemMetrics)
                Text("Live CPU, memory, GPU and network for this Mac, in a strip along the bottom right of the window. Hover the numbers for detail. Off stops the sampling as well as hiding the strip.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("Connect to a host button", isOn: $settings.showConnectButton)
                Text("The globe at the bottom right of the window that opens the Connect list: saved hosts, screen sharing and machines on this network. Saved hosts can still be connected to from the command palette.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("Composer button", isOn: $settings.showComposerButton)
                Text("The button beside it that shows and hides the composer. This only hides the button: Settings → Composer still turns the composer on and off, and ⇧⌘R brings it back.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Toggle("Show listening ports", isOn: $settings.showRemotePorts)
                Text("Adds a Listening ports button at the bottom right of the window, beside the globe when that is shown. It lists the TCP ports the focused terminal's machine is listening on — this Mac, or a saved host — with what is known of each — the service it usually is, who owns it, since when, who is connected and who can reach it. Choosing one does what fits it: a web page opens in the browser panel (through a forward to this Mac, for a host), ssh opens a terminal tab, VNC and RDP open the system's client, and anything else is forwarded and its address copied. Off by default: nothing is scanned until you open the list, and it rescans every few seconds only while it stays open. A host that wants a password works once you have signed in to it in a tab (Connections → Authentication shares that sign-in; turning this on shares it too).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// A miniature of the window's frame — the bar, the rail, the content card —
/// drawn from the same settings the real one is, so a change shows here as it
/// is made. At actual size rather than scaled down, so what the radius and
/// thickness sliders say is what they do.
private struct FramePreview: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        let card = RoundedRectangle(cornerRadius: settings.frameCornerRadius, style: .continuous)
        ZStack(alignment: .topLeading) {
            settings.frameColor(for: colorScheme)

            VStack(spacing: 0) {
                // The top bar: a button, a title.
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(theme.textSecondary.opacity(0.5))
                        .frame(width: 12, height: 12)
                    Capsule()
                        .fill(theme.textSecondary.opacity(0.35))
                        .frame(width: 56, height: 6)
                    Spacer()
                }
                .padding(.leading, 12)
                .frame(height: 26)

                HStack(spacing: 0) {
                    // The rail: a few icons.
                    VStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(theme.textSecondary.opacity(0.45))
                                .frame(width: 14, height: 14)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 2)
                    .frame(width: 34)

                    card
                        .fill(theme.background)
                        .overlay {
                            if settings.frameShowsBorder {
                                card.strokeBorder(theme.surfaceBorder)
                            }
                        }
                        .padding(.trailing, settings.frameGap)
                        .padding(.bottom, settings.frameGap)
                }
            }
        }
        .frame(height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.surfaceBorder))
        .accessibilityHidden(true)
    }
}

/// Settings → Appearance → Theme: one small window per app theme, drawn in its
/// own colours for the appearance showing now, so the choice is made by
/// looking rather than by name.
struct AppThemePicker: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

    private let columns = [GridItem(.adaptive(minimum: 112, maximum: 160), spacing: 12)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(AppThemes.all) { theme in
                AppThemeSwatch(
                    theme: theme,
                    dark: colorScheme == .dark,
                    accent: settings.accentColor,
                    isSelected: settings.appThemeID == theme.id
                ) {
                    settings.appThemeID = theme.id
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AppThemeSwatch: View {
    let theme: AppThemeDefinition
    let dark: Bool
    let accent: Color
    let isSelected: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        let palette = theme.palette(dark: dark)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                preview(palette)
                    .frame(height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isSelected ? accent : Color.primary.opacity(hovering ? 0.25 : 0.12),
                                          lineWidth: isSelected ? 2 : 1)
                    )
                HStack(spacing: 4) {
                    Text(theme.name)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                        .lineLimit(1)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(accent)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(theme.summary)
        .accessibilityLabel("\(theme.name) theme")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A rail, a card with two lines of text, and a dot of the accent: enough
    /// to tell the themes apart at a glance.
    private func preview(_ palette: AppThemePalette) -> some View {
        HStack(spacing: 0) {
            VStack(spacing: 5) {
                ForEach(0..<3) { _ in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(p3: palette.textSecondary).opacity(0.55))
                        .frame(width: 8, height: 8)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            .frame(width: 20)
            .frame(maxHeight: .infinity)
            .background(Color(p3: palette.sidebar))

            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(p3: palette.textPrimary))
                    .frame(width: 44, height: 5)
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(p3: palette.textSecondary))
                    .frame(width: 30, height: 4)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Circle().fill(accent).frame(width: 7, height: 7)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(p3: palette.textSecondary).opacity(0.7))
                        .frame(width: 24, height: 4)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(p3: palette.surface))
                    .padding(5)
            )
            .background(Color(p3: palette.background))
        }
    }
}
