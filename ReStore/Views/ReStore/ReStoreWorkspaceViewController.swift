#if os(iOS)
import UIKit
import SwiftUI

@MainActor
final class ReStoreWorkspaceViewController: UIViewController, UITabBarDelegate {
    // The first five cases match the existing storyboard controller order.
    private enum Screen: Int {
        case news, sources, browse, myApps, settings, signing, library

        var tab: Destination {
            switch self {
            case .news, .sources, .browse: return .discover
            case .myApps: return .apps
            case .settings, .signing: return .settings
            case .library: return .library
            }
        }

        var title: String {
            switch self {
            case .news: return NSLocalizedString("News", comment: "Discover section")
            case .sources: return NSLocalizedString("Sources", comment: "Discover section")
            case .browse: return NSLocalizedString("Browse", comment: "Discover section")
            case .myApps: return NSLocalizedString("My Apps", comment: "Navigation tab")
            case .settings: return NSLocalizedString("Settings", comment: "Settings section")
            case .signing: return NSLocalizedString("Signing", comment: "Settings section")
            case .library: return NSLocalizedString("Library", comment: "Navigation tab")
            }
        }
    }

    private enum Destination: Int, CaseIterable {
        case apps, discover, library, settings

        var title: String {
            switch self {
            case .apps: return Screen.myApps.title
            case .discover: return NSLocalizedString("Discover", comment: "Navigation tab")
            case .library: return Screen.library.title
            case .settings: return Screen.settings.title
            }
        }

        var icons: (normal: String, selected: String) {
            switch self {
            case .apps: return ("square.grid.2x2", "square.grid.2x2.fill")
            case .discover: return ("safari", "safari.fill")
            case .library: return ("square.stack", "square.stack.fill")
            case .settings: return ("gearshape", "gearshape.fill")
            }
        }
    }

    private let controllers: [UIViewController]
    private let content = UIView()
    private let tabBar = UITabBar()
    private let tabBackground = UIView()
    private let sections = UISegmentedControl()
    private var sectionsHeight: NSLayoutConstraint?
    private var sectionScreens: [Screen] = []
    private var currentScreen: Screen?
    private var visibleController: UIViewController?
    private var hasAppeared = false
    private var discoverScreen: Screen = .browse
    private var settingsScreen: Screen = .settings

    private lazy var signingController: UINavigationController = {
        let host = UIHostingController(rootView: SigningView(presentingViewController: self))
        let navigation = UINavigationController(rootViewController: host)
        navigation.navigationBar.prefersLargeTitles = true
        return navigation
    }()

    private lazy var libraryController = UIHostingController(rootView: NavigationView {
        LiveContainerView()
    }.navigationViewStyle(.stack))

    init(controllers: [UIViewController]) {
        self.controllers = controllers
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(controllers:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        configureTabBar()
        configureLayout()

        // Preserve the old preference for users who last opened LiveContainer.
        let wasInLibrary = UserDefaults.standard.integer(forKey: "restore.selectedSection") == 1
        show(wasInLibrary ? .library : .myApps)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        hasAppeared = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        hasAppeared = false
    }

    override var childForStatusBarStyle: UIViewController? { visibleController }

    func select(_ index: Int) {
        guard let screen = Screen(rawValue: index) else { return }
        loadViewIfNeeded()
        show(screen)
    }

    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        guard let tab = Destination(rawValue: item.tag) else { return }
        switch tab {
        case .apps: show(.myApps)
        case .discover: show(discoverScreen)
        case .library: show(.library)
        case .settings: show(settingsScreen)
        }
    }

    private func configureTabBar() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .systemBackground
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.items = Destination.allCases.map { tab in
            let item = UITabBarItem(title: tab.title, image: UIImage(systemName: tab.icons.normal),
                                   selectedImage: UIImage(systemName: tab.icons.selected))
            item.tag = tab.rawValue
            return item
        }
        tabBar.delegate = self
        tabBar.accessibilityIdentifier = "restore.navigation"
        sections.addTarget(self, action: #selector(sectionChanged), for: .valueChanged)
        sections.accessibilityIdentifier = "restore.section"
    }

    private func configureLayout() {
        let sectionHost = UIView()
        tabBackground.backgroundColor = .systemBackground
        [content, sectionHost, tabBackground, tabBar].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        sections.translatesAutoresizingMaskIntoConstraints = false
        sectionHost.clipsToBounds = true
        sectionHost.addSubview(sections)
        let sectionHeight = sectionHost.heightAnchor.constraint(equalToConstant: 0)
        self.sectionsHeight = sectionHeight
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            sectionHeight,
            sectionHost.topAnchor.constraint(equalTo: safe.topAnchor),
            sectionHost.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sectionHost.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sections.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            sections.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            sections.centerYAnchor.constraint(equalTo: sectionHost.centerYAnchor),
            sections.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),

            content.topAnchor.constraint(equalTo: sectionHost.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: tabBar.topAnchor),

            tabBar.heightAnchor.constraint(equalToConstant: 50),
            tabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabBar.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            tabBackground.topAnchor.constraint(equalTo: tabBar.topAnchor),
            tabBackground.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabBackground.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabBackground.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    @objc private func sectionChanged() {
        let index = sections.selectedSegmentIndex
        guard sectionScreens.indices.contains(index) else { return }
        show(sectionScreens[index])
    }

    private func show(_ screen: Screen) {
        guard screen != currentScreen else { return }
        let next: UIViewController
        switch screen {
        case .signing: next = signingController
        case .library: next = libraryController
        default:
            guard controllers.indices.contains(screen.rawValue) else { return }
            next = controllers[screen.rawValue]
        }

        switch screen.tab {
        case .discover: discoverScreen = screen
        case .settings: settingsScreen = screen
        default: break
        }
        currentScreen = screen
        updateNavigation(for: screen)
        replaceContent(with: next)
        UserDefaults.standard.set(screen == .library ? 1 : 0, forKey: "restore.selectedSection")
    }

    private func updateNavigation(for screen: Screen) {
        tabBar.selectedItem = tabBar.items?.first { $0.tag == screen.tab.rawValue }
        let alternatives: [Screen]
        switch screen.tab {
        case .discover: alternatives = [.browse, .sources, .news]
        case .settings: alternatives = [.settings, .signing]
        default: alternatives = []
        }

        if alternatives != sectionScreens {
            sectionScreens = alternatives
            sections.removeAllSegments()
            for (index, item) in alternatives.enumerated() {
                sections.insertSegment(withTitle: item.title, at: index, animated: false)
            }
        }
        sections.isHidden = alternatives.isEmpty
        sectionsHeight?.constant = alternatives.isEmpty ? 0 : 56
        sections.selectedSegmentIndex = alternatives.firstIndex(of: screen) ?? UISegmentedControl.noSegment
    }

    private func replaceContent(with next: UIViewController) {
        let previous = visibleController
        previous?.willMove(toParent: nil)
        addChild(next)
        if hasAppeared {
            previous?.beginAppearanceTransition(false, animated: false)
            next.beginAppearanceTransition(true, animated: false)
        }
        previous?.view.removeFromSuperview()
        next.view.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(next.view)
        NSLayoutConstraint.activate([
            next.view.topAnchor.constraint(equalTo: content.topAnchor),
            next.view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            next.view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            next.view.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        if hasAppeared {
            previous?.endAppearanceTransition()
            next.endAppearanceTransition()
        }
        previous?.removeFromParent()
        next.didMove(toParent: self)
        visibleController = next
        setNeedsStatusBarAppearanceUpdate()
    }
}
#endif
