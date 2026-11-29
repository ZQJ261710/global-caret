// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "GlobalCaretMac",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "GlobalCaretMac", targets: ["GlobalCaretMac"])],
    targets: [.executableTarget(name: "GlobalCaretMac"),
              .testTarget(name: "MotionTests", dependencies: ["GlobalCaretMac"])]
)
