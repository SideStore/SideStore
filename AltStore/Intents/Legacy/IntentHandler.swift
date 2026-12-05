//
//  IntentHandler.swift
//  AltStore
//
//  Created by Riley Testut on 7/6/20.
//  Copyright © 2020 Riley Testut. All rights reserved.
//

#if !os(tvOS)
@preconcurrency import UIKit
import Foundation

final class IntentHandler: NSObject, RefreshAllIntentHandling
{
    private let queue = DispatchQueue(label: "io.sidestore.IntentHandler")
    
    private var completionHandlers = [RefreshAllIntent: (RefreshAllIntentResponse) -> Void]()
    private var queuedResponses = [RefreshAllIntent: RefreshAllIntentResponse]()
    
    private var operations = [RefreshAllIntent: BackgroundRefreshAppsOperation]()
    
    func confirm(intent: RefreshAllIntent, completion: @escaping (RefreshAllIntentResponse) -> Void)
    {
        // Refreshing apps usually, but not always, completes within alotted time.
        // As a workaround, we'll start refreshing apps in confirm() so we can
        // take advantage of some extra time before starting handle() timeout timer.

        self.completionHandlers[intent] = { (response) in
            if response.code != .ready
            {
                // Operation finished before confirmation "timeout".
                // Cache response to return it when handle() is called.
                self.queuedResponses[intent] = response
            }
            
            completion(RefreshAllIntentResponse(code: .ready, userActivity: nil))
        }
        
        // Give ourselves 9 extra seconds before starting handle() timeout timer.
        // 10 seconds or longer results in timeout regardless.
        self.queue.asyncAfter(deadline: .now() + 8.0) {
            Task {
                if await isMinimuxerReady().isSuccess {
                    self.finish(intent, response: RefreshAllIntentResponse(code: .success, userActivity: nil))
                } else {
                    self.finish(intent, response: RefreshAllIntentResponse(code: .failure, userActivity: nil))
                }
            }
        }
        
        Task<Void, Never>.detached(priority: .userInitiated) {
            do
            {
                try await DatabaseManager.shared.start()
                self.finish(intent, response: RefreshAllIntentResponse(code: .ready, userActivity: nil))
                self.refreshApps(intent: intent)
            }
            catch
            {
                self.finish(intent, response: RefreshAllIntentResponse.failure(localizedDescription: error.localizedDescription))
            }
        }
    }
    
    func handle(intent: RefreshAllIntent, completion: @escaping (RefreshAllIntentResponse) -> Void)
    {
        self.completionHandlers[intent] = { (response) in
            // Ignore .ready response from confirm() timeout.
            guard response.code != .ready else { return }
            completion(response)
        }

        if let response = self.queuedResponses[intent]
        {
            self.queuedResponses[intent] = nil
            self.finish(intent, response: response)
        }
        else
        {
            self.queue.asyncAfter(deadline: .now() + 7.0) {
                if let operation = self.operations[intent]
                {
                    // We took too long to finish and return the final result,
                    // so we'll now present a normal notification when finished.
                    operation.presentsFinishedNotification = true
                    Task {
                        if await isMinimuxerReady().isSuccess {
                            self.finish(intent, response: RefreshAllIntentResponse(code: .success, userActivity: nil))
                        } else {
                            self.finish(intent, response: RefreshAllIntentResponse(code: .failure, userActivity: nil))
                        }
                    }
                }
                
                self.finish(intent, response: RefreshAllIntentResponse(code: .inProgress, userActivity: nil))
            }
        }
    }
}

private extension IntentHandler
{
    func finish(_ intent: RefreshAllIntent, response: RefreshAllIntentResponse)
    {
        self.queue.async {
            if let completionHandler = self.completionHandlers[intent]
            {
                self.completionHandlers[intent] = nil
                completionHandler(response)
            }
            else if response.code != .ready && response.code != .inProgress
            {
                // Queue response in case refreshing finishes after confirm() but before handle().
                self.queuedResponses[intent] = response
                DispatchQueue.main.async {
                    UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
                }
            }
        }
    }
    
    func refreshApps(intent: RefreshAllIntent)
    {
        // NSManagedObjects don't retain their context. If `context` is deallocated when this
        // method returns, the fetched InstalledApps lose their backing store and every
        // property (e.g. bundleIdentifier) reads as empty, so the refresh fails with
        // "Could not locate signing certificate for ''". Keep the context alive until the
        // refresh finishes by capturing it in the completion handler.
        let context = DatabaseManager.shared.persistentContainer.newBackgroundContext()
        var installedApps: [InstalledApp] = []
        context.performAndWait {
            installedApps = InstalledApp.fetchAppsForRefreshingAll(in: context)
        }
        let operation = try? AppManager.shared.backgroundRefresh(installedApps, presentsNotifications: false) { (result) in
            withExtendedLifetime(context) {}

            do
            {
                let results = try result.get()
                
                for (_, result) in results
                {
                    guard case let .failure(error) = result else { continue }
                    throw error
                }
                
                self.finish(intent, response: RefreshAllIntentResponse(code: .success, userActivity: nil))
                // This completion handler runs on a Swift concurrency thread; UIKit must be called on main.
                DispatchQueue.main.async {
                    UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
                }
            }
            catch OperationError.noInstalledApps
            {
                self.finish(intent, response: RefreshAllIntentResponse(code: .success, userActivity: nil))
                DispatchQueue.main.async {
                    UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
                }
            }
            catch let error as NSError
            {
                debugLog("Failed to refresh apps in background. \(error)")
                self.finish(intent, response: RefreshAllIntentResponse.failure(localizedDescription: error.localizedFailureReason ?? error.localizedDescription))
            }
            
            self.operations[intent] = nil
        }
        
        self.operations[intent] = operation
    }
}
#endif
