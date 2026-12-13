// swift-tools-version: 6.1
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

// MARK: - Identifiers

private extension String {

    // MARK: - Root

    static let domainPackage = "Domain"
    static let basePackage = "Base"

    // MARK: - Libraries

    static let searchLibrary = "CottonSearch"
    static let tabsLibrary = "CottonTabs"
    static let cottonDependencyAssembly = "CottonDependencyAssembly"
    static let coreBrowserLibrary = "CoreBrowser"
    static let useCasesLibrary = "CottonUseCases"
    static let viewModelsLibrary = "CottonViewModels"
    static let featureFlagsLibrary = "FeatureFlags"

    // MARK: - Frameworks/Kits

    static let genericServiceKit = "GenericServiceKit"
    static let viewModelKit = "ViewModelKit"
    static let baseUseCaseKit = "BaseUseCaseKit"
    static let featureFlagsKit = "FeatureFlagsKit"

    // MARK: - Frameworks/Kits from Base package

    static let cottonNetworkingLibrary = "CottonNetworking"
    static let cottonRestKit = "CottonRestKit"
    static let cottonBase = "CottonBase"
    static let autoMockableKit = "AutoMockable"
    static let cottonPluginsLibrary = "CottonPlugins"
    static let cottonLogs = "CottonLogs"

    // MARK: - 3rd party

    static let reactiveSwiftFramework = "ReactiveSwift"
    static let alamofireFramework = "Alamofire"
    static let swXmlHashFramework = "SWXMLHash"
    static let mockableFramework = "Mockable"
}

// MARK: - Package

let package = Package(
    name: .domainPackage,
    platforms: [.iOS(.v15)],
    products: [
        .library(
            name: .domainPackage,
            targets: [.domainPackage]
        ),
        .library(
            name: .genericServiceKit,
            targets: [.genericServiceKit]
        ),
        .library(
            name: .viewModelKit,
            targets: [.viewModelKit]
        ),
        .library(
            name: .useCasesLibrary,
            targets: [.useCasesLibrary]
        ),
        .library(
            name: .viewModelsLibrary,
            targets: [.viewModelsLibrary]
        ),
        .library(
            name: .baseUseCaseKit,
            targets: [.baseUseCaseKit]
        ),
        .library(
            name: .featureFlagsKit,
            targets: [.featureFlagsKit]
        ),
        .library(
            name: .featureFlagsLibrary,
            targets: [.featureFlagsLibrary]
        ),
        .library(
            name: .searchLibrary,
            targets: [.searchLibrary]
        ),
        .library(
            name: .tabsLibrary,
            targets: [.tabsLibrary]
        ),
        .library(
            name: .cottonDependencyAssembly,
            targets: [.cottonDependencyAssembly]
        ),
        .library(
            name: .coreBrowserLibrary,
            targets: [.coreBrowserLibrary]
        )
    ],
    dependencies: [
        .package(path: "../Base"),
        .package(
            url: "https://github.com/ReactiveCocoa/ReactiveSwift",
            exact: "7.0.0"
        ),
        .package(
            url: "https://github.com/Alamofire/Alamofire.git",
            exact: "5.9.1"
        ),
        .package(
            url: "https://github.com/drmohundro/SWXMLHash",
            exact: "7.0.1"
        ),
        .package(
            url: "https://github.com/Kolos65/Mockable",
            from: "0.6.4"
        )
    ],
    targets: [
        .target(
            name: .domainPackage,
            dependencies: [
                .target(name: .genericServiceKit)
            ]
        ),
        .target(
            name: .genericServiceKit,
            dependencies: [
                .product(name: .cottonLogs, package: .basePackage)
            ]
        ),
        .target(
            name: .viewModelKit,
            dependencies: [
                .product(name: .cottonLogs, package: .basePackage)
            ]
        ),
        .target(
            name: .baseUseCaseKit,
            dependencies: []
        ),
        .target(
            name: .featureFlagsKit,
            dependencies: [
                .target(name: .coreBrowserLibrary),
                .target(name: .genericServiceKit),
                .product(name: .cottonLogs, package: .basePackage),
                .product(name: .reactiveSwiftFramework, package: .reactiveSwiftFramework)
            ]
        ),
        .target(
            name: .featureFlagsLibrary,
            dependencies: [
                .target(name: .featureFlagsKit),
                .target(name: .coreBrowserLibrary),
                .target(name: .tabsLibrary)
            ]
        ),
        .target(
            name: .searchLibrary,
            dependencies: [
                .target(name: .genericServiceKit),
                .target(name: .cottonDependencyAssembly),
                .target(name: .coreBrowserLibrary),
                .product(name: .cottonNetworkingLibrary, package: .basePackage),
                .product(name: .cottonLogs, package: .basePackage),
                .product(name: .reactiveSwiftFramework, package: .reactiveSwiftFramework),
                .product(name: .alamofireFramework, package: .alamofireFramework),
                .product(name: .cottonRestKit, package: .basePackage)
            ]
        ),
        .target(
            name: .tabsLibrary,
            dependencies: [
                .target(name: .genericServiceKit),
                .target(name: .cottonDependencyAssembly),
                .product(name: .cottonNetworkingLibrary, package: .basePackage),
                .product(name: .cottonLogs, package: .basePackage),
                .product(name: .reactiveSwiftFramework, package: .reactiveSwiftFramework),
                .product(name: .alamofireFramework, package: .alamofireFramework),
                .product(name: .cottonRestKit, package: .basePackage),
                .product(name: .autoMockableKit, package: .basePackage),
                .target(name: .coreBrowserLibrary)
            ]
        ),
        .target(
            name: .cottonDependencyAssembly,
            dependencies: []
        ),
        .target(
            name: .coreBrowserLibrary,
            dependencies: [
                .product(name: .cottonBase, package: .basePackage),
                .product(name: .cottonNetworkingLibrary, package: .basePackage),
                .product(name: .autoMockableKit, package: .basePackage),
                .product(name: .cottonLogs, package: .basePackage),
                .product(name: .mockableFramework, package: .mockableFramework),
                .product(name: .reactiveSwiftFramework, package: .reactiveSwiftFramework),
                .product(name: .swXmlHashFramework, package: .swXmlHashFramework)
            ],
            resources: [
                .process("Resources/topdomains.txt")
            ],
            swiftSettings: [
                .define("MOCKING", .when(configuration: .debug))
            ]
        ),
        .target(
            name: .useCasesLibrary,
            dependencies: [
                .target(name: .coreBrowserLibrary),
                .target(name: .searchLibrary),
                .target(name: .tabsLibrary),
                .target(name: .genericServiceKit),
                .target(name: .baseUseCaseKit),
                .product(name: .autoMockableKit, package: .basePackage),
                .product(name: .cottonNetworkingLibrary, package: .basePackage),
                .product(name: .cottonPluginsLibrary, package: .basePackage),
                .product(name: .cottonLogs, package: .basePackage),
                .product(name: .reactiveSwiftFramework, package: .reactiveSwiftFramework)
            ]
        ),
        .target(
            name: .viewModelsLibrary,
            dependencies: [
                .product(name: .autoMockableKit, package: .basePackage),
                .product(name: .mockableFramework, package: .mockableFramework),
                .target(name: .coreBrowserLibrary),
                .product(name: .cottonBase, package: .basePackage),
                .product(name: .cottonPluginsLibrary, package: .basePackage),
                .product(name: .cottonRestKit, package: .basePackage),
                .product(name: .cottonLogs, package: .basePackage),
                .target(name: .useCasesLibrary),
                .target(name: .featureFlagsKit),
                .target(name: .tabsLibrary),
                .target(name: .viewModelKit)
            ],
            swiftSettings: [
                .define("MOCKING", .when(configuration: .debug))
            ]
        ),
        .testTarget(
            name: "DomainTests",
            dependencies: [
                .target(name: .domainPackage)
            ]
        ),
        .testTarget(
            name: "GenericServiceKitTests",
            dependencies: [
                .target(name: .genericServiceKit)
            ]
        ),
        .testTarget(
            name: "CottonSearchTests",
            dependencies: [
                .target(name: .searchLibrary),
                .target(name: .genericServiceKit),
                .target(name: .coreBrowserLibrary),
                .product(name: .cottonRestKit, package: .basePackage),
                .product(name: .reactiveSwiftFramework, package: .reactiveSwiftFramework)
            ]
        ),
        .testTarget(
            name: "BaseUseCaseKitTests",
            dependencies: [
                .target(name: .genericServiceKit)
            ]
        ),
        .testTarget(
            name: "CottonViewModelsTests",
            dependencies: [
                .target(name: .viewModelsLibrary),
                .target(name: .useCasesLibrary),
                .target(name: .coreBrowserLibrary),
                .product(name: .cottonBase, package: .basePackage),
                .product(name: .cottonPluginsLibrary, package: .basePackage),
                .product(name: .cottonRestKit, package: .basePackage),
                .target(name: .featureFlagsKit),
                .product(name: .mockableFramework, package: .mockableFramework)
            ],
            swiftSettings: [
                .define("MOCKING")
            ]
        ),
        .testTarget(
            name: "CottonTabsTests",
            dependencies: [
                .target(name: .tabsLibrary),
                .target(name: .genericServiceKit),
                .target(name: .coreBrowserLibrary),
                .target(name: .featureFlagsKit),
                .target(name: .featureFlagsLibrary),
                .product(name: .cottonNetworkingLibrary, package: .basePackage),
                .product(name: .autoMockableKit, package: .basePackage)
            ]
        ),
        .testTarget(
            name: "CottonUseCasesTests",
            dependencies: [
                .target(name: .useCasesLibrary),
                .target(name: .tabsLibrary),
                .target(name: .coreBrowserLibrary),
                .target(name: .genericServiceKit),
                .product(name: .cottonNetworkingLibrary, package: .basePackage),
                .product(name: .cottonPluginsLibrary, package: .basePackage)
            ]
        ),
        .testTarget(
            name: "ViewModelKitTests",
            dependencies: [
                .target(name: .viewModelKit)
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
