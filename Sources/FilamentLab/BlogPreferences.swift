import SwiftUI
import FilamentLabPublishing

struct BlogPreferences: DynamicProperty {
    struct EditionOptions: Equatable, Sendable {
        let title: String
        let authorURL: URL?
    }

    @AppStorage("blog.title") var title = ""
    @AppStorage("blog.author.homepage") var authorHomepage = ""

    var editionOptions: EditionOptions {
        EditionOptions(title: title, authorURL: BlogAuthorLink.url(authorHomepage))
    }
}

struct PagesPreferences: DynamicProperty {
    @AppStorage("blog.pages.owner") var owner = ""
    @AppStorage("blog.pages.repository") var repository = ""
    @AppStorage("blog.pages.branch") var branch = ""
    @AppStorage("blog.pages.folder") var folder = PagesDestination.Folder.docs

    static let credentialChanged = Notification.Name("FilamentLab.PagesCredentialChanged")
    static let credential = LocalCredential(service: "blog-pages", account: "github.com")

    var resolution: Result<PagesDestination, PagesDestination.SettingsIssue> {
        do { return .success(try PagesDestination.resolve(owner: owner, repository: repository, branch: branch, folder: folder)) }
        catch { return .failure(error) }
    }

}

struct BlogSettingsView: View {
    let text: InterfaceText
    @State private var title = ""
    @State private var homepage = ""
    private var preferences = BlogPreferences()

    var body: some View {
        Form {
            Section(text.blog(.blog)) {
                TextField(text.blog(.blogName), text: $title,
                          prompt: Text(BlogTitle.defaultName(italian: text.language.usesItalian)))
                    .onSubmit(save)
                if validTitle == nil { Text(text.blog(.invalidBlogName)).foregroundStyle(.red) }
            }
            Section(text.blog(.authorHomepage)) {
                TextField(text.blog(.authorHomepageURL), text: $homepage, prompt: Text("https://"))
                    .onSubmit(save)
                Text(text.blog(.authorHomepageHint)).foregroundStyle(.secondary)
                if !validHomepage { Text(text.blog(.invalidAuthorHomepage)).foregroundStyle(.red) }
            }
            Button(text.blog(.saveBlogSettings), action: save)
                .disabled(!canSave)
        }
        .formStyle(.grouped)
        .onAppear {
            title = preferences.title
            homepage = preferences.authorHomepage
        }
        .onChange(of: preferences.title) { _, value in title = value }
        .onChange(of: preferences.authorHomepage) { _, value in homepage = value }
    }

    private var validTitle: String? { try? BlogTitle.normalized(title) }

    private var validHomepage: Bool {
        homepage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || BlogAuthorLink.url(homepage) != nil
    }

    private var canSave: Bool {
        validTitle != nil && validHomepage
            && (title != preferences.title || homepage != preferences.authorHomepage)
    }

    private func save() {
        guard let validTitle, validHomepage else { return }
        preferences.title = validTitle
        preferences.authorHomepage = BlogAuthorLink.url(homepage)?.absoluteString ?? ""
    }
}

struct PagesSettingsView: View {
    let text: InterfaceText
    private var preferences = PagesPreferences()
    @State private var key = ""
    @State private var keyPresence: LocalCredential.Presence = .missing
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
                if case let .failure(issue) = preferences.resolution {
                    Text(text.pagesSettingsIssue(issue)).foregroundStyle(.secondary)
                }
            }
            Section(text.blog(.accessToken)) {
                SecureField(text.blog(.accessToken), text: $key)
                HStack {
                    Button(text.blog(.saveToken)) {
                        do {
                            try PagesPreferences.credential.save(key)
                            key = ""
                            keyPresence = .present
                            NotificationCenter.default.post(name: PagesPreferences.credentialChanged, object: nil)
                        } catch { issue = text.blogError(error) }
                    }.disabled(key.isEmpty)
                    if keyPresence == .present { Button(text.blog(.forgetToken)) { confirmingForget = true } }
                }
                Text(text.pagesCredentialStatus(keyPresence)).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { keyPresence = PagesPreferences.credential.presence }
        .confirmationDialog(text.blog(.forgetToken), isPresented: $confirmingForget, titleVisibility: .visible) {
            Button(text.blog(.forgetToken), role: .destructive) {
                do {
                    try PagesPreferences.credential.forget()
                    keyPresence = .missing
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
