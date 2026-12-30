import Foundation
import SwiftUI
import FilamentLabCore
import FilamentLabStorage

enum InterfaceLanguage: String, CaseIterable, Identifiable {
    case automatic, italian, english
    var id: String { rawValue }

    var usesItalian: Bool {
        switch self {
        case .automatic: return Locale.preferredLanguages.first?.prefix(2).lowercased() == "it"
        case .italian: return true
        case .english: return false
        }
    }

    var locale: Locale { Locale(identifier: usesItalian ? "it_IT" : "en_US") }
}

enum InterfaceTheme: String, CaseIterable, Identifiable {
    case automatic, light, dark
    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .automatic: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct InterfaceText {
    let language: InterfaceLanguage

    func local(_ italian: String, _ english: String) -> String {
        language.usesItalian ? italian : english
    }

    func callAsFunction(_ key: InterfaceKey) -> String {
        let copy = key.copy
        return language.usesItalian ? copy.italian : copy.english
    }

    func outcome(_ value: PrintOutcome) -> String {
        switch value {
        case .unknown: self(.unknown)
        case .succeeded: self(.succeeded)
        case .partial: self(.partial)
        case .failed: self(.failed)
        case .interrupted: self(.interrupted)
        }
    }

    func scope(_ value: ArchiveScope) -> String {
        switch value {
        case .active: self(.active)
        case .archived: self(.archivedScope)
        case .all: self(.all)
        }
    }

    func modelDeletionMessage(_ title: String, attempts: Int) -> String {
        let count = attempts.formatted(.number.locale(language.locale))
        if language.usesItalian {
            if attempts == 0 { return "«\(title)» verrà eliminato definitivamente dall’archivio." }
            let scope = attempts == 1 ? "il suo tentativo" : "i suoi \(count) tentativi"
            return "«\(title)» e \(scope) verranno eliminati definitivamente dall’archivio, insieme a foto, allegati e articoli associati."
        }
        if attempts == 0 { return "“\(title)” will be permanently deleted from the archive." }
        let scope = attempts == 1 ? "its print attempt" : "its \(count) print attempts"
        return "“\(title)” and \(scope) will be permanently deleted from the archive, along with their photos, attachments, and articles."
    }

    func printDate(_ date: Date?) -> String {
        date?.formatted(.dateTime.year().month(.abbreviated).day().locale(language.locale)) ?? self(.unknownDate)
    }

    func error(_ error: Error) -> String {
        if let error = error as? ArticleError { return articleError(error) }
        if let error = error as? ArchiveLocationError { return locationError(error) }
        return switch error as? ArchiveError {
        case .invalidEntry: self(.invalidEntry)
        case .invalidPhoto: self(.invalidPhoto)
        case .invalidAttachment: self(.invalidAttachment)
        case .tooLarge: self(.capacityExceeded)
        case .invalidBackup: self(.invalidBackup)
        case .backupDestinationExists: self(.backupDestinationExists)
        case .unsupportedBackup: self(.unsupportedBackup)
        case .locked: self(.archiveLocked)
        case .modelDeletionChanged: self(.modelDeletionChanged)
        case .attemptDeletionChanged: self(.attemptDeletionChanged)
        default: self(.accessOrSpaceFailure)
        }
    }
}
