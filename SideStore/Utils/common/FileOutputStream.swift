//
//  FileOutputStream.swift
//  SideStore
//
//  Created by Magesh K on 28/12/24.
//  Copyright © 2024 SideStore. All rights reserved.
//

import Foundation
import QuartzCore
import os.log

public class FileOutputStream: OutputStream {
    public var fileHandleProvider: (() -> FileHandle?)?
    public var fileExistsProvider: (() -> Bool)?
    
    // ConsoleLogger serializes writes. Recalculate the budget whenever a file is
    // opened, including after a failed write that may already have written bytes.
    private static let fileSizeLimit: UInt64 = 5 * 1024 * 1024
    private var remainingBytes: Int?
    private var fileHandle: FileHandle? {
        didSet { remainingBytes = nil }
    }
    private var lastFailureTime: Date?
    private var lastExistsCheckTime: Double = 0
    
    public init(fileHandle: FileHandle, fileHandleProvider: @escaping () -> FileHandle?, fileExistsProvider: @escaping () -> Bool) {
        self.fileHandle = fileHandle
        self.fileHandleProvider = fileHandleProvider
        self.fileExistsProvider = fileExistsProvider
    }
    
    public func write(_ data: Data) {
        do {
            // Check if the file still exists on disk, but rate-limited to at most once every 1.0 second using high-perf clock
            let now = CACurrentMediaTime()
            if now - lastExistsCheckTime >= 1.0 {
                lastExistsCheckTime = now
                if let existsProvider = fileExistsProvider, !existsProvider() {
                    // File was deleted! Clear handle to trigger recreate.
                    self.fileHandle = nil
                }
            }
            
            try self.ensureFileHandle()
            
            guard let fileHandle = self.fileHandle else { return }
            
            try appendWithinLimit(data, to: fileHandle)
            
            // A successful write resets the failure cooldown
            lastFailureTime = nil
        } catch {
            self.fileHandle = nil
            
            let now = Date()
            if let lastFail = lastFailureTime, now.timeIntervalSince(lastFail) < 10.0 {
                // Within 10-second cooldown window, skip retry
                self.logWriteError("FileOutputStream: Write failed. Cooldown active. Skipping recreation.")
                return
            }
            
            // Try to recreate exactly once
            if let provider = fileHandleProvider, let newHandle = provider() {
                self.fileHandle = newHandle
                lastFailureTime = nil
                
                do {
                    try appendWithinLimit(data, to: newHandle)
                } catch {
                    self.fileHandle = nil
                    lastFailureTime = Date() // Record failing point
                    self.logWriteError("FileOutputStream: Re-created file handle but writing still failed: \(error.localizedDescription)")
                }
            } else {
                lastFailureTime = Date() // Record failing point
                self.logWriteError("FileOutputStream: Failed to re-create file handle via provider.")
            }
        }
    }
    
    private func appendWithinLimit(_ data: Data, to handle: FileHandle) throws {
        if remainingBytes == nil {
            let size = try handle.seekToEnd()
            remainingBytes = Int(Self.fileSizeLimit - min(size, Self.fileSizeLimit))
        }
        guard let remaining = remainingBytes, remaining > 0 else { return }

        let chunk = data.prefix(remaining)
        try handle.write(contentsOf: chunk)
        remainingBytes = remaining - chunk.count
        if remainingBytes == 0 {
            os_log("Console log size limit reached. Pausing file output until a new log opens.", type: .info)
        }
    }

    private func ensureFileHandle() throws {
        if fileHandle == nil {
            let now = Date()
            if let lastFail = lastFailureTime, now.timeIntervalSince(lastFail) < 10.0 {
                throw NSError(domain: "FileOutputStream", code: 1, userInfo: [NSLocalizedDescriptionKey: "Within 10-second cooldown window"])
            }
            
            if let provider = fileHandleProvider, let newHandle = provider() {
                self.fileHandle = newHandle
                lastFailureTime = nil
            } else {
                lastFailureTime = Date()
                throw NSError(domain: "FileOutputStream", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to recreate file handle via provider"])
            }
        }
    }
    
    private func logWriteError(_ message: String) {
        // ConsoleLogger captures stderr, so reporting a disk error there feeds it
        // back into this same writer.
        os_log("%{private}@", type: .error, message)
    }
    
    public func flush() {
        try? fileHandle?.synchronize()
    }
    
    public func close() {
        try? fileHandle?.close()
        fileHandle = nil
    }
}
