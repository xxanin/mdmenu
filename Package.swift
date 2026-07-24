// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "mdmenu",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(
            name: "mdmenu",
            path: "sources/mdmenu",
            exclude: ["config.def.swift"],
            linkerSettings: [.linkedFramework("AppKit")]
        )
    ]
)
