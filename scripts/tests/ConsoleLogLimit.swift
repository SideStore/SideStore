// Standalone macOS regression test. From the repository root, run
// dir=$(mktemp -d)
// xcrun swiftc SideStore/Utils/common/{OutputStream,FileOutputStream}.swift \
//     scripts/tests/ConsoleLogLimit.swift -o "$dir/check" && "$dir/check"
import Foundation

// OutputStream.swift also declares the system log sink, which uses the app's bundle helpers.
extension Bundle {
    enum Info {
        static let activeBundleIdentifier = "ConsoleLogLimitTests"
    }
}

@main
struct ConsoleLogLimit {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("console.log")
        let limit = 5 * 1024 * 1024
        let burst = Data(repeating: 65, count: 64 * 1024)

        func open() throws -> FileHandle { try FileHandle(forWritingTo: file) }
        func stream(_ handle: FileHandle) -> FileOutputStream {
            FileOutputStream(fileHandle: handle, fileHandleProvider: { try? open() },
                             fileExistsProvider: { FileManager.default.fileExists(atPath: file.path) })
        }
        func expect(_ expected: Data) throws {
            let actual = try Data(contentsOf: file)
            precondition(actual == expected, "Unexpected log size or contents (\(actual.count) bytes)")
        }

        // Ordinary output is appended, even when the handle initially points at zero.
        try Data([41]).write(to: file)
        let normal = stream(try open())
        normal.write(Data([42]))
        normal.close()
        try expect(Data([41, 42]))

        // Many queued writes, including a chunk crossing the limit.
        try Data([42]).write(to: file)
        let sink = stream(try open())
        for _ in 0..<1024 { sink.write(burst) }
        sink.close()
        try expect(Data([42]) + Data(repeating: 65, count: limit - 1))

        // A later launch must not grow or truncate an already oversized log.
        let oversized = Data(repeating: 66, count: limit + 1)
        try oversized.write(to: file)
        let reopened = stream(try open())
        reopened.write(burst)
        reopened.close()
        try expect(oversized)

        // Recreate a closed handle. The retry must respect bytes already on disk.
        let prefix = Data(repeating: 67, count: limit - 3)
        try prefix.write(to: file)
        let broken = try open()
        let retry = stream(broken)
        try broken.close()
        retry.write(burst)
        retry.close()
        try expect(prefix + Data([65, 65, 65]))

        // A fresh file gets its own budget, even if the previous one was full.
        try Data().write(to: file)
        retry.write(Data(repeating: 68, count: limit + 1))
        retry.close()
        try expect(Data(repeating: 68, count: limit))
        // A failed reopen must not recursively write to captured stderr.
        let closed = try open()
        try closed.close()
        let failed = FileOutputStream(fileHandle: closed, fileHandleProvider: { nil },
                                      fileExistsProvider: { true })
        let capture = Pipe()
        let saved = dup(STDERR_FILENO)
        precondition(saved >= 0)
        precondition(dup2(capture.fileHandleForWriting.fileDescriptor, STDERR_FILENO) >= 0)
        failed.write(burst)
        failed.write(burst)
        precondition(dup2(saved, STDERR_FILENO) >= 0)
        close(saved)
        try capture.fileHandleForWriting.close()
        let echoed = try capture.fileHandleForReading.readToEnd()
        precondition(echoed?.isEmpty ?? true)
        print("Console log limit checks passed")
    }
}
