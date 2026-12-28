import SwiftUI
import FilamentLabCore

struct MemoryMap: View {
    let graph: MemoryGraph
    let text: InterfaceText
    let open: (WikiSource) -> Void
    let close: () -> Void
    @State private var selectedID: String?
    @State private var followedTagID: String?
    @State private var resetCount = 0
    @State private var showingPoints = false
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(text.local("Memoria 3D", "3D memory")).font(.headline)
                    Text(selectedID == nil
                         ? text.local("Tutto l’archivio", "Entire archive")
                         : text.local("Collegamenti diretti", "Direct connections"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    selectedID = nil
                    followedTagID = nil
                    resetCount += 1
                } label: {
                    Label(text.local("Ripristina mappa", "Reset map"), systemImage: "arrow.counterclockwise")
                }
                .disabled(graph.points.isEmpty)
                Button { showingPoints.toggle() } label: {
                    Label(text.local("Cerca nella mappa", "Search the map"), systemImage: "magnifyingglass")
                }
                .disabled(graph.points.isEmpty)
                .popover(isPresented: $showingPoints) { search }
                Button(text(.close), action: close).keyboardShortcut(.cancelAction)
            }
            .padding()
            Divider()
            if graph.points.isEmpty {
                ContentUnavailableView(text.local("Nessuna stampa nella memoria", "No prints in memory"),
                                       systemImage: "point.3.connected.trianglepath.dotted")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    MemoryMapScene(graph: graph, selectedID: selectedID, resetCount: resetCount) {
                        selectPoint($0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    if let point = selectedID.flatMap(graph.point) {
                        MemoryMapSidebar(point: point, tags: graph.directTags(of: point),
                                         initialTagID: followedTagID, text: text, open: open) { print, tagID in
                            selectPoint(MemoryGraph.printID(print.record.attemptID), tagID: tagID)
                        }
                        .id(point.id)
                    } else {
                        ContentUnavailableView(text.local("Seleziona un nodo", "Select a node"),
                                               systemImage: "point.3.connected.trianglepath.dotted",
                                               description: Text(text.local("Qui vedrai i tag e le stampe collegate.",
                                                                            "Related tags and prints appear here.")))
                            .frame(width: 290)
                            .frame(maxHeight: .infinity)
                            .background(.bar)
                    }
                }
            }
            Divider()
            HStack(spacing: 14) {
                legend(.print, text.local("Stampe", "Prints"))
                legend(.tag, text.local("Tag", "Tags"))
                legend(.article, text.local("Articoli", "Articles"))
                legend(.term, text.local("Parole in comune", "Shared words"))
                legend(.datum, text.local("Dati tecnici", "Technical data"))
                Spacer()
                Text(text.local("Trascina per ruotare · Rotella per lo zoom", "Drag to rotate · Scroll to zoom"))
                    .foregroundStyle(.secondary)
            }
            .font(.caption).padding(10)
        }
        .frame(minWidth: 850, idealWidth: 1_060, minHeight: 540, idealHeight: 660)
    }

    private func selectPoint(_ id: String, tagID: String? = nil) {
        followedTagID = tagID
        selectedID = id
    }

    private func legend(_ kind: MemoryGraph.Point.Kind, _ label: String) -> some View {
        Label { Text(label) } icon: {
            Circle().fill(Color(nsColor: kind.tint)).frame(width: 8, height: 8)
        }
    }

    private var search: some View {
        VStack(alignment: .leading) {
            TextField(text.local("Cerca nodi", "Find nodes"), text: $query)
            List(graph.points.filter { query.isEmpty || text.memoryPointTitle($0).localizedStandardContains(query) }) { point in
                Button {
                    selectPoint(point.id)
                    showingPoints = false
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(text.memoryPointTitle(point)).lineLimit(2)
                        if point.kind == .print, let print = point.prints.first {
                            Text(text.memoryPrint(print)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
        }
        .padding(12).frame(width: 320, height: 300)
    }
}

private struct MemoryMapSidebar: View {
    let point: MemoryGraph.Point
    let tags: [MemoryGraph.Point]
    let initialTagID: String?
    let text: InterfaceText
    let open: (WikiSource) -> Void
    let focus: (WikiSource, String?) -> Void
    @State private var query = ""
    @State private var tagID: String?

    private var matchingTags: [MemoryGraph.Point] {
        let term = String(query.trimmingCharacters(in: .whitespacesAndNewlines).drop(while: { $0 == "#" }))
        return tags.filter { term.isEmpty || $0.label.localizedStandardContains(term) }
    }

    private var tag: MemoryGraph.Point? {
        matchingTags.first { $0.id == (tagID ?? initialTagID) } ?? matchingTags.first
    }
    private var prints: [WikiSource] { tags.isEmpty ? point.prints : tag?.prints ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text.memoryPointTitle(point))
                .font(.headline).lineLimit(4).textSelection(.enabled)
            if point.kind == .print, let print = point.prints.first {
                Text(text.memoryPrint(print)).font(.caption).foregroundStyle(.secondary)
            }
            if point.prints.count == 1, let print = point.prints.first {
                Button { open(print) } label: {
                    Label(text.local("Apri stampa", "Open print"), systemImage: "arrow.up.right.square")
                }
            }
            if point.kind == .print || point.kind == .tag {
                TextField(text.local("Cerca tra i tag", "Search tags"), text: $query)
                    .disabled(tags.isEmpty)
                if matchingTags.isEmpty {
                    Text(tags.isEmpty ? text.local("Nessun tag collegato", "No linked tags")
                         : text.local("Nessun tag corrispondente", "No matching tags"))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Picker(text.local("Tag collegati", "Linked tags"), selection: Binding(
                        get: { tag?.id }, set: { tagID = $0 }
                    )) {
                        ForEach(matchingTags) { tag in Text("#" + tag.label).tag(Optional(tag.id)) }
                    }
                    .pickerStyle(.menu)
                }
            }
            if !prints.isEmpty {
                Divider()
                Text(tag == nil ? text.local("Stampe collegate", "Related prints")
                     : text.local("Stampe con questo tag", "Prints with this tag"))
                    .font(.subheadline.weight(.semibold))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(prints) { print in printRow(print) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(width: 290)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(.bar)
    }

    private func printRow(_ print: WikiSource) -> some View {
        let current = point.id == MemoryGraph.printID(print.record.attemptID)
        return Button { focus(print, tag?.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: text.memoryPrint(print)).multilineTextAlignment(.leading)
                Spacer(minLength: 3)
                Image(systemName: current ? "location.fill" : "arrow.right")
                    .font(.caption).accessibilityHidden(true)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(current)
    }
}

extension InterfaceText {
    func memoryPointTitle(_ point: MemoryGraph.Point) -> String {
        if point.kind == .tag { return "#" + point.label }
        guard let fact = point.fact, point.kind == .datum else { return point.label }
        let fields: [WikiTopic: InterfaceKey] = [
            .printer: .printer, .material: .material, .color: .color, .outcome: .outcome,
            .supports: .supports, .maker: .filamentMaker, .observation: .attemptNotes,
        ]
        let column = Measurement.allCases.first { $0.rawValue == fact.topic.rawValue }?.label
        let imported = fact.fieldName.flatMap(MetadataField.init(rawValue:)).map(metadata)
        let contextLabel = fact.fieldName.flatMap(ComparisonDimension.init(rawValue:)).map(comparisonDimension)
        let label = (fields[fact.topic] ?? column).map { self($0) } ??
            (fact.topic == .context ? contextLabel : imported) ?? fact.fieldName ?? ""
        let value = fact.topic == .supports ? self(fact.value == "true" ? .yes : .no) : fact.value
        let scope = fact.origin?.scope ?? ""
        let basis = switch fact.basis {
        case .measured: local("misura", "measurement")
        case .slicerEstimate, .estimate: local("stima", "estimate")
        case .setpoint: local("richiesto", "requested")
        case .profile: local("profilo", "profile")
        default: ""
        }
        let amount = [value, fact.unit].filter { !$0.isEmpty }.joined(separator: " ")
        return [label, amount, basis, scope].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
