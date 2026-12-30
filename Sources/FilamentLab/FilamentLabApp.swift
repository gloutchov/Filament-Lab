import AppKit
import SwiftUI

enum SettingsSection: String {
    case general, localAI, cloudAI, blog, pages
}

@main @MainActor
struct FilamentLabApp: App {
    @State private var library: LibraryState
    @State private var aiPreferences: ArticleAIPreferences
    @State private var requestedArchiveSearch = false
    @AppStorage("language") private var language = InterfaceLanguage.automatic
    @AppStorage("theme") private var theme = InterfaceTheme.automatic
    @AppStorage("settings.selectedSection") private var settingsSection = SettingsSection.general

    init() {
        let library = LibraryState()
        _library = State(initialValue: library)
        _aiPreferences = State(initialValue: ArticleAIPreferences(config: library.config))
    }

    var body: some Scene {
        Window("Filament Lab", id: "archive") {
            LibraryView(library: library, text: InterfaceText(language: language),
                        requestedSearch: requestedArchiveSearch)
                .id(library.archiveGeneration)
                .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
                    library.checkArchiveAvailability()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    library.checkArchiveAvailability()
                }
                .environment(aiPreferences)
                .preferredColorScheme(theme.colorScheme)
        }
        .defaultSize(width: Double(library.config.windowWidth), height: Double(library.config.windowHeight))
        .commands {
            ArchiveSearchCommands(text: InterfaceText(language: language)) {
                requestedArchiveSearch.toggle()
            }
        }

        Settings {
            let text = InterfaceText(language: language)
            TabView(selection: $settingsSection) {
                GeneralPreferences(library: library, language: $language, theme: $theme)
                    .tabItem { Label(text(.generalSettings), systemImage: "gearshape") }
                    .tag(SettingsSection.general)
                AISettingsPane(mode: .local, config: library.config, text: text)
                    .tabItem { Label(text(.localAI), systemImage: "desktopcomputer") }
                    .tag(SettingsSection.localAI)
                AISettingsPane(mode: .cloud, config: library.config, text: text)
                    .tabItem { Label(text(.cloudAI), systemImage: "cloud") }
                    .tag(SettingsSection.cloudAI)
                BlogSettingsView(text: text)
                    .tabItem { Label(text.blog(.blog), systemImage: "globe") }
                    .tag(SettingsSection.blog)
                PagesSettingsView(text: text)
                    .tabItem { Label(text.blog(.pages), systemImage: "network") }
                    .tag(SettingsSection.pages)
            }
            .frame(width: 580, height: 465)
            .environment(aiPreferences)
            .preferredColorScheme(theme.colorScheme)
        }
    }
}

private struct GeneralPreferences: View {
    let library: LibraryState
    @Binding var language: InterfaceLanguage
    @Binding var theme: InterfaceTheme

    var body: some View {
        let text = InterfaceText(language: language)
        Form {
            Picker(text(.language), selection: $language) {
                Text(text(.system)).tag(InterfaceLanguage.automatic)
                Text(text(.italianEndonym)).tag(InterfaceLanguage.italian)
                Text(text(.englishEndonym)).tag(InterfaceLanguage.english)
            }
            Picker(text(.appearance), selection: $theme) {
                Text(text(.system)).tag(InterfaceTheme.automatic)
                Text(text(.light)).tag(InterfaceTheme.light)
                Text(text(.dark)).tag(InterfaceTheme.dark)
            }
            ArchiveLocationPreferences(library: library, text: text)
        }
        .formStyle(.grouped)
        .padding()
    }
}
