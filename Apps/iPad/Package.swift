// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "VectoSlateIPad",
    defaultLocalization: "en",
    platforms: [
        .iOS("17.0"),
    ],
    products: [
        .library(
            name: "VectoSlate",
            targets: ["VectoSlate"]
        ),
    ],
    dependencies: [
        .package(name: "InkWandCore", path: "../../Packages/InkWandCore"),
    ],
    targets: [
        .target(
            name: "VectoSlate",
            dependencies: [
                .product(name: "InkWandCore", package: "InkWandCore"),
            ],
            path: "VectoSlate",
            exclude: ["Info.plist", "Assets.xcassets"],
            resources: [
                .process("Resources"),
            ]
        ),
    ]
)
