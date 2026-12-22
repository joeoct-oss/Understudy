// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Profiles",
    products: [.library(name: "Profiles", targets: ["Profiles"])],
    targets: [.target(name: "Profiles", path: "Code/Profiles")]
)
