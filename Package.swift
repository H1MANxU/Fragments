// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Fragments", platforms: [.macOS(.v14)], targets: [
    .target(name: "DeskCore", linkerSettings:[.linkedFramework("IOKit")]),
    .executableTarget(name: "Fragments", dependencies:["DeskCore"], exclude:["Resources/Ye.gif"], resources: [.copy("Resources/Scenes.png")],
                      linkerSettings:[.linkedLibrary("sqlite3")])
])
