//
//  PairingFileManager.swift
//  SideStore
//
//  Created by Magesh K on 17/06/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation
import UniformTypeIdentifiers
import MinimuxerCommon

public struct PairingFileMetadata: Sendable {
    public let exists: Bool
    public let size: Int64
    public let creationDate: Date?
    public let modificationDate: Date?
}

final class PairingFileManager: NSObject {
    static let shared = PairingFileManager()

    static var supportedContentTypes: [UTType] {
        var types = AppConstants.Pairing.supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        types.append(contentsOf: [.propertyList, .xml])
        return types
    }

    var activeProtocol: PairingProtocol {
        minimuxerPairingProtocol()
    }

    var persistedActiveProtocol: PairingProtocol? {
        get { UserDefaults.standard.activePairingProtocol }
        set { UserDefaults.standard.activePairingProtocol = newValue }
    }

    var preferredProtocol: PairingProtocol? {
        get { UserDefaults.standard.preferredPairingProtocol }
        set { UserDefaults.standard.preferredPairingProtocol = newValue }
    }

    nonisolated func pairingFileURL(for mode: PairingProtocol) -> URL {
        let fileName = mode == .rppairing ? AppConstants.Pairing.remotePairingFileName : AppConstants.Pairing.lockdownPairingFileName
        return FileManager.default.documentsDirectory.appendingPathComponent(fileName)
    }

    nonisolated func hasPairingFile(for mode: PairingProtocol) -> Bool {
        return FileManager.default.fileExists(atPath: pairingFileURL(for: mode).path)
    }

    nonisolated func hasPairingFile() -> Bool {
        guard !UserDefaults.standard.isPairingReset else { return false }
        if let target = preferredProtocol, hasPairingFile(for: target) {
            return true
        }
        if let mode = persistedActiveProtocol, hasPairingFile(for: mode) {
            return true
        }
        // Fallback: adopt an existing pairing file on disk even if no protocol was persisted yet.
        return hasPairingFile(for: .rppairing) || hasPairingFile(for: .lockdown)
    }

    nonisolated func metadata(for mode: PairingProtocol) -> PairingFileMetadata {
        let fileURL = pairingFileURL(for: mode)
        let path = fileURL.path
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else {
            return PairingFileMetadata(exists: false, size: 0, creationDate: nil, modificationDate: nil)
        }
        let attrs = (try? fm.attributesOfItem(atPath: path)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let creation = (attrs[.creationDate] as? Date) ?? (attrs[.modificationDate] as? Date)
        let mod = attrs[.modificationDate] as? Date
        return PairingFileMetadata(exists: true, size: size, creationDate: creation, modificationDate: mod)
    }

    nonisolated func fetchPairingFile(for mode: PairingProtocol) -> String? {
        let fileURL = pairingFileURL(for: mode)
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path),
           let contents = try? String(contentsOf: fileURL), !contents.isEmpty 
        {
            return contents
        }
        return nil
    }

    nonisolated func fetchPairingFile(preferred: PairingProtocol? = nil) -> String? {
        guard !UserDefaults.standard.isPairingReset else { return nil }
        let targetPreferred = preferred ?? preferredProtocol
        if let targetPreferred, let contents = fetchPairingFile(for: targetPreferred) {
            return contents
        }
        if let persisted = persistedActiveProtocol, let contents = fetchPairingFile(for: persisted) {
            return contents
        }
        // Fallback: adopt an existing pairing file placed directly (e.g., by iLoader) without recorded protocol.
        if #available(iOS 17.4, *), hasPairingFile(for: .rppairing),
           let contents = fetchPairingFile(for: .rppairing) {
            debugLog("[PairingFile] Adopted existing Remote Pairing file (no protocol recorded).")
            persistedActiveProtocol = .rppairing
            return contents
        }
        if hasPairingFile(for: .lockdown), let contents = fetchPairingFile(for: .lockdown) {
            debugLog("[PairingFile] Adopted existing Lockdown pairing file (no protocol recorded).")
            persistedActiveProtocol = .lockdown
            return contents
        }
        return nil
    }

    nonisolated func migratePairingFilesIfNeeded() {
        let fileManager = FileManager.default
        let lockdownURL = fileManager.documentsDirectory.appendingPathComponent(AppConstants.Pairing.lockdownPairingFileName)
        let remoteURL = fileManager.documentsDirectory.appendingPathComponent(AppConstants.Pairing.remotePairingFileName)

        let legacyURL = fileManager.documentsDirectory.appendingPathComponent(AppConstants.Pairing.legacyPairingFileName)
        guard fileManager.fileExists(atPath: legacyURL.path),
              let content = try? String(contentsOf: legacyURL), !content.isEmpty else {
            return
        }

        let remoteRP = try? PairingFileManager.shared.parse(content: content, preferred: .rppairing)
        let lockdown = try? PairingFileManager.shared.parse(content: content, preferred: .lockdown)
        if let remoteRP {
            let remoteContent = remoteRP.rawContent
            try? remoteContent.write(to: remoteURL, atomically: true, encoding: .utf8)
            PairingRecoveryService.shared.backup(contents: remoteContent, fileName: remoteURL.lastPathComponent)
            debugLog("[PairingFile] Migrated remote pairing file to '\(remoteURL.path)'.")
        }
        if let lockdown {
            let lockdownContent = lockdown.rawContent
            try? lockdownContent.write(to: lockdownURL, atomically: true, encoding: .utf8)
            PairingRecoveryService.shared.backup(contents: lockdownContent, fileName: lockdownURL.lastPathComponent)
            debugLog("[PairingFile] Migrated lockdown pairing file to '\(lockdownURL.path)'.")
        }

        if #available(iOS 17.4, *), remoteRP != nil {
            Self.shared.persistedActiveProtocol = .rppairing
        } else if lockdown != nil {
            Self.shared.persistedActiveProtocol = .lockdown
        } else {
            debugLog("[PairingFile] Legacy pairing file is invalid or corrupted; leaving untouched.")
            return
        }

        try? fileManager.removeItem(at: legacyURL)
        debugLog("[PairingFile] Removed legacy pairing file '\(legacyURL.path)'.")
        UserDefaults.standard.isPairingReset = false
    }
    
    @discardableResult
    nonisolated func parse(content: String, preferred: PairingProtocol? = nil) throws -> any PairingFile {
        try PairingFileParser.parse(content: content, preferred: preferred)
    }

    /// Picks the protocol minimuxer should start with for the given pairing content.
    /// Dual-credential files (Lockdown + Remote Pairing) are ambiguous without a hint, so it is resolved here.
    /// iOS 26.4+ rejects Lockdown over LocalDevVPN (no ipsec interface), so Remote Pairing is tried first there.
    /// Needs proper testing across iOS versions.
    nonisolated func resolveStartProtocol(for content: String) -> PairingProtocol? {
        var candidates: [PairingProtocol] = []
        if #available(iOS 26.4, *) {
            candidates.append(.rppairing)
        }
        if let preferred = preferredProtocol {
            candidates.append(preferred)
        }
        if let persisted = persistedActiveProtocol {
            candidates.append(persisted)
        }
        candidates.append(contentsOf: [.lockdown, .rppairing])

        var tried = Set<PairingProtocol>()
        for mode in candidates where mode != .unknown && tried.insert(mode).inserted {
            if (try? parse(content: content, preferred: mode)) != nil {
                return mode
            }
        }
        return nil
    }

    @discardableResult
    func savePairingFile(contents: String, preferred: PairingProtocol? = nil) throws -> any PairingFile {
        let parsed = try parse(content: contents, preferred: preferred)
        let destinationURL = pairingFileURL(for: parsed.mode)
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try? fm.removeItem(at: destinationURL)
        }
        try contents.write(to: destinationURL, atomically: true, encoding: .utf8)
        debugLog("[PairingFile] Saved \(parsed.mode.rawValue) pairing file to: \(destinationURL.path)")
        UserDefaults.standard.isPairingReset = false
        PairingRecoveryService.shared.backup(contents: contents, fileName: destinationURL.lastPathComponent)
        return parsed
    }

    func inspectPairingFile(from url: URL, preferred: PairingProtocol? = nil) throws -> (content: String, file: any PairingFile) {
        let isSecured = url.startAccessingSecurityScopedResource()
        defer {
            if isSecured {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try Data(contentsOf: url)
        guard let content = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        let effectivePreferred = preferred ?? preferredProtocol ?? .lockdown
        let parsed: any PairingFile
        do {
            parsed = try parse(content: content, preferred: preferred)
        } catch {
            parsed = try parse(content: content, preferred: effectivePreferred)
        }
        return (content, parsed)
    }

    func importPairingFile(from url: URL, preferred: PairingProtocol? = nil) throws {
        let effectivePreferred = preferred ?? preferredProtocol ?? .lockdown
        let (content, _) = try inspectPairingFile(from: url, preferred: effectivePreferred)
        let parsed = try savePairingFile(contents: content, preferred: effectivePreferred)
        persistedActiveProtocol = parsed.mode
        saveCompanionCopyIfDualCredential(contents: content, primary: parsed.mode)
    }

    /// Dual-credential files are also stored under the other protocol so both stay available for activation.
    private func saveCompanionCopyIfDualCredential(contents: String, primary: PairingProtocol) {
        let companion: PairingProtocol = primary == .rppairing ? .lockdown : .rppairing
        guard (try? parse(content: contents, preferred: companion)) != nil else { return }
        do {
            try savePairingFile(contents: contents, preferred: companion)
        } catch {
            debugLog("[PairingFile] Failed to store companion \(companion.rawValue) copy: \(error)")
        }
    }

    func deletePairingFile(for mode: PairingProtocol) {
        let fileURL = pairingFileURL(for: mode)
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path) {
            try? fm.removeItem(at: fileURL)
            debugLog("[PairingFile] Deleted \(mode.rawValue) pairing file: \(fileURL.path)")
        }
        // a deliberate delete must not be undone by the Keychain restore on next launch
        PairingRecoveryService.shared.removeBackup(fileName: PairingRecoveryService.shared.fileName(for: mode))
        if mode == persistedActiveProtocol {
            persistedActiveProtocol = nil
        }
    }

    func resetAllPairingFiles() {
        let fm = FileManager.default
        let files = [
            AppConstants.Pairing.lockdownPairingFileName,
            AppConstants.Pairing.remotePairingFileName,
            AppConstants.Pairing.legacyPairingFileName
        ]
        for name in files {
            let path = fm.documentsDirectory.appendingPathComponent(name)
            if fm.fileExists(atPath: path.path) {
                try? fm.removeItem(at: path)
            }
        }
        PairingRecoveryService.shared.removeAllBackups()
        UserDefaults.standard.isPairingReset = true
        persistedActiveProtocol = nil
        debugLog("[PairingFile] Reset all pairing files.")
    }
}
