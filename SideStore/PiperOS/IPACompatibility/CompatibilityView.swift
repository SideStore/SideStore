// CompatibilityView.swift — PiperOS IPA
// Màn hình báo cáo kiểm tra tương thích IPA: danh sách ✓ / ⚠ / ✗ tiếng Việt,
// nút Cài chỉ bật khi không có mục chặn (report.isInstallable).
//
// File này chỉ nằm trong app (không nằm trong compat-module package) vì nó
// dùng SwiftUI; logic kiểm tra thuần nằm ở các file cùng thư mục
// (CompatibilityReport / IPACompatibilityChecker / MachOInspector /
// IPAArchiveReader) và được test bằng XCTest qua compat-module trên CI.
// Không import PiperIPACompat ở đây: khi chép vào fork, các file này thuộc
// cùng target SideStore nên dùng trực tiếp, không qua module riêng.
//
// Điểm móc: hiện màn hình này ngay khi Phi chọn file IPA, hoặc trong pipeline
// sau VerifyAppOperation và trước FetchProvisioningProfilesOperation để IPA
// không tương thích không đốt App ID (xem APPLY.md).

import SwiftUI

public struct CompatibilityView: View {
    private let report: CompatibilityReport
    private let onInstall: (() -> Void)?
    private let onCancel: (() -> Void)?

    /// - Parameters:
    ///   - report: kết quả từ IPACompatibilityChecker.check(...).
    ///   - onInstall: bấm khi Phi đồng ý cài (chỉ bấm được khi không có mục ✗).
    ///   - onCancel: bấm khi Phi hủy. Truyền nil nếu màn hình tự đóng bằng nút quay lại.
    public init(report: CompatibilityReport,
                onInstall: (() -> Void)? = nil,
                onCancel: (() -> Void)? = nil) {
        self.report = report
        self.onInstall = onInstall
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(report.appName)
                            .font(.headline)
                        Text("Phiên bản \(report.version) · \(report.bundleID)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Text(report.summaryVietnamese)
                            .font(.subheadline)
                            .foregroundColor(summaryColor)
                        Text("Sẽ tốn \(report.appIDCost) App ID (hạn 10 App ID / 7 ngày).")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section(header: Text("Kết quả kiểm tra")) {
                    ForEach(Array(report.checks.enumerated()), id: \.offset) { _, check in
                        HStack(alignment: .top, spacing: 10) {
                            Text(check.level.symbol)
                                .font(.headline)
                                .foregroundColor(color(for: check.level))
                                .frame(width: 22)
                                .accessibilityLabel(accessibilityLabel(for: check.level))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(check.title)
                                    .font(.body)
                                Text(check.detail)
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .listStyle(.insetGrouped)

            VStack(spacing: 10) {
                Button(action: { onInstall?() }) {
                    Text(report.isInstallable ? "Cài đặt" : "Không cài được — xem mục ✗")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!report.isInstallable || onInstall == nil)

                if onCancel != nil {
                    Button("Hủy", action: { onCancel?() })
                        .frame(maxWidth: .infinity)
                }
            }
            .padding()
        }
        .navigationTitle("Kiểm tra tương thích")
    }

    private var summaryColor: Color {
        if !report.isInstallable { return .red }
        if report.hasWarnings { return .orange }
        return .green
    }

    private func color(for level: CheckLevel) -> Color {
        switch level {
        case .pass: return .green
        case .warning: return .orange
        case .blocked: return .red
        }
    }

    private func accessibilityLabel(for level: CheckLevel) -> String {
        switch level {
        case .pass: return "Đạt"
        case .warning: return "Cảnh báo"
        case .blocked: return "Chặn"
        }
    }
}

#if DEBUG
struct CompatibilityView_Previews: PreviewProvider {
    static var previews: some View {
        let sample = CompatibilityReport(
            appName: "App Mẫu",
            bundleID: "com.example.app",
            version: "1.0",
            checks: [
                CompatibilityCheck(level: .pass, title: "Phiên bản hệ điều hành",
                                   detail: "Cần iOS 15.0 trở lên, máy đang chạy 27.4."),
                CompatibilityCheck(level: .warning, title: "Loại thiết bị",
                                   detail: "App chỉ có bản iPhone, cài lên iPad sẽ chạy dạng phóng to."),
                CompatibilityCheck(level: .blocked, title: "Mã hoá FairPlay",
                                   detail: "IPA chưa giải mã (cryptid = 1), ký lại xong cũng không mở được."),
            ],
            extensionCount: 1
        )
        return NavigationView {
            CompatibilityView(report: sample, onInstall: {}, onCancel: {})
        }
    }
}
#endif
