# Áp overlay PiperOS IPA vào fork SideStore

Hướng dẫn từng bước cho Phi: fork SideStore về tài khoản GitHub **Phi574**, chép
lớp overlay này vào, build IPA fakesign bằng GitHub Actions (không cần Mac),
tải artifact về để iloader/Installer ký cài lần đầu.

> **Trạng thái thật, nói thẳng trước:** overlay này **chưa từng được build**.
> Máy soạn overlay không có `swiftc`/Xcode nên code Swift mới chỉ kiểm chứng
> tĩnh (cân bằng ngoặc, import, đường dẫn). Lần chạy Actions đầu tiên chính là
> lần biên dịch thật đầu tiên — có lỗi thì đọc log và sửa, đừng coi là hỏng dự án.
>
> **Giữ nguyên ở bản đầu:** tên nội bộ `SideStore`, `PRODUCT_NAME`,
> bundle ID `com.SideStore.SideStore`. iloader nhận diện app để đặt pairing
> file bằng tên hiển thị trong danh sách cứng; đổi tên/bundle ID sớm là gãy
> bước ghép cặp. Đổi thương hiệu để giai đoạn sau, khi Installer riêng đã
> nhận diện được tên mới (xem `../PLAN.md`, `../RESEARCH.md` mục 3).
>
> **Giấy phép:** SideStore là AGPL-3.0. Giữ repo fork công khai, giữ nguyên
> LICENSE/thông báo bản quyền của upstream và từng submodule. Nếu sau này
> đóng góp ngược lên upstream: đọc `AGENTS.md` của upstream trước — họ có quy
> tắc riêng về khai báo dùng LLM và cấm đăng tự động lên GitHub của họ.
>
> **An toàn:** không bao giờ đưa mật khẩu Apple ID vào GitHub (kể cả secrets
> của Actions). Mật khẩu chỉ nhập trong iloader/Installer trên máy của Phi.

## 1. Cấu trúc overlay → vị trí trong fork

Chép **nội dung** của `overlay-ios/` đè lên thư mục gốc của fork (không chép
cả thư mục `overlay-ios` vào trong), theo bảng này:

| Trong overlay | Đích trong fork | Ghi chú |
|---|---|---|
| `.github/workflows/piperos-build.yml` | `.github/workflows/piperos-build.yml` | Workflow build của PiperOS |
| `SideStore/PiperOS/PiperTheme.swift` | `SideStore/PiperOS/PiperTheme.swift` | Theme sáng/tối/hệ thống |
| `SideStore/PiperOS/IPACompatibility/*.swift` (5 file) | `SideStore/PiperOS/IPACompatibility/` | Module kiểm tra + `CompatibilityView.swift` |
| `compat-module/` (Package.swift, Sources, Tests) | `compat-module/` ở gốc repo | Bản Swift Package để CI chạy XCTest; **không** thêm vào Xcode target |
| `vi.lproj/Localizable.strings` | **`AltStore/vi.lproj/Localizable.strings`** | Ngoại lệ duy nhất: phải nằm trong thư mục `AltStore/` mới vào bundle app |
| `APPLY.md` | Không bắt buộc; muốn lưu thì đổi tên `PIPEROS-APPLY.md` ở gốc | Tài liệu này |

Hai bản sao của module compat (trong app và trong `compat-module/`) phải
giống hệt nhau ở 4 file logic; workflow có bước `diff` đối chiếu và sẽ báo
lỗi nếu lệch. Sửa logic thì sửa cả hai nơi (hoặc sửa ở `compat-module/` rồi
chép sang `SideStore/PiperOS/IPACompatibility/`, giữ nguyên `CompatibilityView.swift`
chỉ có phía app).

## 2. Thêm file vào Xcode target — tin tốt: gần như không phải sửa project

Project upstream hiện tại (`AltStore.xcodeproj`, objectVersion 71) dùng
**synchronized folder** (`PBXFileSystemSynchronizedRootGroup`): các thư mục
`AltStore/`, `SideStore/`, `Shared/` tự đồng bộ vào target chính `SideStore`.
Nghĩa là:

- Chép `SideStore/PiperOS/**.swift` vào đúng chỗ là Xcode/CI **tự nhận** vào
  target `SideStore` (Compile Sources), không cần kéo thả, không cần sửa
  `project.pbxproj` cho code Swift. Các `membershipExceptions` hiện có chỉ
  loại trừ vài file cụ thể của upstream, không đụng thư mục `PiperOS/`.
- `AltStore/vi.lproj/Localizable.strings` cũng tự vào Resources theo cùng cơ
  chế, **nhưng** project hiện chỉ khai `knownRegions = (en, Base)`. Phải thêm
  `vi` thì bản dịch mới được đóng gói/nhận diện. Hai cách:
  - Có Mac/Xcode: mở project → chọn project `AltStore` → tab Info →
    Localizations → bấm `+` → Vietnamese (vi). Xcode tự sửa pbxproj.
  - Không có Mac: sửa tay **một chỗ duy nhất** trong
    `AltStore.xcodeproj/project.pbxproj`, trong khối `PBXProject`:
    ```diff
     			knownRegions = (
     				en,
     				Base,
    +				vi,
     			);
    ```
    Rủi ro thấp (một dòng), nhưng vẫn commit riêng để dễ hoàn tác nếu CI báo
    project lỗi. Kiểm tra sau khi sửa: diff trên GitHub chỉ đúng một dòng thêm.
- `compat-module/` nằm ngoài mọi synchronized folder nên không lọt vào app;
  đừng kéo nó vào Xcode target.

Nếu sau này upstream bỏ synchronized folder (quay lại group thường) thì mới
cần thêm reference tay: kéo thư mục `PiperOS` vào Xcode, chọn "Create groups",
chỉ tick target `SideStore` (không tick AltWidgetExtension/SideBackup), và
kiểm tra file `.swift` nằm trong Build Phases → Compile Sources, file
`.strings` nằm trong Copy Bundle Resources. Sửa pbxproj tay kiểu cũ (thêm
PBXBuildFile + PBXFileReference + group children + build phase, ID 24 ký tự
hex duy nhất) là đường cuối cùng: sai một ID trùng là project không mở được.

## 3. Điểm móc cần sửa tay trong code upstream (tối thiểu, từng chỗ một)

Overlay cố ý **không** sửa code upstream sẵn; các điểm móc dưới đây áp tay
khi fork, mỗi chỗ một commit nhỏ để merge upstream về sau ít xung đột.
Thứ tự khuyên làm: build xanh bản gốc trước (mục 4, bước chạy workflow khi
chưa móc gì), rồi mới móc từng điểm và build lại.

### 3.1 Theme sáng/tối/hệ thống

1. `AltStore/SceneDelegate.swift`: ngay sau khi window được tạo/gán
   `windowScene`, thêm:
   ```swift
   PiperThemeStore.applySavedTheme(to: window)
   ```
   (Tên biến window theo code thật trong file; kiểm tra trước khi dán.)
2. Màn hình Cài đặt (`AltStore/Settings/SettingsViewController.swift` hoặc
   SwiftUI settings trong `SideStore/Views/Settings/`): nhúng bộ chọn theme.
   Với SwiftUI: `PiperThemePickerView(store: themeStore)` và ở gốc view thêm
   `.piperPreferredColorScheme(themeStore.mode)`. Với UIKit: một hàng
   segmented control gọi `themeStore.mode = ...`; store tự lưu UserDefaults
   và áp cho mọi window.
3. Kiểm chứng trên máy: đổi Sáng/Tối/Hệ thống thấy đổi ngay không cần mở lại
   app; tắt mở lại app vẫn nhớ lựa chọn.

### 3.2 Kiểm tra tương thích IPA

- Chỗ móc đúng theo thiết kế: trong pipeline cài đặt
  (`SideStore/Core/Operations/PipelineOperations/`), **sau**
  `VerifyAppOperation`, **trước** `FetchProvisioningProfilesOperation` — IPA
  không tương thích bị chặn trước khi đốt App ID trong hạn 10 App ID/7 ngày.
- Hoặc chạy ngay khi chọn file IPA từ Files (ứng viên:
  `SideStore/DeepLinks/FileImportHandler.swift` — kiểm tra luồng thật trước
  khi móc) để báo cáo tức thì, rồi mới vào pipeline.
- Luồng dữ liệu mẫu:
  ```swift
  let contents = try IPAArchiveReader.read(ipaData: ipaData)
  let report = IPACompatibilityChecker.check(
      infoPlist: contents.infoPlist,
      executableData: contents.executableData,
      extensionCount: contents.extensionCount,
      hasWatchApp: contents.hasWatchApp,
      entitlements: nil, // điền khi lấy được entitlement gốc từ SideSign
      device: DeviceProfile() // mặc định iPad Gen 9 / iPadOS 27.4; nên đọc từ máy thật khi tích hợp
  )
  // Hiện CompatibilityView(report:onInstall:onCancel:); nút Cài tự khóa khi có mục ✗.
  ```
- `DeviceProfile` mặc định đang cứng theo iPad Gen 9 của Phi. Khi tích hợp
  thật nên điền từ máy hiện tại (phiên bản OS, model, số app đã cài, App ID
  đã dùng) thay vì để mặc định.

### 3.3 Việt hoá màn hình chính

Repo upstream chưa có `.lproj` nào, chuỗi đang cứng trong SwiftUI/UIKit.
`Localizable.strings` dùng khóa là chuỗi tiếng Anh gốc nên chỉ cần bọc dần:

- UIKit: `NSLocalizedString("My Apps", comment: "")` thay cho `"My Apps"`.
- SwiftUI: `Text("Settings")` đã tự tra Localizable.strings qua
  `LocalizedStringKey`; chuỗi trong biến/`String` thường thì bọc
  `String(localized: "Refresh")` (iOS 15+) hoặc `NSLocalizedString`.
- Ưu tiên theo thứ tự: tiêu đề tab trong `AltStore/TabBarController.swift`
  (Trang chủ/Ký IPA/Ứng dụng/Cài đặt theo demo — lưu ý tab gốc là
  Browse/My Apps/News/Settings, đổi cấu trúc tab là việc riêng, cẩn thận
  luồng AppManager gắn với Sources), rồi `AltStore/My Apps/`,
  `AltStore/Settings/`, các nút Làm mới/Chứng chỉ.
- Đừng dịch ồ ạt toàn repo một lần: xung đột merge upstream rất đau. Mỗi màn
  hình một commit.
- Kiểm chứng: đổi ngôn ngữ máy sang Tiếng Việt, mở app xem chuỗi đã đổi;
  chuỗi nào còn tiếng Anh là chưa bọc hoặc khóa không khớp từng ký tự.

## 4. Phi bấm trên GitHub: fork → bật Actions → chép overlay → chạy → tải IPA

1. **Fork:** vào `https://github.com/SideStore/SideStore` → nút **Fork** →
   Owner chọn **Phi574**, giữ tên repo `SideStore` (đổi tên repo thì được,
   nhưng giữ nguyên cho dễ đối chiếu upstream), để **Public** (repo công khai
   được miễn phí phút Actions macOS và hợp AGPL) → **Create fork**.
   Nhánh mặc định của upstream là `develop`; nếu hộp thoại có tùy chọn
   "Copy the develop branch only" thì giữ nguyên cũng đủ.
2. **Bật Actions:** trong repo fork → tab **Actions** → bấm nút bật workflow
   ("I understand my workflows, enable them" hoặc tương đương). Fork mặc định
   tắt Actions và tắt workflow theo lịch; chưa bật là không chạy gì cả.
3. **Tắt workflow upstream không cần** (khuyên làm để đỡ tốn phút và tránh
   lỗi vì thiếu secret của upstream): tab Actions → chọn từng workflow
   Nightly/Alpha/Stable/PR/Triage → nút `...` ở góc phải → **Disable
   workflow**. Chỉ giữ **PiperOS IPA Build** sau khi chép overlay. (Workflow
   upstream có bước deploy/release cần secret riêng của họ; trên fork sẽ lỗi
   hoặc chạy thừa mỗi lần push.)
4. **Chép overlay vào fork.** Hai cách:
   - **Qua web (không cần cài gì):** trong repo fork → **Add file → Upload
     files** → kéo thả các thư mục/file của overlay theo bảng mục 1 (kéo cả
     thư mục giữ được cấu trúc; riêng `vi.lproj` phải kéo vào trong thư mục
     `AltStore/` — mở thư mục `AltStore` trước rồi mới Upload). Thư mục
     `.github` ẩn trên máy có thể khó kéo; cách chắc chắn: **Add file →
     Create new file**, gõ đường dẫn `.github/workflows/piperos-build.yml`
     (gõ dấu `/` GitHub tự tạo thư mục) rồi dán nội dung file. Commit thẳng
     vào nhánh `develop`.
   - **Qua git trên PC (nhanh và ít sai đường dẫn hơn):**
     ```bash
     git clone https://github.com/Phi574/SideStore.git
     cd SideStore
     # chép nội dung overlay-ios/ đè lên đây theo bảng mục 1
     # (vi.lproj -> AltStore/vi.lproj), sửa knownRegions thêm vi
     git add -A
     git commit -m "PiperOS overlay: theme, compat check, vi localization, CI"
     git push
     ```
     Không cần clone submodule trên PC nếu chỉ chép overlay; CI tự lấy
     submodule đệ quy khi build.
5. **Chạy workflow:** tab **Actions** → **PiperOS IPA Build** → **Run
   workflow** → Branch `develop`, cấu hình `Release`, giữ tick chạy XCTest →
   **Run workflow**. (Push thay đổi trong `SideStore/PiperOS/**`,
   `compat-module/**`, `AltStore/vi.lproj/**` cũng tự chạy.)
   Hai job: `compat-tests` (XCTest module compat) chạy trước, `build`
   (`make build` → `make fakesign` → `make ipa`) chạy sau khi test đạt.
6. **Tải artifact:** mở lần chạy đã xanh → mục **Artifacts** ở cuối trang →
   tải `PiperOS-IPA-<số lần chạy>` (file zip chứa `SideStore.ipa`).
   Artifact giữ 14 ngày theo cấu hình workflow. Đây là IPA **fakesign**:
   chưa cài trực tiếp được, đưa cho iloader/Installer ký bằng Apple ID phụ
   của Phi ở lần cài đầu (cáp USB + Trust + Chế độ nhà phát triển, xem
   `../RESEARCH.md` mục 6 và checklist giai đoạn 0).
7. **Lần đầu nên chạy hai nấc:** (a) chỉ chép workflow, chưa chép code
   PiperOS → build bản gốc để chứng minh CI/runner xanh (workflow sẽ cảnh báo
   "chưa thấy overlay" nhưng vẫn build; job test tự bỏ qua khi chưa có
   `compat-module/`). (b) chép đủ overlay + `knownRegions` → chạy lại.
   Gãy ở nấc nào biết ngay lỗi thuộc CI hay thuộc code overlay.

## 5. Lỗi thường gặp ở lần chạy đầu

| Triệu chứng trong log | Nguyên nhân khả nghi | Cách xử lý |
|---|---|---|
| Lỗi SDK/API không tồn tại, project không mở được, Swift version | Workflow đã ghim `xcode-27` + Xcode 27.2 khớp upstream hiện tại | Kiểm tra upstream có đổi runner/Xcode mới hơn không, cập nhật `runs-on` và `XCODE_VERSION` trong `piperos-build.yml` cho khớp, chạy lại |
| `ldid: command not found` | Bước cài ldid lỗi/bị bỏ | Kiểm tra bước "Cài ldid (ký giả...)" trong log; chạy lại workflow |
| Thiếu `Minimuxer`/`SideSign`, package không resolve | Submodule chưa lấy | Workflow đã đặt `submodules: recursive`; kiểm tra fork còn `.gitmodules` và hai submodule trong `Dependencies/` không bị xóa khi chép overlay |
| Job `compat-tests` đỏ, `build` bị bỏ qua | XCTest fail hoặc hai bản sao module lệch nhau | Đọc log bước `diff`/`swift test`; đồng bộ lại hai bản sao như mục 1 |
| Build xanh nhưng app không có theme/việt hoá | Chưa móc điểm 3.1/3.3, hoặc thiếu `vi` trong `knownRegions`, hoặc `vi.lproj` đặt sai chỗ (phải ở `AltStore/vi.lproj/`) | Áp từng điểm móc, build lại, kiểm chứng trên máy |
| Artifact không có / hết hạn | Lần chạy đỏ ở bước trước, hoặc quá 14 ngày | Chạy lại workflow rồi tải ngay |
| IPA tải về bấm cài trực tiếp không được | Đúng bản chất fakesign | Ký cài bằng iloader/Installer bằng Apple ID phụ, không phải lỗi build |

## 6. Kiểm chứng đã chạy khi soạn overlay (và chưa chạy)

Đã chạy trên máy soạn (Linux, không có Xcode/swiftc):

- `yaml.safe_load` parse `piperos-build.yml` thành công; kiểm tra cấu trúc
  job/step/runner bằng script.
- Cân bằng ngoặc `{}`/`()`/`[]` cho mọi file Swift trong overlay; rà import
  (Foundation/Compression/SwiftUI/UIKit/Combine/XCTest) hợp lý theo nền tảng.
- Đối chiếu 4 file logic compat trong app với `compat-module/` gốc: giống hệt.
- Kiểm tra mọi đường dẫn tham chiếu trong workflow/APPLY tồn tại trong overlay
  hoặc đúng vị trí đích trong fork theo khảo sát tĩnh.

Chưa chạy được, chờ CI/máy thật:

- Biên dịch Swift (cả module compat lẫn `PiperTheme`/`CompatibilityView`) và
  XCTest — lần chạy Actions đầu tiên mới biết.
- Build IPA thật, cài lên iPad, tự làm mới 7 ngày — giai đoạn 0/1 theo PLAN.md.
- Theme/việt hoá hiển thị thật — chỉ sau khi áp điểm móc mục 3 và cài bản build.
