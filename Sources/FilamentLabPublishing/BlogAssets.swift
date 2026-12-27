import Foundation

enum BlogAssets {
    static func data(_ name: String, type: String) throws -> Data {
        // SwiftPM exposes the resources in development. The Review bundle installs the public copies directly.
        let url = Bundle.main.url(forResource: name, withExtension: type)
            ?? Bundle.module.url(forResource: name, withExtension: type)
        guard let url else { throw BlogError.service }
        return try Data(contentsOf: url)
    }
}
