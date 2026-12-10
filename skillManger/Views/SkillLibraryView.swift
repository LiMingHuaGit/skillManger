//
//  SkillLibraryView.swift
//  skillManger
//
//  Created by Codex on 2026/7/14.
//

import AppKit
import SwiftUI
import OSLog

enum LibrarySection: String, CaseIterable, Identifiable {
    case library
    case plugins
    case favorites
    case blocked
    case recents
    case settings

    var id: String { rawValue }

    func title(locale: Locale) -> String {
        switch self {
        case .library: L10n.string("Library", locale: locale)
        case .plugins: L10n.string("Plugins", locale: locale)
        case .favorites: L10n.string("Favorites", locale: locale)
        case .blocked: locale.identifier.lowercased().hasPrefix("zh") ? "已屏蔽" : "Blocked"
        case .recents: L10n.string("Recents", locale: locale)
        case .settings: L10n.string("Settings", locale: locale)
        }
    }

    var systemImage: String {
        switch self {
        case .library: "books.vertical"
        case .plugins: "puzzlepiece.extension"
        case .favorites: "star"
        case .blocked: "eye.slash"
        case .recents: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }
}

struct SkillLibraryView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var store: SkillLibraryStore
    @ObservedObject var languageSettings: AppLanguageSettings
    @ObservedObject var launchAtLoginSettings: LaunchAtLoginSettings
    @ObservedObject var notchSettings: NotchWorkspaceSettings
    @State private var selectedSection: LibrarySection = .library
    @State private var selectedPluginID: PluginPackage.ID?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 190)
            Divider()

            if selectedSection == .settings {
                SettingsView(
                    store: store,
                    languageSettings: languageSettings,
                    launchAtLoginSettings: launchAtLoginSettings,
                    notchSettings: notchSettings
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Group {
                    if selectedSection == .plugins {
                        pluginList
                    } else {
                        skillList
                    }
                }
                .frame(width: 440)
                Divider()

                Group {
                    if selectedSection == .plugins {
                        PluginDetailView(store: store, package: selectedPlugin)
                    } else {
                        SkillDetailView(store: store, skill: selectedDisplayedSkill)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(SkillManagerTheme.canvas)
                .id(detailIdentity)
            }
        }
        .foregroundStyle(.white)
        .background(SkillManagerTheme.canvas)
        .preferredColorScheme(.dark)
        .tint(SkillManagerTheme.accent)
        .animation(interfaceAnimation, value: detailIdentity)
        .onChange(of: selectedSection) { _, newValue in
            let startedAt = PerformanceDiagnostics.start()
            PerformanceDiagnostics.library.info("section_change_started section=\(newValue.rawValue, privacy: .public) skills=\(store.skills.count)")
            applySection(newValue)
            PerformanceDiagnostics.finish(
                "section_change_sync",
                startedAt: startedAt,
                logger: PerformanceDiagnostics.library,
                itemCount: store.skills.count,
                details: "section=\(newValue.rawValue)",
                slowThresholdMS: 16
            )
            logNextMainQueueTurn(operation: "section_change_settled", startedAt: startedAt, details: "section=\(newValue.rawValue)")
        }
        .onAppear { handleDetailNavigation() }
        .onChange(of: store.detailNavigationRequest) { _, _ in handleDetailNavigation() }
        .onChange(of: store.selectedSkillID) { oldValue, newValue in
            guard oldValue != newValue else { return }
            let startedAt = PerformanceDiagnostics.start()
            PerformanceDiagnostics.library.info("skill_selection_changed has_selection=\(newValue != nil) skills=\(store.skills.count)")
            logNextMainQueueTurn(operation: "skill_selection_settled", startedAt: startedAt, details: "has_selection=\(newValue != nil)")
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            sidebarHeader

            List(selection: $selectedSection) {
                ForEach(LibrarySection.allCases) { section in
                    HStack(spacing: 10) {
                        Image(systemName: section.systemImage)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(selectedSection == section ? SkillManagerTheme.accent : SkillManagerTheme.secondary.opacity(0.70))
                            .frame(width: 18)
                        Text(section.title(locale: languageSettings.locale))
                            .font(.callout.weight(selectedSection == section ? .semibold : .regular))
                        Spacer()
                        if let count = sidebarCount(for: section) {
                            Text("\(count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(SkillManagerTheme.secondary.opacity(0.60))
                        }
                    }
                    .padding(.vertical, 3)
                    .listRowBackground(selectedSection == section ? SkillManagerTheme.secondary.opacity(0.10) : Color.clear)
                    .tag(section)
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
        }
        .foregroundStyle(.white)
        .background(SkillManagerTheme.primary)
        .environment(\.colorScheme, .dark)
        .frame(minWidth: 190)
    }

    private var skillList: some View {
        VStack(spacing: 0) {
            contentHeader(count: displayedSkills.count)
            toolbar
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            Divider()

            if displayedSkills.isEmpty {
                EmptyStateView(
                    title: emptyTitle,
                    message: emptyMessage,
                    systemImage: store.skills.isEmpty ? "tray" : "magnifyingglass"
                )
            } else {
                List(selection: $store.selectedSkillID) {
                    ForEach(displayedSkills) { skill in
                        SkillRowView(skill: skill, isFavorite: store.favoriteSkillIDs.contains(skill.id))
                            .tag(skill.id)
                            .contextMenu {
                                Button {
                                    store.toggleBlocked(skillID: skill.id)
                                } label: {
                                    Label(store.blockedSkillIDs.contains(skill.id)
                                          ? (languageSettings.locale.identifier.hasPrefix("zh") ? "取消屏蔽" : "Unblock")
                                          : (languageSettings.locale.identifier.hasPrefix("zh") ? "屏蔽 Skill" : "Block Skill"),
                                          systemImage: store.blockedSkillIDs.contains(skill.id) ? "eye" : "eye.slash")
                                }
                            }
                    }
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 1, leading: 14, bottom: 1, trailing: 14))
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(SkillManagerTheme.canvas)
                .animation(interfaceAnimation, value: displayedSkills.map(\.id))
            }
        }
        .background(SkillManagerTheme.canvas)
        .onAppear(perform: keepSkillSelectionInsideDisplayedSkills)
        .onChange(of: displayedSkills.map(\.id)) { _, _ in
            keepSkillSelectionInsideDisplayedSkills()
        }
    }

    private var pluginList: some View {
        VStack(spacing: 0) {
            contentHeader(count: displayedPlugins.count)

            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.tertiary)
                    TextField(L10n.string("Search plugin name, marketplace, version, or path", locale: languageSettings.locale), text: $store.searchText)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(SkillManagerTheme.quietFill, in: RoundedRectangle(cornerRadius: SkillManagerTheme.controlRadius, style: .continuous))
                    .accessibilityLabel(L10n.string("Search plugins", locale: languageSettings.locale))

                Button {
                    try? store.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)
                .help(L10n.string("Re-index", locale: languageSettings.locale))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            Divider()

            if displayedPlugins.isEmpty {
                EmptyStateView(
                    title: L10n.string("No plugins indexed", locale: languageSettings.locale),
                    message: L10n.string("Enabled Codex plugins will appear here after indexing.", locale: languageSettings.locale),
                    systemImage: "puzzlepiece.extension"
                )
            } else {
                List(selection: $selectedPluginID) {
                    ForEach(displayedPlugins) { package in
                        PluginRowView(package: package)
                            .tag(package.id)
                    }
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 2, leading: 14, bottom: 2, trailing: 14))
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(SkillManagerTheme.canvas)
                .onAppear {
                    selectedPluginID = selectedPluginID ?? displayedPlugins.first?.id
                }
                .onChange(of: displayedPlugins) { _, plugins in
                    if selectedPluginID == nil || plugins.contains(where: { $0.id == selectedPluginID }) == false {
                        selectedPluginID = plugins.first?.id
                    }
                }
            }
        }
        .background(SkillManagerTheme.canvas)
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.tertiary)
                    TextField(searchPlaceholder, text: $store.searchText)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(SkillManagerTheme.quietFill, in: RoundedRectangle(cornerRadius: SkillManagerTheme.controlRadius, style: .continuous))
                    .accessibilityLabel(L10n.string("Search skills", locale: languageSettings.locale))

                searchFieldMenu

                Button {
                    try? store.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)
                .help(L10n.string("Re-index", locale: languageSettings.locale))
            }

            HStack(spacing: 8) {
                Picker(originPickerTitle, selection: $store.selectedOrigin) {
                    Text(allOriginsTitle).tag(nil as SkillOrigin?)
                    ForEach(SkillOrigin.allCases) { origin in
                        Label(origin.title(locale: languageSettings.locale), systemImage: origin.systemImage)
                            .tag(Optional(origin))
                    }
                }
                .frame(width: 156)

                Picker(groupPickerTitle, selection: $store.selectedGroup) {
                    Text(allGroupsTitle).tag(nil as String?)
                    ForEach(store.availableGroups, id: \.self) { group in
                        Text(group).tag(Optional(group))
                    }
                }
                .frame(maxWidth: 190)
            }

            HStack(spacing: 8) {
                Picker(categoryPickerTitle, selection: $store.selectedCategory) {
                    Text(allCategoriesTitle).tag(nil as SkillCategory?)
                    ForEach(SkillCategory.allCases) { category in
                        Label(category.title(locale: languageSettings.locale), systemImage: category.systemImage)
                            .tag(Optional(category))
                    }
                }
                .frame(width: 156)

                Picker(L10n.string("Sort", locale: languageSettings.locale), selection: $store.sortMode) {
                    ForEach(SkillSortMode.allCases) { mode in
                        Text(L10n.string(mode.localizationKey, locale: languageSettings.locale)).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 112)

                Picker(filterPickerTitle, selection: Binding(
                    get: { store.selectedFilter },
                    set: { filter in
                        store.selectedFilter = filter
                        selectedSection = section(for: filter)
                    }
                )) {
                    ForEach(SkillLibraryFilter.allCases) { filter in
                        Text(L10n.string(filter.localizationKey, locale: languageSettings.locale)).tag(filter)
                    }
                }
                .labelsHidden()
                .frame(width: 112)
            }
        }
    }

    private var searchPlaceholder: String {
        let fields = SkillSearchField.allCases.filter { store.searchFields.contains($0) }
            .map { $0.title(locale: languageSettings.locale) }.joined(separator: " / ")
        return languageSettings.locale.identifier.lowercased().hasPrefix("zh")
            ? "搜索\(fields)" : "Search \(fields.lowercased())"
    }

    private var searchFieldMenu: some View {
        Menu {
            ForEach(SkillSearchField.allCases) { field in
                Toggle(field.title(locale: languageSettings.locale), isOn: Binding(
                    get: { store.searchFields.contains(field) },
                    set: { enabled in
                        if enabled { store.searchFields.insert(field) }
                        else if store.searchFields.count > 1 { store.searchFields.remove(field) }
                    }
                ))
                .disabled(store.searchFields.count == 1 && store.searchFields.contains(field))
            }
        } label: {
            Label(
                languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "搜索类型" : "Search fields",
                systemImage: "line.3.horizontal.decrease"
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var emptyTitle: String {
        if selectedSection == .blocked {
            return languageSettings.locale.identifier.hasPrefix("zh") ? "暂无已屏蔽的 Skill" : "No blocked skills"
        }
        return store.skills.isEmpty ? L10n.string("No skills indexed", locale: languageSettings.locale) : L10n.string("No matching skills", locale: languageSettings.locale)
    }

    private var emptyMessage: String {
        if selectedSection == .blocked {
            return languageSettings.locale.identifier.hasPrefix("zh")
                ? "可在 Skill 列表右键或详情页中屏蔽；在此处可以取消屏蔽。"
                : "Block skills from the list context menu or details. Restore them here."
        }
        return store.skills.isEmpty
        ? L10n.string("Add a skill root in Settings or check that local skill folders are readable.", locale: languageSettings.locale)
        : L10n.string("Try another search term or switch filters.", locale: languageSettings.locale)
    }


    private var sidebarHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SkillManagerTheme.primary)
                .frame(width: 30, height: 30)
                .background(SkillManagerTheme.accent, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text("Skill Manager")
                    .font(.system(.body, design: .rounded, weight: .semibold))
                Text(libraryInventoryText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SkillManagerTheme.secondary.opacity(0.65))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func contentHeader(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(selectedSection.title(locale: languageSettings.locale))
                .font(.system(.title2, design: .rounded, weight: .semibold))
            Text("\(count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)
                .contentTransition(.numericText())
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private var libraryInventoryText: String {
        if languageSettings.locale.identifier.lowercased().hasPrefix("zh") {
            return "\(store.standaloneSkills.count) 个技能 · \(store.pluginPackages.count) 个插件"
        }
        return "\(store.standaloneSkills.count) skills · \(store.pluginPackages.count) plugins"
    }

    private func sidebarCount(for section: LibrarySection) -> Int? {
        switch section {
        case .library: store.standaloneSkills.count
        case .plugins: store.pluginPackages.count
        case .favorites: store.skills.filter { store.favoriteSkillIDs.contains($0.id) && !store.blockedSkillIDs.contains($0.id) }.count
        case .blocked: store.blockedSkills.count
        case .recents: store.recentSkillIDs.count
        case .settings: nil
        }
    }

    private var detailIdentity: String {
        if selectedSection == .settings {
            return "settings"
        }
        if selectedSection == .plugins {
            return "plugin:\(selectedPlugin?.id ?? "none")"
        }
        return "skill:\(selectedDisplayedSkill?.id ?? "none")"
    }

    private var interfaceAnimation: Animation? {
        reduceMotion ? nil : SkillManagerTheme.responsiveSpring
    }

    private func handleDetailNavigation() {
        guard store.detailNavigationRequest != nil else { return }
        selectedSection = .library
        store.selectedFilter = .all
    }

    private func applySection(_ section: LibrarySection) {
        switch section {
        case .library: store.selectedFilter = .all
        case .plugins: store.selectedFilter = .all
        case .favorites: store.selectedFilter = .favorites
        case .blocked:
            store.searchText = ""
            store.selectedCategory = nil
            store.selectedOrigin = nil
            store.selectedGroup = nil
            store.selectedFilter = .blocked
        case .recents: store.selectedFilter = .recent
        case .settings: break
        }
    }

    private func section(for filter: SkillLibraryFilter) -> LibrarySection {
        switch filter {
        case .favorites: .favorites
        case .blocked: .blocked
        case .recent: .recents
        default: .library
        }
    }

    private var selectedPlugin: PluginPackage? {
        let plugins = displayedPlugins
        guard let selectedPluginID else { return plugins.first }
        return plugins.first { $0.id == selectedPluginID } ?? plugins.first
    }

    private var selectedDisplayedSkill: Skill? {
        let skills = displayedSkills
        guard let selectedSkillID = store.selectedSkillID else { return skills.first }
        return skills.first { $0.id == selectedSkillID } ?? skills.first
    }

    private var displayedSkills: [Skill] {
        let startedAt = PerformanceDiagnostics.start()
        let result = store.visibleSkills
        PerformanceDiagnostics.finish(
            "displayed_skills",
            startedAt: startedAt,
            logger: PerformanceDiagnostics.library,
            itemCount: result.count,
            details: "section=\(selectedSection.rawValue)",
            slowThresholdMS: 12
        )
        return result
    }

    private var displayedPlugins: [PluginPackage] {
        let startedAt = PerformanceDiagnostics.start()
        let query = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let packages = store.pluginPackages
        let result = query.isEmpty ? packages : packages.filter { package in
            [package.name, package.marketplaceID, package.version ?? "", package.rootPath, package.displayName]
                .contains { $0.lowercased().contains(query) }
        }
        PerformanceDiagnostics.finish(
            "displayed_plugins",
            startedAt: startedAt,
            logger: PerformanceDiagnostics.library,
            itemCount: result.count,
            details: "source=\(packages.count) search=\(!query.isEmpty)",
            slowThresholdMS: 12
        )
        return result
    }

    private var categoryPickerTitle: String {
        languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "分类" : "Category"
    }

    private var allCategoriesTitle: String {
        languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "全部分类" : "All Categories"
    }

    private var originPickerTitle: String {
        languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "来源" : "Origin"
    }

    private var allOriginsTitle: String {
        languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "全部来源" : "All Origins"
    }

    private var groupPickerTitle: String {
        languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "Skill 组" : "Skill Group"
    }

    private var allGroupsTitle: String {
        languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "全部 Skill 组" : "All Skill Groups"
    }

    private var filterPickerTitle: String {
        languageSettings.locale.identifier.lowercased().hasPrefix("zh") ? "筛选" : "Filter"
    }

    private func keepSkillSelectionInsideDisplayedSkills() {
        let startedAt = PerformanceDiagnostics.start()
        let skills = displayedSkills
        defer {
            PerformanceDiagnostics.finish(
                "selection_validation",
                startedAt: startedAt,
                logger: PerformanceDiagnostics.library,
                itemCount: skills.count,
                details: "section=\(selectedSection.rawValue)",
                slowThresholdMS: 12
            )
        }
        guard skills.isEmpty == false else {
            store.selectedSkillID = nil
            return
        }

        if let selectedSkillID = store.selectedSkillID,
           skills.contains(where: { $0.id == selectedSkillID }) {
            return
        }

        store.selectedSkillID = skills.first?.id
    }

    private func logNextMainQueueTurn(operation: String, startedAt: UInt64, details: String) {
        DispatchQueue.main.async {
            PerformanceDiagnostics.finish(
                operation,
                startedAt: startedAt,
                logger: PerformanceDiagnostics.library,
                itemCount: store.skills.count,
                details: details,
                slowThresholdMS: 32
            )
        }
    }
}
