import AppKit

@MainActor
enum NotchCommandInstaller {
    static func resource(_ name: String, extension ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext)
            ?? Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "AgentResources")
    }

    static func installCLI() {
        do {
            guard let script = resource("skill-manager-notes", extension: "py") else {
                throw commandError("CLI resource is missing from this app build")
            }
            let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let link = directory.appendingPathComponent("skill-manager-notes")
            if let existing = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) {
                guard existing == script.path else { throw commandError("An existing CLI link points elsewhere: \(link.path)") }
            } else {
                guard !FileManager.default.fileExists(atPath: link.path) else { throw commandError("A file already exists at \(link.path)") }
                try FileManager.default.createSymbolicLink(at: link, withDestinationURL: script)
            }
            let alert = NSAlert()
            alert.messageText = "CLI installed / CLI 已安装"
            alert.informativeText = "\(link.path)\n\nRequires Python 3. Add ~/.local/bin to PATH if needed. Keep this app at its current location.\n需要 Python 3；如找不到命令，请将 ~/.local/bin 加入 PATH，并保留 App 安装位置。"
            alert.runModal()
        } catch { NSAlert(error: error).runModal() }
    }

    static func copySkillPrompt() {
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("ming-skill-manager"),
              FileManager.default.fileExists(atPath: root.appendingPathComponent("SKILL.md").path) else {
            NSAlert(error: commandError("Agent Skill resource is missing")).runModal()
            return
        }
        let prompt = """
        Install the unified Skill Manager agent skill (notes, shelf, panel, and skill provenance) from this local file:
        \(root.path)
        Copy the entire directory, including SOURCE.md, references/ and scripts/. Read SKILL.md first.
        Use cc-switch's canonical source at ~/.cc-switch/skills/ming-skill-manager/ when cc-switch manages local skills; otherwise use the current agent's skills directory. Preserve any existing custom skill and report conflicts. Do not overwrite an unrelated skill.
        The command is skill-manager-notes (Python 3 required), installed from Skill Manager's menu → Install CLI Command. Verify with skill-manager-notes list --json; do not modify personal notes to test installation.
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(prompt, forType: .string)
    }
}
