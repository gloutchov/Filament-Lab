import AppKit
import SceneKit
import SwiftUI
import FilamentLabCore

struct MemoryMap: View {
    let graph: MemoryGraph
    let modelName: String?
    let text: InterfaceText
    let open: (WikiSource) -> Void
    let close: () -> Void
    @State private var hovered: MemoryGraph.Point?
    @State private var pinned = false
    @State private var showingPoints = false
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(text.local("Memoria 3D", "3D memory")).font(.headline)
                    Text(modelName ?? text.local("Tutto l’archivio", "Entire archive"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button { showingPoints.toggle() } label: {
                    Label(text.local("Cerca nella mappa", "Search the map"), systemImage: "magnifyingglass")
                }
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
                ZStack(alignment: .topTrailing) {
                    MemoryScene(graph: graph, hover: { if !pinned { hovered = $0 } }, click: {
                        hovered = $0
                        pinned = $0 != nil
                    })
                    if let hovered {
                        popup(hovered).padding(12)
                    }
                }
            }
            Divider()
            HStack(spacing: 14) {
                legend(.model, text.local("Stampe", "Prints"))
                legend(.tag, text.local("Tag", "Tags"))
                legend(.article, text.local("Articoli", "Articles"))
                legend(.term, text.local("Parole in comune", "Shared words"))
                legend(.datum, text.local("Dati tecnici", "Technical data"))
                Spacer()
                Text(text.local("Trascina per ruotare · Scorri per avvicinarti", "Drag to rotate · Scroll to zoom"))
                    .foregroundStyle(.secondary)
            }
            .font(.caption).padding(10)
        }
        .frame(minWidth: 820, idealWidth: 990, minHeight: 540, idealHeight: 640)
    }

    private func legend(_ kind: MemoryGraph.Point.Kind, _ label: String) -> some View {
        Label { Text(label) } icon: {
            Circle().fill(Color(nsColor: kind.tint)).frame(width: 8, height: 8)
        }
    }

    private var search: some View {
        VStack(alignment: .leading) {
            TextField(text.local("Cerca nodi", "Find nodes"), text: $query)
            List(graph.points.filter { query.isEmpty || pointTitle($0).localizedStandardContains(query) }) { point in
                Button(pointTitle(point)) {
                    hovered = point
                    pinned = true
                    showingPoints = false
                }
                .buttonStyle(.plain)
                .lineLimit(2)
            }
            .listStyle(.plain)
        }
        .padding(12).frame(width: 320, height: 300)
    }

    private func popup(_ point: MemoryGraph.Point) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(pointTitle(point)).font(.headline).lineLimit(4)
                Spacer(minLength: 4)
                Button {
                    hovered = nil
                    pinned = false
                } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless).accessibilityLabel(text(.close))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(point.prints) { print in
                        Button { open(print) } label: {
                            Label(text.memoryPrint(print), systemImage: "arrow.up.right.square")
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.link)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(185, CGFloat(point.prints.count) * 40))
        }
        .padding(13).frame(width: 286)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .onHover { inside in if inside { pinned = true } }
    }

    private func pointTitle(_ point: MemoryGraph.Point) -> String {
        if point.kind == .tag { return "#" + point.label }
        guard let fact = point.fact, point.kind == .datum else { return point.label }
        let fields: [WikiTopic: InterfaceKey] = [
            .printer: .printer, .material: .material, .color: .color, .outcome: .outcome,
            .supports: .supports, .maker: .filamentMaker, .observation: .attemptNotes,
        ]
        let column = Measurement.allCases.first { $0.rawValue == fact.topic.rawValue }?.label
        let imported = fact.fieldName.flatMap(MetadataField.init(rawValue:)).map(text.metadata)
        let contextLabel = fact.fieldName.flatMap(ComparisonDimension.init(rawValue:)).map(text.comparisonDimension)
        let label = (fields[fact.topic] ?? column).map { text($0) } ??
            (fact.topic == .context ? contextLabel : imported) ?? fact.fieldName ?? ""
        let value = fact.topic == .supports ? text(fact.value == "true" ? .yes : .no) : fact.value
        let scope = fact.origin?.scope ?? ""
        let basis = switch fact.basis {
        case .measured: text.local("misura", "measurement")
        case .slicerEstimate, .estimate: text.local("stima", "estimate")
        case .setpoint: text.local("richiesto", "requested")
        case .profile: text.local("profilo", "profile")
        default: ""
        }
        let amount = [value, fact.unit].filter { !$0.isEmpty }.joined(separator: " ")
        return [label, amount, basis, scope].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

private struct MemoryScene: NSViewRepresentable {
    let graph: MemoryGraph
    let hover: (MemoryGraph.Point) -> Void
    let click: (MemoryGraph.Point?) -> Void

    func makeNSView(context: Context) -> GraphSceneView {
        let view = GraphSceneView(frame: .zero)
        view.scene = MemorySceneLayout.scene(for: graph)
        view.backgroundColor = NSColor(srgbRed: 0.045, green: 0.065, blue: 0.10, alpha: 1)
        view.allowsCameraControl = true
        view.defaultCameraController.inertiaEnabled = true
        view.antialiasingMode = .multisampling4X
        view.points = graph.points
        view.setAccessibilityLabel("3D")
        return view
    }

    func updateNSView(_ view: GraphSceneView, context: Context) {
        view.hover = hover
        view.click = click
    }

    final class GraphSceneView: SCNView {
        var points: [MemoryGraph.Point] = []
        var hover: ((MemoryGraph.Point) -> Void)?
        var click: ((MemoryGraph.Point?) -> Void)?
        private var area: NSTrackingArea?
        private var pressed: NSPoint?
        private var last: Int?

        override func updateTrackingAreas() {
            if let area { removeTrackingArea(area) }
            let next = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseMoved, .activeInKeyWindow],
                                      owner: self, userInfo: nil)
            addTrackingArea(next)
            area = next
            super.updateTrackingAreas()
        }

        override func mouseMoved(with event: NSEvent) {
            let index = hit(event)
            guard last != index else { return }
            last = index
            if let index { hover?(points[index]) }
        }

        override func mouseDown(with event: NSEvent) {
            pressed = event.locationInWindow
            super.mouseDown(with: event)
        }

        override func mouseUp(with event: NSEvent) {
            super.mouseUp(with: event)
            guard let pressed, hypot(pressed.x - event.locationInWindow.x, pressed.y - event.locationInWindow.y) < 4 else { return }
            last = nil
            click?(hit(event).map { points[$0] })
        }

        private func hit(_ event: NSEvent) -> Int? {
            let at = convert(event.locationInWindow, from: nil)
            return hitTest(at, options: [.categoryBitMask: 2, .searchMode: SCNHitTestSearchMode.closest.rawValue])
                .first?.node.name.flatMap(Int.init).flatMap { points.indices.contains($0) ? $0 : nil }
        }
    }
}

enum MemorySceneLayout {
    static func scene(for graph: MemoryGraph) -> SCNScene {
        let scene = SCNScene()
        let root = scene.rootNode
        let models = graph.points.filter { $0.kind == .model }
        let radius = max(4.0, pow(Double(graph.points.count), 1.0 / 3.0) * 1.55)
        let modelPositions = Dictionary(uniqueKeysWithValues: models.enumerated().compactMap { index, point in
            point.prints.first.map {
                ($0.record.modelID, models.count == 1 ? SCNVector3Zero : position(index, count: models.count, radius: radius * 0.80))
            }
        })
        let spheres = Dictionary(uniqueKeysWithValues: MemoryGraph.Point.Kind.allCases.map { kind in
            let sphere = SCNSphere(radius: kind == .model ? 0.25 : 0.11)
            sphere.segmentCount = 10
            sphere.firstMaterial?.diffuse.contents = kind.tint
            sphere.firstMaterial?.lightingModel = .constant
            return (kind, sphere)
        })
        var vertices: [SCNVector3] = []
        for (index, point) in graph.points.enumerated() {
            let node = SCNNode(geometry: spheres[point.kind])
            node.name = String(index)
            node.categoryBitMask = 2
            let modelIDs = Set(point.prints.map(\.record.modelID)).sorted { $0.uuidString < $1.uuidString }
            let origins = modelIDs.compactMap { modelPositions[$0] }
            if point.kind == .model, let first = origins.first {
                node.position = first
                if models.count <= 18 { node.addChildNode(label(point.label)) }
            } else {
                let scatter = position(index, count: graph.points.count, radius: radius)
                let divisor = CGFloat(max(1, origins.count))
                let sum = origins.reduce(SCNVector3Zero) {
                    SCNVector3($0.x + $1.x, $0.y + $1.y, $0.z + $1.z)
                }
                node.position = SCNVector3(sum.x / divisor + scatter.x * 0.62,
                                           sum.y / divisor + scatter.y * 0.62,
                                           sum.z / divisor + scatter.z * 0.62)
                for origin in origins { vertices += [origin, node.position] }
            }
            root.addChildNode(node)
        }
        if !vertices.isEmpty {
            let source = SCNGeometrySource(vertices: vertices)
            let element = SCNGeometryElement(indices: vertices.indices.map(UInt32.init), primitiveType: .line)
            let edges = SCNGeometry(sources: [source], elements: [element])
            edges.firstMaterial?.lightingModel = .constant
            edges.firstMaterial?.diffuse.contents = NSColor(srgbRed: 0.36, green: 0.55, blue: 0.74, alpha: 0.45)
            root.addChildNode(SCNNode(geometry: edges))
        }

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.zFar = radius * 30
        camera.position = SCNVector3(0, 0, radius * 3.1)
        root.addChildNode(camera)
        return scene
    }

    private static func position(_ index: Int, count: Int, radius: Double) -> SCNVector3 {
        let y = 1 - 2 * (Double(index) + 0.5) / Double(max(1, count))
        let phase = Double(index) * Double.pi * (3 - sqrt(5))
        let radial = sqrt(max(0, 1 - y * y))
        return SCNVector3(radius * radial * cos(phase), radius * y, radius * radial * sin(phase))
    }

    private static func label(_ name: String) -> SCNNode {
        let text = SCNText(string: String(name.prefix(24)), extrusionDepth: 0)
        text.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        text.firstMaterial?.lightingModel = .constant
        text.firstMaterial?.diffuse.contents = NSColor.white
        let node = SCNNode(geometry: text)
        node.scale = SCNVector3(0.024, 0.024, 0.024)
        node.position = SCNVector3(0.25, 0.16, 0)
        node.constraints = [SCNBillboardConstraint()]
        return node
    }
}

extension MemoryGraph.Point.Kind: CaseIterable {
    package static var allCases: [Self] { [.model, .tag, .datum, .article, .term] }

    var tint: NSColor {
        switch self {
        case .model: NSColor(srgbRed: 0.35, green: 0.80, blue: 1, alpha: 1)
        case .tag: NSColor(srgbRed: 0.48, green: 0.93, blue: 0.71, alpha: 1)
        case .datum: NSColor(srgbRed: 1, green: 0.73, blue: 0.40, alpha: 1)
        case .article: NSColor(srgbRed: 0.80, green: 0.68, blue: 1, alpha: 1)
        case .term: NSColor(srgbRed: 0.94, green: 0.58, blue: 0.76, alpha: 1)
        }
    }
}
