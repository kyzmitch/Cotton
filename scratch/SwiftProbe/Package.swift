// swift-tools-version: 6.1
import PackageDescription

let package = Package(
  name: "SwiftProbe",
  platforms: [
    .macOS(.v13)
  ],
  dependencies: [
    .package(path: "../../catowseriOS/Base"),
    .package(url: "https://github.com/Alamofire/Alamofire.git", exact: "5.9.1"),
    .package(url: "https://github.com/ReactiveCocoa/ReactiveSwift", exact: "7.0.0")
  ],
  targets: [
    .testTarget(
      name: "SwiftProbeTests",
      dependencies: [
        .product(name: "CottonNetworking", package: "Base"),
        .product(name: "Alamofire", package: "Alamofire"),
        .product(name: "ReactiveSwift", package: "ReactiveSwift")
      ]
    )
  ]
)
