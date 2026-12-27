import SwiftUI
import FilamentLabPublishing

struct BlogPreferences: DynamicProperty {
    @AppStorage("blog.author.homepage") var authorHomepage = ""
    var authorURL: URL? { BlogAuthorLink.url(authorHomepage) }
}

struct PagesPreferences: DynamicProperty {
    @AppStorage("blog.pages.owner") var owner = ""
    @AppStorage("blog.pages.repository") var repository = ""
    @AppStorage("blog.pages.branch") var branch = ""
    @AppStorage("blog.pages.folder") var folder = PagesDestination.Folder.docs

    static let credentialChanged = Notification.Name("FilamentLab.PagesCredentialChanged")
    static let credential = LocalCredential(service: "blog-pages", account: "github.com")

    var destination: PagesDestination? {
        try? PagesDestination(owner: owner, repository: repository, branch: branch, folder: folder)
    }
}

struct BlogSettingsView: View {
    let text: InterfaceText
    @State private var homepage = ""
    private var preferences = BlogPreferences()

    var body: some View {
        Form {
            Section(text.blog(.authorHomepage)) {
                TextField(text.blog(.authorHomepageURL), text: $homepage, prompt: Text("https://"))
                    .onSubmit(save)
                Text(text.blog(.authorHomepageHint)).foregroundStyle(.secondary)
                Button(text.blog(.saveBlogSettings), action: save)
                    .disabled(homepage == preferences.authorHomepage || !isValid)
                if !isValid { Text(text.blog(.invalidAuthorHomepage)).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .onAppear { homepage = preferences.authorHomepage }
        .onChange(of: preferences.authorHomepage) { _, value in homepage = value }
    }

    private var isValid: Bool {
        homepage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || BlogAuthorLink.url(homepage) != nil
    }

    private func save() {
        guard isValid else { return }
        preferences.authorHomepage = BlogAuthorLink.url(homepage)?.absoluteString ?? ""
    }
}

struct PagesSettingsView: View {
    let text: InterfaceText
    private var preferences = PagesPreferences()
    @State private var key = ""
    @State private var hasKey = false
    @State private var confirmingForget = false
    @State private var issue: String?

    var body: some View {
        Form {
            Section(text.blog(.destination)) {
                TextField(text.blog(.owner), text: preferences.$owner)
                TextField(text.blog(.repository), text: preferences.$repository)
                TextField(text.blog(.branch), text: preferences.$branch)
                Picker(text.blog(.folder), selection: preferences.$folder) {
                    ForEach(PagesDestination.Folder.allCases) { choice in Text(choice.rawValue).tag(choice) }
                }
            }
            Section(text.blog(.accessToken)) {
                SecureField(text.blog(.accessToken), text: $key)
                HStack {
                    Button(text.blog(.saveToken)) {
                        do {
                            try PagesPreferences.credential.save(key)
                            key = ""
                            hasKey = true
                            NotificationCenter.default.post(name: PagesPreferences.credentialChanged, object: nil)
                        } catch { issue = text.blogError(error) }
                    }.disabled(key.isEmpty)
                    if hasKey { Button(text.blog(.forgetToken)) { confirmingForget = true } }
                }
                Text(text.blog(hasKey ? .tokenSaved : .tokenMissing)).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { hasKey = PagesPreferences.credential.exists }
        .confirmationDialog(text.blog(.forgetToken), isPresented: $confirmingForget, titleVisibility: .visible) {
            Button(text.blog(.forgetToken), role: .destructive) {
                do {
                    try PagesPreferences.credential.forget()
                    hasKey = false
                    NotificationCenter.default.post(name: PagesPreferences.credentialChanged, object: nil)
                } catch { issue = text.blogError(error) }
            }
            Button(text(.cancel), role: .cancel) {}
        }
        .alert(text(.operationFailed), isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button(text(.close)) { issue = nil }
        } message: { Text(issue ?? "") }
    }
}
