#if os(iOS)
import UIKit
import SwiftUI

@MainActor
enum ReStoreBrand {
    static let actionFill = UIColor(red: 0.14, green: 0.29, blue: 0.78, alpha: 1)

    static let cobalt = UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.66, green: 0.74, blue: 1.0, alpha: 1)
        }
        return UIColor(red: 0.14, green: 0.29, blue: 0.78, alpha: 1)
    }

    static let cobaltWash = UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.15, green: 0.20, blue: 0.37, alpha: 1)
        }
        return UIColor(red: 0.90, green: 0.93, blue: 1.0, alpha: 1)
    }

    // Brand accent from the original monogram. Used against the dark hero surface.
    static let mint = Color(red: 0.44, green: 0.94, blue: 0.85)
    static let navy = Color(red: 0.06, green: 0.10, blue: 0.23)
    static let deepBlue = Color(red: 0.11, green: 0.23, blue: 0.55)

    static var mark: UIImage? {
        UIImage(named: "ReStore")?.withRenderingMode(.alwaysOriginal)
            ?? UIImage(systemName: "r.square.fill")
    }
}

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
            case .library: return NSLocalizedString("ReContainer", comment: "Navigation tab")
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
            case .library: return ("shippingbox", "shippingbox.fill")
            case .settings: return ("gearshape", "gearshape.fill")
            }
        }
    }

    private let controllers: [UIViewController]
    private let content = UIView()
    private let brandHeader = UIStackView()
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

    private lazy var libraryController: UIHostingController<ReContainerRootView> =
        UIHostingController(rootView: ReContainerRootView())

    init(controllers: [UIViewController]) {
        self.controllers = controllers
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(controllers:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        view.tintColor = ReStoreBrand.cobalt
        configureBrandHeader()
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

    private func configureBrandHeader() {
        let mark = UIImageView(image: ReStoreBrand.mark)
        mark.translatesAutoresizingMaskIntoConstraints = false
        mark.contentMode = .scaleAspectFit
        mark.layer.cornerRadius = 7
        mark.clipsToBounds = true
        mark.isAccessibilityElement = false
        NSLayoutConstraint.activate([
            mark.widthAnchor.constraint(equalToConstant: 28),
            mark.heightAnchor.constraint(equalToConstant: 28)
        ])

        let wordmark = UILabel()
        wordmark.text = "ReStore"
        wordmark.font = UIFontMetrics(forTextStyle: .headline).scaledFont(
            for: .systemFont(ofSize: 17, weight: .heavy)
        )
        wordmark.adjustsFontForContentSizeCategory = true
        wordmark.textColor = ReStoreBrand.cobalt
        wordmark.accessibilityTraits.insert(.header)

        brandHeader.axis = .horizontal
        brandHeader.alignment = .center
        brandHeader.spacing = 9
        brandHeader.isLayoutMarginsRelativeArrangement = true
        brandHeader.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0)
        brandHeader.addArrangedSubview(mark)
        brandHeader.addArrangedSubview(wordmark)
        brandHeader.addArrangedSubview(UIView())
    }

    private func configureTabBar() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .systemBackground
        tabBar.tintColor = ReStoreBrand.cobalt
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
        sections.selectedSegmentTintColor = ReStoreBrand.cobaltWash
        sections.setTitleTextAttributes([.foregroundColor: ReStoreBrand.cobalt], for: .selected)
        sections.addTarget(self, action: #selector(sectionChanged), for: .valueChanged)
        sections.accessibilityIdentifier = "restore.section"
    }

    private func configureLayout() {
        let sectionHost = UIView()
        tabBackground.backgroundColor = .systemBackground
        [content, brandHeader, sectionHost, tabBackground, tabBar].forEach {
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
            brandHeader.topAnchor.constraint(equalTo: safe.topAnchor),
            brandHeader.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            brandHeader.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
            sectionHost.topAnchor.constraint(equalTo: brandHeader.bottomAnchor),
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
private struct ReContainerRootView: View {
    var body: some View {
        NavigationView {
            LiveContainerView()
        }
        .navigationViewStyle(.stack)
    }
}
#endif
