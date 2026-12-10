import AppKit

@MainActor
enum SkillExternalApplication: String, CaseIterable, Identifiable {
    case finder
    case vscode
    case sublime

    var id: String { rawValue }
    var title: String {
        switch self {
        case .finder: "Finder"
        case .vscode: "VS Code"
        case .sublime: "Sublime Text"
        }
    }

    var systemImage: String {
        switch self {
        case .finder: "folder"
        case .vscode: "chevron.left.forwardslash.chevron.right"
        case .sublime: "text.alignleft"
        }
    }

    var applicationURL: URL? {
        let ids: [String]
        switch self {
        case .finder: ids = ["com.apple.finder"]
        case .vscode: ids = ["com.microsoft.VSCode", "com.microsoft.VSCodeInsiders"]
        case .sublime: ids = ["com.sublimetext.4", "com.sublimetext.3", "com.sublimetext.2"]
        }
        return ids.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    func open(_ skill: Skill, directory: Bool) async throws {
        let file = URL(fileURLWithPath: NSString(string: skill.sourcePath).expandingTildeInPath)
            .resolvingSymlinksInPath().standardizedFileURL
        let target = directory ? file.deletingLastPathComponent() : file
        guard FileManager.default.fileExists(atPath: target.path) else {
            throw commandError("File or directory no longer exists: \(target.path)")
        }
        if self == .finder {
            if directory {
                guard NSWorkspace.shared.open(target) else { throw commandError("Cannot open directory in Finder") }
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
            return
        }
        guard let app = applicationURL else { throw commandError("\(title) is not installed") }
        _ = try await NSWorkspace.shared.open([target], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
