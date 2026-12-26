import Foundation
import SwiftUI
import FilamentLabCore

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

    func error(_ error: Error) -> String {
        if let error = error as? ArticleError { return articleError(error) }
        return switch error as? ArchiveError {
        case .invalidEntry: self(.invalidEntry)
        case .invalidPhoto: self(.invalidPhoto)
        case .invalidAttachment: self(.invalidAttachment)
        case .tooLarge: self(.capacityExceeded)
        case .invalidBackup: self(.invalidBackup)
        case .unsupportedBackup: self(.unsupportedBackup)
        case .locked: self(.archiveLocked)
        default: self(.accessOrSpaceFailure)
        }
    }
}
