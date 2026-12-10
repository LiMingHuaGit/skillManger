//
//  SettingsView.swift
//  skillManger
//
//  Created by Codex on 2026/7/14.
//

import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(\.locale) private var locale
    @ObservedObject var store: SkillLibraryStore
    @ObservedObject var languageSettings: AppLanguageSettings
    @ObservedObject var launchAtLoginSettings: LaunchAtLoginSettings
    @ObservedObject var notchSettings: NotchWorkspaceSettings
    @State private var customTemplateName: String = String(localized: "Custom Platform")
    @State private var isRecordingShortcut = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                generalSection
                notchSection
                rootsSection
                templatesSection
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(SkillManagerTheme.canvas)
    }

    private var notchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelSectionTitle(title: notchSectionTitle, systemImage: "rectangle.topthird.inset.filled")

            Picker(themePickerTitle, selection: $notchSettings.appearanceMode) {
                ForEach(NotchAppearanceMode.allCases) { mode in
                    Label(mode.title(locale: locale), systemImage: mode.systemImage).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 12) {
                Label(opacityTitle, systemImage: "circle.lefthalf.filled")
                    .frame(width: 104, alignment: .leading)
                Slider(value: $notchSettings.panelOpacity, in: 0.60...1.0, step: 0.05)
                Text(opacityPercent)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .trailing)
            }

            HStack(spacing: 12) {
                Label(shortcutTitle, systemImage: "keyboard")
                    .frame(width: 104, alignment: .leading)

                ShortcutRecorderView(
                    shortcut: notchSettings.panelShortcut,
                    isRecording: $isRecordingShortcut,
                    onChange: { shortcut in
                        notchSettings.panelShortcut = shortcut
                        isRecordingShortcut = false
                    },
                    onCancel: {
                        isRecordingShortcut = false
                    }
                )
                .frame(width: 132, height: 32)

                Button(resetShortcutTitle) {
                    notchSettings.resetPanelShortcut()
                    isRecordingShortcut = false
                }
                .buttonStyle(.bordered)

                Spacer(minLength: 0)
            }

            if let shortcutError = notchSettings.panelShortcutRegistrationError {
                Text(shortcutError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(16)
        .panelSurface(emphasized: true)
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            PanelSectionTitle(
                title: locale.identifier.lowercased().hasPrefix("zh") ? "通用" : "General",
                systemImage: "slider.horizontal.3"
            )

            HStack(spacing: 20) {
                Label(L10n.string("App language", locale: locale), systemImage: "globe")
                    .font(.callout.weight(.medium))
                Spacer(minLength: 16)
                Picker("App language", selection: $languageSettings.selection) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(L10n.string(language.displayNameKey, locale: locale)).tag(language)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 340)
            }
            Text("Language changes apply immediately in the app. The Dock name follows this choice the next time the app launches.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Toggle(isOn: Binding(
                get: { launchAtLoginSettings.isEnabled },
                set: { launchAtLoginSettings.setEnabled($0) }
            )) {
                Label(L10n.string("Launch at Login", locale: locale), systemImage: "power")
                    .font(.callout.weight(.medium))
            }
            .toggleStyle(.switch)

            if launchAtLoginSettings.needsApproval {
                Text(L10n.string("Launch at login may need approval in System Settings.", locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let errorMessage = launchAtLoginSettings.errorMessage {
                Text(L10n.format("Launch at login failed: %@", locale: locale, errorMessage))
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                Text(L10n.string("Start Skill Manager automatically when you sign in.", locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .panelSurface(emphasized: true)
    }

    private var rootsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PanelSectionTitle(title: "Skill roots", systemImage: "externaldrive")
                Spacer()
                Button {
                    addRootWithPanel()
                } label: {
                    Label("Add root", systemImage: "folder.badge.plus")
                }
                Button {
                    try? store.refresh()
                } label: {
                    Label("Re-index", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(SkillManagerTheme.primary)
                .tint(SkillManagerTheme.accent)
            }

            Toggle("Show system skills", isOn: Binding(
                get: { store.showSystemSkills },
                set: { store.showSystemSkills = $0 }
            ))

            ForEach($store.roots) { $root in
                HStack(alignment: .firstTextBaseline) {
                    Toggle("", isOn: $root.enabled)
                        .labelsHidden()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(root.path)
                            .font(.system(.body, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(L10n.string(root.sourceType.localizationKey, locale: locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        store.roots.removeAll { $0.id == root.id }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(String(localized: "Remove root"))
                }
                .padding(12)
                .background(SkillManagerTheme.surface, in: RoundedRectangle(cornerRadius: SkillManagerTheme.controlRadius, style: .continuous))
            }
        }
        .padding(16)
        .panelSurface(emphasized: true)
    }

    private var templatesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PanelSectionTitle(title: "Copy templates", systemImage: "doc.on.doc")
                Spacer()
                Button("Reset templates") {
                    store.resetTemplates()
                }
            }

            Picker("Default platform", selection: Binding(
                get: { store.defaultTemplateID },
                set: { store.defaultTemplateID = $0 }
            )) {
                ForEach(store.templates) { template in
                    Text("\(template.platformName) - \(template.templateType)").tag(template.id)
                }
            }
            .pickerStyle(.menu)

            HStack {
                TextField("Custom platform name", text: $customTemplateName)
                    .textFieldStyle(.roundedBorder)
                Button {
                    store.addCustomTemplate(named: customTemplateName, basedOn: store.defaultTemplate)
                } label: {
                    Label("Add custom", systemImage: "plus")
                }
            }

            ForEach(store.templates) { template in
                TemplateEditorRow(store: store, template: template)
            }
        }
        .padding(16)
        .panelSurface(emphasized: true)
    }

    private func addRootWithPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Add Root")

        if panel.runModal() == .OK, let url = panel.url {
            let root = SkillRoot(path: url.path, enabled: true, sourceType: .project, lastIndexedAt: nil, lastError: nil)
            if store.roots.contains(where: { $0.path == root.path }) == false {
                store.roots.append(root)
            }
        }
    }

    private var notchSectionTitle: String {
        locale.identifier.lowercased().hasPrefix("zh") ? "Notch 弹窗" : "Notch panel"
    }

    private var themePickerTitle: String {
        locale.identifier.lowercased().hasPrefix("zh") ? "主题" : "Theme"
    }

    private var opacityTitle: String {
        locale.identifier.lowercased().hasPrefix("zh") ? "透明度" : "Opacity"
    }

    private var shortcutTitle: String {
        locale.identifier.lowercased().hasPrefix("zh") ? "弹窗快捷键" : "Panel shortcut"
    }

    private var resetShortcutTitle: String {
        locale.identifier.lowercased().hasPrefix("zh") ? "恢复 F2" : "Reset F2"
    }

    private var opacityPercent: String {
        "\(Int((notchSettings.panelOpacity * 100).rounded()))%"
    }
}

private struct ShortcutRecorderView: NSViewRepresentable {
    let shortcut: NotchPanelShortcut
    @Binding var isRecording: Bool
    let onChange: (NotchPanelShortcut) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        let button = ShortcutRecorderButton()
        button.bezelStyle = .rounded
        button.setButtonType(.momentaryPushIn)
        button.target = context.coordinator
        button.action = #selector(Coordinator.beginRecording)
        button.onShortcutChange = onChange
        button.onCancel = onCancel
        return button
    }

    func updateNSView(_ nsView: ShortcutRecorderButton, context: Context) {
        nsView.onShortcutChange = onChange
        nsView.onCancel = onCancel
        nsView.isRecording = isRecording
        nsView.title = isRecording ? recordingTitle : shortcut.displayTitle
        nsView.contentTintColor = isRecording ? NSColor.controlAccentColor : nil

        if isRecording, nsView.window?.firstResponder !== nsView {
            nsView.window?.makeFirstResponder(nsView)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(isRecording: $isRecording)
    }

    private var recordingTitle: String {
        Locale.current.identifier.lowercased().hasPrefix("zh") ? "按下快捷键" : "Press keys"
    }

    final class Coordinator: NSObject {
        @Binding var isRecording: Bool

        init(isRecording: Binding<Bool>) {
            _isRecording = isRecording
        }

        @objc func beginRecording() {
            isRecording = true
        }
    }
}

private final class ShortcutRecorderButton: NSButton {
    var onShortcutChange: ((NotchPanelShortcut) -> Void)?
    var onCancel: (() -> Void)?
    var isRecording = false

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        if event.keyCode == 53 {
            onCancel?()
            return
        }

        guard let shortcut = NotchPanelShortcut.from(event: event) else {
            NSSound.beep()
            return
        }
        onShortcutChange?(shortcut)
    }
}

private struct TemplateEditorRow: View {
    @Environment(\.locale) private var locale
    @ObservedObject var store: SkillLibraryStore
    let templateID: String
    let templateType: String
    let isBuiltIn: Bool

    @State private var platformName: String
    @State private var templateBody: String

    init(store: SkillLibraryStore, template: PlatformTemplate) {
        self.store = store
        templateID = template.id
        templateType = template.templateType
        isBuiltIn = template.isBuiltIn
        _platformName = State(initialValue: template.platformName)
        _templateBody = State(initialValue: template.body)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Platform name", text: $platformName)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 240)
                Text(templateType)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(SkillManagerTheme.quietFill, in: Capsule())
                if isBuiltIn {
                    Text("Built-in")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    store.updateTemplate(id: templateID, platformName: platformName, body: templateBody)
                    store.toastMessage = L10n.string("Template saved", locale: locale)
                } label: {
                    Label("Save", systemImage: "checkmark")
                }
                .buttonStyle(.bordered)
            }

            TextEditor(text: $templateBody)
                .font(.system(.caption, design: .monospaced))
                .frame(minHeight: 76)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(SkillManagerTheme.surface, in: RoundedRectangle(cornerRadius: SkillManagerTheme.controlRadius, style: .continuous))

            Text("Variables: $skill_name, $skill_path, $plugin_name, $plugin_id, $description, $use_case")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(SkillManagerTheme.quietFill, in: RoundedRectangle(cornerRadius: SkillManagerTheme.controlRadius, style: .continuous))
    }
}
