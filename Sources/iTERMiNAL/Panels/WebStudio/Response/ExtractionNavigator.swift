import SwiftUI

/// The sections of an extraction, grouped: a sidebar when there is room, a
/// single menu when there is not. Selection goes through `extraction.select(_:)`
/// only; nothing here starts work.
struct ExtractionNavigator: View {
    enum Layout { case sidebar, menu }

    @ObservedObject var extraction: PageExtractionModel
    let groups: [(group: PageExtractionModel.ExtractGroup, entries: [PageExtractionModel.Chip])]
    /// Show an "Overview" shortcut above the groups / first in the menu.
    let hasOverview: Bool
    let theme: Theme
    let layout: Layout

    @ObservedObject private var settings = AppSettings.shared
    /// An answer that arrived while something else was being read. (A crawl is
    /// in Site Explorer since Phase 7.)
    @State private var arrived: ExtractSection?

    private var entryIDs: [String] { groups.flatMap { $0.entries.map(\.id) } }

    var body: some View {
        Group {
            switch layout {
            case .sidebar: sidebar
            case .menu: menu
            }
        }
        .onChange(of: entryIDs) { old, new in
            for entry in groups.flatMap(\.entries)
            where !old.contains(entry.id) && entry.section == .ask {
                guard extraction.section != entry.section else { continue }
                arrived = entry.section
                AccessibilityNotification.Announcement("\(entry.title) is available").post()
            }
        }
        .onChange(of: extraction.section) { _, section in
            if section == arrived { arrived = nil }
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PanelMetrics.compact) {
                if hasOverview {
                    row(section: .overview, title: "Overview", count: nil)
                }
                ForEach(groups, id: \.group.id) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.group.rawValue)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .padding(.top, 4)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(entry.entries) { item in
                            row(section: item.section, title: item.title, count: item.count)
                        }
                    }
                }
            }
            .padding(.horizontal, PanelMetrics.compact)
            .padding(.vertical, PanelMetrics.compact)
        }
        .frame(width: 150)
        .frame(maxHeight: .infinity)
        .background(theme.background)
    }

    private func row(section: ExtractSection, title: String, count: Int?) -> some View {
        let selected = extraction.section == section
        return Button {
            extraction.select(section)
        } label: {
            HStack(spacing: PanelMetrics.iconGap) {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if arrived == section {
                    Circle().fill(settings.accentColor).frame(width: 6, height: 6)
                }
                Spacer(minLength: PanelMetrics.iconGap)
                if let count {
                    Text("\(count)")
                        .foregroundStyle(theme.textSecondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .font(.system(size: 11, weight: selected ? .semibold : .regular))
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: PanelMetrics.denseTarget, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6)
                .fill(selected ? settings.accentColor.opacity(0.24) : Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(PanelPressStyle())
        // The dot for a newly arrived answer is colour only; say it (review R4 F8).
        .accessibilityLabel((count.map { "\(title), \($0)" } ?? title) + (arrived == section ? ", new" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Menu

    private var currentTitle: String {
        if extraction.section == .overview { return "Overview" }
        for entry in groups.flatMap(\.entries) where entry.section == extraction.section {
            return entry.title
        }
        return extraction.section.title
    }

    private func toggle(_ section: ExtractSection, title: String) -> some View {
        Toggle(title, isOn: Binding(get: { extraction.section == section },
                                    set: { _ in extraction.select(section) }))
    }

    private var menu: some View {
        Menu {
            if hasOverview {
                toggle(.overview, title: "Overview")
            }
            ForEach(groups, id: \.group.id) { entry in
                Section(entry.group.rawValue) {
                    ForEach(entry.entries) { item in
                        toggle(item.section,
                               title: item.count.map { "\(item.title) (\($0))" } ?? item.title)
                    }
                }
            }
        } label: {
            HStack(spacing: PanelMetrics.iconGap) {
                Text(currentTitle)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                if arrived != nil {
                    Circle().fill(settings.accentColor).frame(width: 6, height: 6)
                }
            }
            .foregroundStyle(theme.textPrimary)
            .frame(minHeight: PanelMetrics.iconTarget)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .menuStyle(.button)
        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 6, fontSize: 11))
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Sections")
        .accessibilityLabel("Sections")
        .accessibilityValue(currentTitle)
    }
}
