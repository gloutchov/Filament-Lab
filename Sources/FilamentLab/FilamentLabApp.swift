import SwiftUI

@main @MainActor
struct FilamentLabApp: App {
    @State private var library = LibraryState()
    @AppStorage("language") private var language = InterfaceLanguage.automatic
    @AppStorage("theme") private var theme = InterfaceTheme.automatic

    var body: some Scene {
        Window("Filament Lab", id: "archive") {
            LibraryView(library: library, text: InterfaceText(language: language))
                .preferredColorScheme(theme.colorScheme)
        }
        .defaultSize(width: Double(library.config.windowWidth), height: Double(library.config.windowHeight))

        Settings {
            PreferencesView(language: $language, theme: $theme)
                .preferredColorScheme(theme.colorScheme)
        }
    }
}

private struct PreferencesView: View {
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
        .frame(width: 440)
        .padding()
    }
}
