import AppKit
import XCTest
@testable import skillManger

@MainActor
final class NotchCommandTests: XCTestCase {
    func testCommandsPreserveSelectionAndPersistTargetedEdits() throws {
        let suite = "NotchCommands.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let notes = NoteStore(defaults: defaults, archiveURL: nil)
        let original = notes.activeTabID
        let handler = NotchCommandHandler(noteStore: notes, fileShelfStore: FileShelfStore(defaults: defaults), panelAction: { _ in false })
        let response = try handler.handle(["action": "add", "text": "# CLI 测试"])
        let detail = try XCTUnwrap(response["note"] as? [String: Any])
        let id = try XCTUnwrap(detail["id"] as? String)
        XCTAssertEqual(notes.activeTabID, original)
        _ = try handler.handle(["action": "append", "target": id, "text": "第二行"])
        let result = try handler.handle(["action": "get", "target": id])
        XCTAssertEqual((result["note"] as? [String: Any])?["text"] as? String, "# CLI 测试\n第二行")
        XCTAssertEqual(notes.activeTabID, original)
        let restored = NoteStore(defaults: defaults, archiveURL: nil)
        XCTAssertEqual(restored.tabs.last?.text, "# CLI 测试\n第二行")
        XCTAssertThrowsError(try handler.handle(["action": "update", "target": "missing", "text": "bad"]))
        _ = try handler.handle(["action": "delete", "target": id])
        XCTAssertThrowsError(try handler.handle(["action": "delete", "target": "active"]))
        XCTAssertEqual(notes.tabs.count, 1)
    }

    func testShelfRemovalPreservesOriginalFile() throws {
        let suite = "NotchCommands.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("sample".utf8).write(to: file)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: file)
        }
        let handler = NotchCommandHandler(noteStore: NoteStore(defaults: defaults, archiveURL: nil), fileShelfStore: FileShelfStore(defaults: defaults), panelAction: { _ in false })
        let response = try handler.handle(["action": "shelf", "operation": "add", "paths": [file.path]])
        let item = try XCTUnwrap((response["items"] as? [[String: String]])?.first)
        _ = try handler.handle(["action": "shelf", "operation": "remove", "target": item["id"]!])
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertThrowsError(try handler.handle(["action": "shelf", "operation": "add", "paths": ["/nonexistent/\(UUID())"]]))
    }

    func testPrivateSocketRoundTripAndRejectsSecondServer() async throws {
        let directory = "/tmp/sm-test-\(UUID().uuidString)"
        let server = NotchCommandService(directory: directory) { request in
            ["echo": request["text"] as? String ?? ""]
        }
        try server.start()
        defer { server.stop() }
        let second = NotchCommandService(directory: directory) { _ in [:] }
        XCTAssertThrowsError(try second.start())
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-c", """
        import socket,json,sys,time
        s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM); s.settimeout(5)
        s.connect(sys.argv[1]); time.sleep(0.15); s.sendall(json.dumps({'text':'中文 socket'}).encode()+b'\\n'); s.shutdown(socket.SHUT_WR)
        data=b''
        while not data.endswith(b'\\n'):
            chunk=s.recv(4096)
            if not chunk: raise RuntimeError('truncated response')
            data+=chunk
        result=json.loads(data)
        assert result=={'ok':True,'echo':'中文 socket'}, result
        """, directory + "/notch.sock"]
        let pipe = Pipe()
        process.standardError = pipe
        try process.run()
        await Task.detached { process.waitUntilExit() }.value
        XCTAssertEqual(process.terminationStatus, 0, String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
    }
}
