import Foundation
import FilamentLabStorage

struct ArchiveLocations {
    let standard: URL
    let preferenceFile: URL
    let folderName: String

    init(support: URL, bundleID: String?) {
        let standardName: String
        switch bundleID {
        case "it.glaucosilvestri.filamentlab":
            standardName = "Filament Lab"
            folderName = "Filament Lab"
        case "it.glaucosilvestri.filamentlab.review":
            // The first production release shipped with this bundle identifier.
            standardName = "Filament Lab Review"
            folderName = "Filament Lab"
        case "it.glaucosilvestri.filamentlab.review.isolated":
            standardName = "Filament Lab Review"
            folderName = "Filament Lab Review"
        default:
            standardName = "Filament Lab Development"
            folderName = "Filament Lab Development"
        }
        standard = support.appendingPathComponent(standardName, isDirectory: true)
        preferenceFile = support.appendingPathComponent(standardName + ".archive-location.plist")
    }

    func destination(in parent: URL) -> URL {
        parent.standardizedFileURL.resolvingSymlinksInPath().appendingPathComponent(folderName, isDirectory: true)
    }
}
