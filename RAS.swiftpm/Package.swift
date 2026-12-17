// swift-tools-version: 5.9

// Swift Playgrounds app package — opens directly in Swift Playgrounds on an
// iPad, or in Xcode on a Mac (File > Open… and pick RAS.swiftpm).

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "RAS",
    platforms: [
        .iOS("17.0")
    ],
    products: [
        .iOSApplication(
            name: "RAS",
            targets: ["AppModule"],
            bundleIdentifier: "com.ras.radiationanalysis",
            displayVersion: "1.1.0",
            bundleVersion: "1",
            // The R.A.S atom — Assets.xcassets/AppIcon.appiconset.
            appIcon: .asset("AppIcon"),
            accentColor: .presetColor(.green),
            supportedDeviceFamilies: [
                .pad
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            appCategory: .utilities
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
