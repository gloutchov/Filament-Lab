import AppKit
import SwiftUI
import FilamentLabStorage

struct OriginalDownloadButton: View {
    let original: OriginalSelection
    let attemptID: UUID
    let store: PrintStore
    let text: InterfaceText
    var iconOnly = false

    @State private var download: Task<Void, Never>?
    @State private var result: Result<String, Error>?
    @State private var showingResult = false

    var body: some View {
        let label = download == nil ? text(.downloadOriginal) : text(.cancelDownload)
        let icon = download == nil ? "arrow.down.to.line" : "xmark.circle"
        Button {
            if let download {
                download.cancel()
            } else {
                chooseFolder()
            }
        } label: {
            if iconOnly {
                Image(systemName: icon)
            } else {
                Label(label, systemImage: icon)
            }
        }
        .help(label)
        .accessibilityLabel(label)
        .onDisappear { download?.cancel() }
        .alert(resultTitle, isPresented: $showingResult, presenting: result) { _ in
            Button(text(.close), role: .cancel) {}
        } message: { result in
            switch result {
            case .success(let name): Text(verbatim: name)
            case .failure(let error): Text(text.error(error))
            }
        }
    }

    private var resultTitle: String {
        if case .success? = result { return text(.originalDownloaded) }
        return text(.downloadFailed)
    }

    private func chooseFolder() {
        // The folder grant covers both the temporary copy and the final filename.
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = text(.downloadHere)
        panel.message = text(.downloadFolder)
        guard panel.runModal() == .OK, let directory = panel.url else { return }
        download = Task {
            defer { download = nil }
            do {
                result = .success(try await store.downloadOriginal(original, attemptID: attemptID, into: directory))
                showingResult = true
            } catch {
                guard !Task.isCancelled else { return }
                result = .failure(error)
                showingResult = true
            }
        }
    }
}
