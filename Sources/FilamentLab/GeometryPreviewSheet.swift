import SwiftUI
import FilamentLabCore
import FilamentLabStorage

struct GeometryPreviewSheet: View {
    let attachment: PrintAttachment
    let attemptID: UUID
    let store: PrintStore
    let text: InterfaceText
    @Environment(\.dismiss) private var dismiss
    @State private var preview: GeometryPreview?
    @State private var issue: String?
    @State private var unit: GeometryUnit = .unspecified
    @State private var resetCount = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(text.local("Anteprima 3D", "3D preview")).font(.headline)
                    Text(verbatim: attachment.name).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                if preview != nil {
                    Button { resetCount += 1 } label: {
                        Label(text.local("Ripristina vista", "Reset view"), systemImage: "viewfinder")
                    }
                }
                Button(text(preview == nil && issue == nil ? .cancel : .close)) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            if let preview {
                HStack(spacing: 0) {
                    GeometryScene(preview: preview, resetCount: resetCount,
                                  accessibilityTitle: text.local("Modello 3D", "3D model"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider()
                    details(preview.report)
                }
                Divider()
                Text(text.local("Trascina per ruotare · Rotella per lo zoom", "Drag to rotate · Scroll to zoom"))
                    .font(.caption).foregroundStyle(.secondary).padding(10)
            } else if let issue {
                ContentUnavailableView(text.local("Anteprima non disponibile", "Preview unavailable"),
                                       systemImage: "cube.transparent", description: Text(issue))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView(text.local("Analizzo la geometria…", "Analyzing geometry…"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 820, idealWidth: 960, minHeight: 540, idealHeight: 620)
        .task {
            do {
                let analyzed = try await store.geometryPreview(attachmentID: attachment.id, attemptID: attemptID)
                try Task.checkCancellation()
                unit = analyzed.report.sourceUnit
                preview = analyzed
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { issue = text.geometryError(error) }
            }
        }
    }

    private func details(_ report: GeometryReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if report.sourceUnit == .unspecified {
                    Picker(text.local("Unità del file", "File unit"), selection: $unit) {
                        ForEach(GeometryUnit.allCases) { value in Text(text.geometryUnit(value)).tag(value) }
                    }
                    if unit == .unspecified {
                        Text(text.local("Scegli l’unità usata per esportare il modello per ottenere misure fisiche.",
                                        "Choose the unit used to export the model to get physical measurements."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    LabeledContent(text.local("Unità del file", "File unit"), value: text.geometryUnit(report.sourceUnit))
                }
                Divider()
                Text(text.local("Ingombro del modello", "Model dimensions")).font(.headline)
                dimension("X", report.dimensions.x)
                dimension("Y", report.dimensions.y)
                dimension("Z", report.dimensions.z)
                LabeledContent(text.local("Volume racchiuso", "Enclosed volume"), value: volume(report))
                if report.volume != nil, unit != .unspecified {
                    Text(text.local("Stima dell’involucro geometrico.", "Estimate from the geometric surface."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Divider()
                Text(text.local("Mesh", "Mesh")).font(.headline)
                count(text.metadata(.triangles), report.triangleCount)
                count(text.metadata(.vertices), report.vertexCount)
                if let topology = report.topology {
                    count(text.local("Superfici connesse", "Connected surfaces"), topology.shells)
                    if report.issues.isEmpty {
                        Label(text.local("Superficie chiusa", "Closed surface"), systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    if topology.openEdges > 0 {
                        count(text.local("Bordi aperti", "Open edges"), topology.openEdges)
                    }
                    if topology.nonManifoldEdges > 0 {
                        count(text.local("Bordi non manifold", "Non-manifold edges"), topology.nonManifoldEdges)
                    }
                    if topology.inconsistentEdges > 0 {
                        count(text.local("Bordi con orientamento incoerente", "Edges with inconsistent winding"),
                              topology.inconsistentEdges)
                    }
                    if report.issues.contains(.multipleShells) {
                        Text(text.local("La stima del volume richiede una sola superficie chiusa.",
                                        "Volume estimation requires a single closed surface."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if report.issues.contains(.unreliableVolume) {
                        Text(text.local("Il volume calcolato non è affidabile.", "The calculated volume is unreliable."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text(text.local("Mesh oltre il limite della verifica topologica.",
                                    "Mesh exceeds the topology check limit."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if report.degenerateFaces > 0 {
                    count(text.local("Facce degeneri", "Degenerate faces"), report.degenerateFaces)
                }
            }
            .padding(16)
            .textSelection(.enabled)
        }
        .frame(width: 290)
        .background(.bar)
    }

    private func dimension(_ axis: String, _ amount: Double) -> some View {
        LabeledContent(axis, value: number(amount * (unit.millimeters ?? 1)) + (unit == .unspecified ? "" : " mm"))
    }

    private func volume(_ report: GeometryReport) -> String {
        guard let volume = report.volume, let scale = unit.millimeters else { return "—" }
        return number(volume * scale * scale * scale) + " mm³"
    }

    private func count(_ label: String, _ value: Int) -> some View {
        LabeledContent(label, value: value.formatted(.number.locale(text.language.locale)))
    }

    private func number(_ value: Double) -> String {
        if value != 0, abs(value) < 0.001 || abs(value) >= 1e9 {
            return value.formatted(.number.notation(.scientific).precision(.significantDigits(4)).locale(text.language.locale))
        }
        return value.formatted(.number.precision(.fractionLength(0...3)).locale(text.language.locale))
    }
}

extension InterfaceText {
    func geometryUnit(_ unit: GeometryUnit) -> String {
        switch unit {
        case .unspecified: local("Da indicare", "Unspecified")
        case .millimeter: local("Millimetri", "Millimeters")
        case .centimeter: local("Centimetri", "Centimeters")
        case .meter: local("Metri", "Meters")
        case .inch: local("Pollici", "Inches")
        }
    }

    func geometryError(_ failure: Error) -> String {
        switch failure as? GeometryError {
        case .unsupported: local("La variante del file non è supportata dall’anteprima.",
                                 "This file variant is unsupported by the preview.")
        case .malformed: local("Il file contiene dati geometrici malformati.", "The file contains malformed geometry.")
        case .empty: local("Il file non contiene una superficie da mostrare.", "The file has no surface to display.")
        case .limit: local("Il file supera i limiti dell’anteprima 3D.", "The file exceeds the 3D preview limits.")
        case .timedOut: local("Tempo esaurito durante l’analisi.", "Geometry analysis timed out.")
        case nil: error(failure)
        }
    }
}
