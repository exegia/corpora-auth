// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CorporaAuth",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
    ],
    products: [
        .library(name: "CorporaAuth", targets: ["CorporaAuth"]),
    ],
    dependencies: [
        .package(url: "https://github.com/supabase/supabase-swift.git", exact: "2.48.0"),
    ],
    targets: [
        .target(
            name: "CorporaAuth",
            dependencies: [.product(name: "Supabase", package: "supabase-swift")]
        ),
        .testTarget(name: "CorporaAuthTests", dependencies: ["CorporaAuth"]),
    ]
)
