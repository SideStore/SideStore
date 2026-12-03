//
//  TabBarController.swift
//  AltStore
//
//  Created by Riley Testut on 9/19/19.
//  Copyright © 2019 Riley Testut. All rights reserved.
//

@preconcurrency import UIKit

extension TabBarController
{
    private enum Tab: Int, CaseIterable
    {
        case news
        case sources
        case browse
        case myApps
        case settings
    }
}

final class TabBarController: UITabBarController
{
    private var initialSegue: (identifier: String, sender: Any?)?
    
    private var _viewDidAppear = false
    
    private var sourcesViewController: SourcesViewController?
    #if os(iOS)
    private var workspace: ReStoreWorkspaceViewController?
    #endif
    
    required init?(coder aDecoder: NSCoder)
    {
        super.init(coder: aDecoder)
        
        NotificationCenter.default.addObserver(self, selector: #selector(TabBarController.importApp(_:)), name: AppDelegate.importAppDeepLinkNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(TabBarController.presentSources(_:)), name: AppDelegate.addSourceDeepLinkNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(TabBarController.openErrorLog(_:)), name: ToastView.openErrorLogNotification, object: nil)
    }
    
    override func viewDidLoad() 
    {
        super.viewDidLoad()
        debugLog("[TabBarController] viewDidLoad()")
        
        let controllers = self.viewControllers ?? []
        if controllers.indices.contains(Tab.browse.rawValue) {
            controllers[Tab.browse.rawValue].tabBarItem.image = UIImage(systemName: "bag")
        }
        if controllers.indices.contains(Tab.sources.rawValue) {
            let navigation = controllers[Tab.sources.rawValue] as? UINavigationController
            self.sourcesViewController = navigation?.viewControllers.first as? SourcesViewController
        }
        #if os(iOS)
        let workspace = ReStoreWorkspaceViewController(controllers: controllers)
        self.workspace = workspace
        self.setViewControllers([workspace], animated: false)
        self.tabBar.isHidden = true
        #endif
    }
    
    override func viewDidAppear(_ animated: Bool)
    {
        super.viewDidAppear(animated)
        debugLog("[TabBarController] viewDidAppear() — TabBarController is now visible")
        
        _viewDidAppear = true
        
        if let (identifier, sender) = self.initialSegue
        {
            self.initialSegue = nil
            self.performSegue(withIdentifier: identifier, sender: sender)
        }
    }

    #if os(iOS)
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        tabBar.isHidden = true
    }
    #endif
    
    override func performSegue(withIdentifier identifier: String, sender: Any?)
    {
        guard _viewDidAppear else {
            self.initialSegue = (identifier, sender)
            return
        }
        
        super.performSegue(withIdentifier: identifier, sender: sender)
    }
}

extension TabBarController
{
    @objc func presentSources(_ sender: Any)
    {
        loadViewIfNeeded()
        if let presentedViewController = self.presentedViewController
        {
            presentedViewController.dismiss(animated: true) {
                self.presentSources(sender)
            }
            
            return
        }
                
        if let notification = (sender as? Notification), let sourceURL = notification.userInfo?[AppDelegate.addSourceDeepLinkURLKey] as? URL
        {
            self.sourcesViewController?.deepLinkSourceURL = sourceURL
        }
        
        #if os(iOS)
        self.workspace?.select(Tab.sources.rawValue)
        #else
        self.selectedIndex = Tab.sources.rawValue
        #endif
    }
}

private extension TabBarController
{
    @objc func importApp(_ notification: Notification)
    {
        loadViewIfNeeded()
        #if os(iOS)
        self.workspace?.select(Tab.myApps.rawValue)
        #else
        self.selectedIndex = Tab.myApps.rawValue
        #endif
    }

    @objc func openErrorLog(_ notification: Notification)
    {
        loadViewIfNeeded()
        #if os(iOS)
        self.workspace?.select(Tab.settings.rawValue)
        #else
        self.selectedIndex = Tab.settings.rawValue
        #endif
    }
}
