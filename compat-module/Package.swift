// swift-tools-version:5.9
import PackageDescription

// Module kiểm tra tương thích IPA cho PiperOS IPA.
// Độc lập, chỉ dùng Foundation (+ Compression trên Apple platforms cho zip deflate),
// để sau này chép vào SideStore/PiperOS/IPACompatibility/ trong fork SideStore.
let package = Package(
    name: "PiperIPACompat",
    platforms: [.iOS(.v14), .macOS(.v11)],
    products: [.library(name: "PiperIPACompat", targets: ["PiperIPACompat"])],
    targets: [
        .target(name: "PiperIPACompat"),
        .testTarget(name: "PiperIPACompatTests", dependencies: ["PiperIPACompat"]),
    ]
)
