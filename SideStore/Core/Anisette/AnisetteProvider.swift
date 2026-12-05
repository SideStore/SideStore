//
//  AnisetteProvider.swift
//  SideStore
//
//  Created by Magesh K on 8/9/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation
import SideSign

enum AnisetteProvider {
    static func fetch(handler: AnisetteServerHandler? = nil) async throws -> ALTAnisetteData {
        if UserDefaults.standard.useOnDeviceAnisette {
            debugLog("[AnisetteProvider] Fetching anisette via On-Device Anisette (ODA)...")
            do {
                return try await OnDeviceAnisetteManager.shared.fetchAnisetteData()
            } catch {
                // On-device anisette provisioning is currently broken on Apple's side
                // (-45063 / -22410 / "Apple PTM/TK endpoint returned HTTP 401";
                // upstream issues #1745 and #1790). Fall back to the configured
                // remote anisette servers instead of failing sign-in outright.
                debugLog("[AnisetteProvider] ODA fetch failed (\(error.localizedDescription)); falling back to remote anisette servers...")
            }
        }
        debugLog("[AnisetteProvider] Fetching anisette via remote server...")
        return try await fetchRemote(handler: handler)
    }

    private static func fetchRemote(handler: AnisetteServerHandler? = nil) async throws -> ALTAnisetteData {
        var serverUrlStrings = await AnisetteServersManager.shared.getActiveServerURLs()
        if serverUrlStrings.isEmpty {
            // No local server list yet (the daily sync is skipped while On-Device
            // Anisette is on). Seed it once from the default source so the remote
            // path has servers to try.
            debugLog("[AnisetteProvider] No anisette servers configured locally; syncing from default source...")
            _ = try? await AnisetteServersManager.shared.syncWithRemote()
            serverUrlStrings = await AnisetteServersManager.shared.getActiveServerURLs()
        }
        let servers = serverUrlStrings.compactMap { URL(string: $0) }
        guard !servers.isEmpty else {
            throw AnisetteError.noServersConfigured
        }

        let lastServer = UserDefaults.standard.menuAnisetteURL
        let startIndex = servers.firstIndex(where: { $0.absoluteString == lastServer }) ?? 0

        let provider = SideSign.AnisetteDataManager.shared
        let identifier = await AnisetteConfigManager.shared.resolveDeviceIdentifier()
        let headers = await AnisetteConfigManager.shared.makeRequestHeaders()

        func attempt(existingAdiBlob: Data?) async throws -> (ALTAnisetteData, Data?) {
            try await provider.fetchAnisetteDataWithFailover(
                servers: UserDefaults.standard.disableAnisetteRotation ? [servers[startIndex]] : servers,
                startIndex: startIndex,
                identifier: identifier,
                existingAdiBlob: existingAdiBlob,
                headers: headers,
                onError: { error in
                    if let anisetteError = error as? SideSign.AnisetteError,
                       case .outdatedV1Server(let serverURL, _) = anisetteError {
                        if UserDefaults.standard.defaultServerURL == serverURL.absoluteString {
                            return true
                        }
                        if let handler = handler {
                            let shouldContinue = try await handler.warnOutdatedAnisetteServer()
                            if shouldContinue {
                                UserDefaults.standard.defaultServerURL = serverURL.absoluteString
                            }
                            return shouldContinue
                        }
                    }
                    return false
                },
                onSuccess: { successfulServer in
                    UserDefaults.standard.menuAnisetteURL = successfulServer.absoluteString
                    debugLog("[AnisetteProvider] Successfully fetched Anisette data from \(successfulServer.absoluteString)")
                }
            )
        }

        do {
            let existingBlob = AnisetteConfigManager.shared.anisetteAdiBlob.flatMap { Data(base64Encoded: $0) }
            let (anisetteData, newAdiBlob) = try await attempt(existingAdiBlob: existingBlob)
            if let freshBlob = newAdiBlob {
                AnisetteConfigManager.shared.anisetteAdiBlob = freshBlob.base64EncodedString()
            }
            return anisetteData
        } catch {
            // Community-verified remedy for Apple provisioning failures ("Apple PTM/TK
            // endpoint returned HTTP 401", -22410, -45063, -29003; upstream #1745,
            // #1790, #1793): a stale stored adi.pb makes Apple reject the provisioning
            // exchange. Clear it (everything else is kept) and retry exactly once -
            // the automatic equivalent of "Reset adi.pb". Bounded: at most one extra
            // attempt, and only when a stored adi.pb existed and the fetch failed.
            guard AnisetteConfigManager.shared.anisetteAdiBlob != nil else { throw error }
            debugLog("[AnisetteProvider] Anisette fetch failed (\(error.localizedDescription)); clearing stored adi.pb and retrying once...")
            AnisetteConfigManager.shared.anisetteAdiBlob = nil
            let (anisetteData, newAdiBlob) = try await attempt(existingAdiBlob: nil)
            if let freshBlob = newAdiBlob {
                AnisetteConfigManager.shared.anisetteAdiBlob = freshBlob.base64EncodedString()
            }
            return anisetteData
        }
    }
}
