import SwiftUI

@main @MainActor
struct FilamentLabApp: App {
    @State private var library: LibraryState
    @State private var aiPreferences: ArticleAIPreferences
    @AppStorage("language") private var language = InterfaceLanguage.automatic
    @AppStorage("theme") private var theme = InterfaceTheme.automatic

    init() {
        let library = LibraryState()
        _library = State(initialValue: library)
        _aiPreferences = State(initialValue: ArticleAIPreferences(config: library.config))
    }

    var body: some Scene {
        Window("Filament Lab", id: "archive") {
            LibraryView(library: library, text: InterfaceText(language: language))
                .environment(aiPreferences)
                .preferredColorScheme(theme.colorScheme)
        }
        .defaultSize(width: Double(library.config.windowWidth), height: Double(library.config.windowHeight))

        Settings {
            let text = InterfaceText(language: language)
            TabView {
                GeneralPreferences(language: $language, theme: $theme)
                    .tabItem { Label(text(.generalSettings), systemImage: "gearshape") }
                AISettingsPane(mode: .local, config: library.config, text: text)
                    .tabItem { Label(text(.localAI), systemImage: "desktopcomputer") }
                AISettingsPane(mode: .cloud, config: library.config, text: text)
                    .tabItem { Label(text(.cloudAI), systemImage: "cloud") }
                BlogSettingsView(text: text)
                    .tabItem { Label(text.blog(.blog), systemImage: "globe") }
                PagesSettingsView(text: text)
                    .tabItem { Label(text.blog(.pages), systemImage: "network") }
            }
            .frame(width: 580, height: 465)
            .environment(aiPreferences)
            .preferredColorScheme(theme.colorScheme)
        }
    }
}

private struct GeneralPreferences: View {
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
        }
        .formStyle(.grouped)
        .padding()
    }
}
