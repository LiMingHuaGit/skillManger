import AppKit
import Darwin

/// A private, same-user Unix socket. All mutations run through the live stores.
final class NotchCommandService: @unchecked Sendable {
    static let directory = "/tmp/skill-manager-\(getuid())"
    static let socketPath = directory + "/notch.sock"
    private let directoryPath: String
    private let path: String
    private var source: DispatchSourceRead?
    private let queue = DispatchQueue(label: "skillManager.commands")
    private let handler: @MainActor ([String: Any]) throws -> [String: Any]

    init(directory: String = NotchCommandService.directory, handler: @escaping @MainActor ([String: Any]) throws -> [String: Any]) {
        directoryPath = directory
        path = directory + "/notch.sock"
        self.handler = handler
    }

    func start() throws {
        guard source == nil else { return }
        let fm = FileManager.default
        if !fm.fileExists(atPath: directoryPath) {
            guard mkdir(directoryPath, 0o700) == 0 else { throw commandError("Cannot create IPC directory") }
        }
        var info = stat()
        guard lstat(directoryPath, &info) == 0, info.st_uid == getuid(),
              info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0 else {
            throw commandError("IPC directory must be private and owned by this user")
        }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = path.utf8CString
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw commandError("IPC path too long") }
        withUnsafeMutableBytes(of: &address.sun_path) { bytes in
            for (index, byte) in pathBytes.enumerated() { bytes[index] = UInt8(bitPattern: byte) }
        }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw commandError("Cannot create command socket") }
        // Only remove a stale socket, never a live server or an unrelated file.
        if lstat(path, &info) == 0 {
            guard info.st_uid == getuid(), info.st_mode & S_IFMT == S_IFSOCK else {
                close(fd); throw commandError("Unsafe IPC socket path")
            }
            let result = withUnsafePointer(to: &address) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            let connectionError = errno
            close(fd)
            guard result != 0, connectionError == ECONNREFUSED else { throw commandError("Command server already running or unavailable") }
            unlink(path)
            return try start()
        }
        let bound = withUnsafePointer(to: &address) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0 else { close(fd); throw commandError("Cannot bind command socket") }
        chmod(path, 0o600)
        guard listen(fd, 8) == 0 else {
            close(fd); unlink(path); throw commandError("Cannot listen on command socket")
        }
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        let listener = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        listener.setEventHandler { [weak self] in
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            // Darwin inherits O_NONBLOCK from the listener. A client may not have
            // sent its request yet; wait with the bounded receive timeout.
            _ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) & ~O_NONBLOCK)
            _ = fcntl(client, F_SETFD, FD_CLOEXEC)
            self?.serve(client)
            close(client)
        }
        let socketPath = path
        listener.setCancelHandler { close(fd); unlink(socketPath) }
        source = listener
        listener.resume()
    }

    func stop() { source?.cancel(); source = nil }
    deinit { source?.cancel() }

    private func serve(_ fd: Int32) {
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { return }
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var noSignal: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while data.count <= 1_048_576 {
            let count = read(fd, &buffer, buffer.count)
            guard count > 0 else { return }
            data.append(contentsOf: buffer.prefix(count))
            if data.contains(10) { break }
        }
        let response: [String: Any]
        do {
            guard data.count <= 1_048_576,
                  let request = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw commandError("Invalid request or request exceeds 1 MiB")
            }
            var result: [String: Any] = [:]
            DispatchQueue.main.sync {
                do { result = try self.handler(request); result["ok"] = true }
                catch { result = ["ok": false, "error": error.localizedDescription] }
            }
            response = result
        } catch { response = ["ok": false, "error": error.localizedDescription] }
        guard var output = try? JSONSerialization.data(withJSONObject: response, options: [.sortedKeys]) else { return }
        output.append(10)
        output.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let count = write(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset)
                guard count > 0 else { break }
                offset += count
            }
        }
    }
}

func commandError(_ message: String) -> NSError {
    NSError(domain: "SkillManager.Commands", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
}

@MainActor
struct NotchCommandHandler {
    let noteStore: NoteStore
    let fileShelfStore: FileShelfStore
    var panelAction: (String) throws -> Bool

    func handle(_ request: [String: Any]) throws -> [String: Any] {
        let notes = noteStore
        func resolve() throws -> UUID {
            let target = request["target"] as? String ?? "active"
            if target == "active" { return notes.activeTabID }
            if let index = Int(target), index > 0, index <= notes.tabs.count { return notes.tabs[index - 1].id }
            if let id = UUID(uuidString: target), notes.tabs.contains(where: { $0.id == id }) { return id }
            throw commandError("Note not found; use list to obtain a UUID")
        }
        func payload(_ tab: NoteTab, includeText: Bool = true) -> [String: Any] {
            var value: [String: Any] = ["id": tab.id.uuidString, "title": notes.title(for: tab.id),
                "index": (notes.tabs.firstIndex(where: { $0.id == tab.id }) ?? 0) + 1,
                "isActive": tab.id == notes.activeTabID, "characterCount": tab.text.count]
            if includeText { value["text"] = tab.text }
            return value
        }
        switch request["action"] as? String {
        case "list": return ["notes": notes.tabs.map { payload($0, includeText: false) }]
        case "get":
            let id = try resolve()
            return ["note": payload(notes.tabs.first { $0.id == id }!)]
        case "search":
            guard let query = request["query"] as? String, !query.isEmpty else { throw commandError("Search query required") }
            return ["notes": notes.tabs.filter { $0.text.localizedCaseInsensitiveContains(query) }.map { payload($0) }]
        case "add", "append", "update":
            guard let text = request["text"] as? String else { throw commandError("Text required") }
            let id: UUID
            if request["action"] as? String == "add" {
                id = notes.addTab(text: text, select: request["select"] as? Bool ?? false)
            } else {
                id = try resolve()
                let previous = notes.tabs.first { $0.id == id }!.text
                let separator = previous.isEmpty || previous.hasSuffix("\n") || text.isEmpty || request["noNewline"] as? Bool == true ? "" : "\n"
                notes.updateText(request["action"] as? String == "append" ? previous + separator + text : text, for: id)
            }
            notes.flush()
            return ["note": payload(notes.tabs.first { $0.id == id }!)]
        case "delete":
            let id = try resolve()
            guard notes.tabs.count > 1 else { throw commandError("Cannot delete the last note") }
            notes.removeTab(id); notes.flush()
            return ["deletedID": id.uuidString]
        case "panel":
            return ["isExpanded": try panelAction(request["operation"] as? String ?? "toggle")]
        case "shelf":
            let shelf = fileShelfStore
            switch request["operation"] as? String ?? "list" {
            case "list": break
            case "add":
                let paths = request["paths"] as? [String] ?? []
                guard !paths.isEmpty, paths.allSatisfy({ $0.hasPrefix("/") && FileManager.default.fileExists(atPath: $0) }) else {
                    throw commandError("All shelf paths must be existing absolute file paths")
                }
                _ = shelf.add(paths.map { URL(fileURLWithPath: $0) })
            case "remove":
                guard let target = request["target"] as? String,
                      let item = shelf.items.first(where: { $0.id.uuidString.caseInsensitiveCompare(target) == .orderedSame }) else {
                    throw commandError("Shelf item not found; use shelf list to obtain a UUID")
                }
                shelf.remove(item)
            case "clear": shelf.removeAll()
            default: throw commandError("Unknown shelf operation")
            }
            return ["items": shelf.items.map { ["id": $0.id.uuidString, "name": $0.originalName, "path": $0.fallbackPath] }]
        default: throw commandError("Unknown command")
        }
    }
}
