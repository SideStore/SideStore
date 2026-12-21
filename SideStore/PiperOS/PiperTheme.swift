// PiperTheme.swift — PiperOS IPA
// Theme Sáng / Tối / Hệ thống cho toàn app, ghi nhớ qua UserDefaults.
//
// Điểm móc khi áp overlay (xem APPLY.md):
// 1. AltStore/SceneDelegate.swift: khi tạo window, gọi
//    PiperThemeStore.applySavedTheme(to: window)
// 2. Gốc SwiftUI (nếu có): .piperPreferredColorScheme(themeStore.mode)
// 3. Màn hình Cài đặt: nhúng PiperThemePickerView(store:) để Phi đổi theme.
// Đổi lựa chọn là áp dụng ngay cho mọi window đang mở, không cần khởi động lại.
//
// Giữ nguyên tên nội bộ SideStore và bundle ID gốc ở bản đầu (xem PLAN.md).

#if canImport(UIKit)
import Combine
import SwiftUI
import UIKit

/// Lựa chọn giao diện của người dùng.
public enum PiperThemeMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    /// Nhãn tiếng Việt hiển thị trong Cài đặt.
    public var labelVietnamese: String {
        switch self {
        case .system: return "Hệ thống"
        case .light: return "Sáng"
        case .dark: return "Tối"
        }
    }

    /// Áp cho UIKit: gán vào `window.overrideUserInterfaceStyle`.
    /// `.unspecified` nghĩa là đi theo cài đặt hệ thống của máy.
    public var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Áp cho SwiftUI: truyền vào `.preferredColorScheme(...)`.
    /// `nil` nghĩa là đi theo hệ thống.
    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Giữ lựa chọn theme hiện tại, lưu xuống UserDefaults và áp cho mọi window.
@MainActor
public final class PiperThemeStore: ObservableObject {

    /// Khóa UserDefaults. Đừng đổi tên sau khi đã phát hành, đổi là mất lựa chọn cũ.
    public static let defaultsKey = "piperos.themeMode"

    @Published public var mode: PiperThemeMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: Self.defaultsKey)
            applyToAllWindows()
        }
    }

    public init() {
        let saved = UserDefaults.standard.string(forKey: Self.defaultsKey)
        self.mode = saved.flatMap(PiperThemeMode.init(rawValue:)) ?? .system
    }

    /// Lựa chọn đã lưu, đọc nhanh không cần tạo store (dùng lúc khởi động app).
    public static var savedMode: PiperThemeMode {
        let saved = UserDefaults.standard.string(forKey: defaultsKey)
        return saved.flatMap(PiperThemeMode.init(rawValue:)) ?? .system
    }

    /// Áp theme đã lưu cho một window cụ thể. Gọi trong SceneDelegate
    /// ngay sau khi window được tạo, trước khi hiển thị.
    public static func applySavedTheme(to window: UIWindow) {
        window.overrideUserInterfaceStyle = savedMode.interfaceStyle
    }

    /// Áp theme hiện tại cho mọi window đang mở (đổi là thấy ngay).
    public func applyToAllWindows() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = mode.interfaceStyle
            }
        }
    }
}

public extension View {
    /// Helper cho gốc SwiftUI: `.piperPreferredColorScheme(store.mode)`.
    /// UIKit đã được xử lý bằng overrideUserInterfaceStyle; helper này để
    /// các màn hình SwiftUI độc lập (sheet, preview) đi cùng lựa chọn.
    func piperPreferredColorScheme(_ mode: PiperThemeMode) -> some View {
        preferredColorScheme(mode.colorScheme)
    }
}

/// Bộ chọn theme sẵn sàng nhúng vào màn hình Cài đặt.
public struct PiperThemePickerView: View {
    @ObservedObject private var store: PiperThemeStore

    public init(store: PiperThemeStore) {
        self.store = store
    }

    public var body: some View {
        Picker("Giao diện", selection: $store.mode) {
            ForEach(PiperThemeMode.allCases) { mode in
                Text(mode.labelVietnamese).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Giao diện sáng tối")
    }
}
#endif
