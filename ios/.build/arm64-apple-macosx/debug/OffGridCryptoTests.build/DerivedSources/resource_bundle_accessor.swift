import Foundation

extension Foundation.Bundle {
    static let module: Bundle = {
        let mainPath = Bundle.main.bundleURL.appendingPathComponent("OffGrid_OffGridCryptoTests.bundle").path
        let buildPath = "/Users/kostakarathanasopoulos/Personal/Projects/CS1515-final-project-public-version_DELETE/ios/.build/arm64-apple-macosx/debug/OffGrid_OffGridCryptoTests.bundle"

        let preferredBundle = Bundle(path: mainPath)

        guard let bundle = preferredBundle ?? Bundle(path: buildPath) else {
            // Users can write a function called fatalError themselves, we should be resilient against that.
            Swift.fatalError("could not load resource bundle: from \(mainPath) or \(buildPath)")
        }

        return bundle
    }()
}