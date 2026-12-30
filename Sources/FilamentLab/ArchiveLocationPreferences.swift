import AppKit
import SwiftUI
import FilamentLabStorage

struct ArchiveLocationPreferences: View {
    let library: LibraryState
    let text: InterfaceText
    @State private var destination: ArchiveFolderAccess?
    @State private var confirmation = false
    @State private var transfer: Task<Void, Never>?
    @State private var failure: String?

    var body: some View {
        Section(text.local("Posizione dell’archivio", "Archive location")) {
            if let path = library.archivePath {
                Text(path).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(text.local("Cartella attuale", "Current folder") + ": " + path)
            }
            if library.relocatingArchive {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(text.local("Copia e verifica dell’archivio…", "Copying and verifying the archive…"))
                    Spacer()
                    Button(text(.cancel)) { transfer?.cancel() }
                }
            } else if let error = library.startupError {
                Text(text.error(error)).font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button(text.local("Riprova", "Try again")) { library.reopenArchive() }
                    if library.archiveRecord != nil {
                        Button(text.local("Autorizza di nuovo…", "Grant access again…")) { pickFolder(recover: true) }
                    }
                }
            } else {
                Button(text.local("Scegli cartella…", "Choose Folder…")) { pickFolder(recover: false) }
                    .disabled(library.store == nil || library.archiveInUse)
                if library.archiveInUse {
                    Text(text.local("Chiudi le finestre di modifica o di esportazione per trasferire l’archivio.",
                                    "Close editing or export windows before moving the archive."))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .alert(text.local("Trasferire l’archivio?", "Move the archive?"),
               isPresented: $confirmation, presenting: destination) { folder in
            Button(text(.cancel), role: .cancel) { destination = nil }
            Button(text.local("Trasferisci", "Move Archive")) { startTransfer(folder) }
        } message: { folder in
            if let target = library.transferDestination(folder.url) {
                Text(text.local("Verrà creata e verificata una copia in questa cartella.",
                                "A verified copy will be created in this folder.")
                     + "\n\n" + target.path + "\n\n"
                     + text.local("La copia precedente resta nella posizione attuale.",
                                  "The previous copy stays in its current location."))
            }
        }
        .alert(text.local("Trasferimento non riuscito", "Couldn’t move the archive"),
               isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button(text(.close), role: .cancel) { failure = nil }
        } message: { Text(failure ?? "") }
        .onDisappear {
            transfer?.cancel()
            destination = nil
        }
    }

    private func pickFolder(recover: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = !recover
        panel.allowsMultipleSelection = false
        panel.prompt = recover ? text.local("Autorizza", "Grant Access") : text.local("Scegli", "Choose")
        panel.message = recover
            ? text.local("Seleziona la cartella che contiene l’archivio attivo.",
                         "Select the parent folder of the active archive.")
            : text.local("Scegli dove creare la cartella dell’archivio.", "Choose where to create the archive folder.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let access = ArchiveFolderAccess(selected: url)
        if recover {
            library.reopenArchive(authorizedFolder: access)
        } else {
            destination = access
            confirmation = true
        }
    }

    private func startTransfer(_ folder: ArchiveFolderAccess) {
        destination = nil
        transfer = Task {
            defer { transfer = nil }
            do { try await library.moveArchive(to: folder) }
            catch {
                guard !Task.isCancelled else { return }
                failure = text.error(error)
            }
        }
    }
}

extension InterfaceText {
    func locationError(_ error: ArchiveLocationError) -> String {
        switch error {
        case .unavailable:
            local("L’archivio non è disponibile. Ricollega il volume o autorizza di nuovo l’accesso da Generali.",
                  "The archive is unavailable. Reconnect the volume or grant access again from General settings.")
        case .preferences:
            local("Non è possibile leggere o salvare la posizione dell’archivio.",
                  "The archive location could not be read or saved.")
        case .occupied:
            local("La cartella contiene già un elemento con il nome dell’archivio. Scegli un’altra cartella.",
                  "The folder already contains an item with the archive name. Choose another folder.")
        case .insideArchive:
            local("Scegli una cartella all’esterno dell’archivio attuale.",
                  "Choose a folder outside the current archive.")
        case .unsupportedVolume:
            local("Scegli un volume locale che supporti cartelle private e salvataggi esclusivi.",
                  "Choose a local volume that supports private folders and exclusive saves.")
        case .busy:
            local("L’archivio è in uso. Riprova quando l’operazione è terminata.",
                  "The archive is busy. Try again when the operation is complete.")
        case .copyMismatch:
            local("La verifica della copia non è riuscita. L’archivio precedente è ancora attivo.",
                  "The copy failed verification. The previous archive is still active.")
        case .diskSpace:
            local("Lo spazio disponibile nella cartella scelta è insufficiente.",
                  "The selected folder has insufficient space.")
        }
    }
}
