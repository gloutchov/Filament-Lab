import AppKit
import SceneKit
import SwiftUI
import FilamentLabCore

struct MemoryMapScene: NSViewRepresentable {
    let graph: MemoryGraph
    let selectedID: String?
    let resetCount: Int
    let select: (String) -> Void

    func makeNSView(context: Context) -> MemoryMapSceneView {
        MemoryMapSceneView(graph: graph)
    }

    func updateNSView(_ view: MemoryMapSceneView, context: Context) {
        view.select = select
        view.show(pointID: selectedID, resetCount: resetCount)
    }
}

@MainActor
final class MemoryMapSceneView: SCNView {
    private let graph: MemoryGraph
    private let nodes: [String: SCNNode]
    private let orbit = SCNNode()
    private let camera = SCNNode()
    private let connections = SCNNode()
    private let fullConnections: SCNGeometry?
    private var selectedID: String?
    private var resetCount = 0
    private var center = SCNVector3Zero
    private var radius = 1.0
    private var zoom = 1.0
    private var yaw: CGFloat = 0
    private var pitch: CGFloat = 0
    private var mouseOrigin: NSPoint?
    private var mousePrevious: NSPoint?
    private var didDrag = false
    var select: ((String) -> Void)?

    init(graph: MemoryGraph) {
        self.graph = graph
        let nodes = Self.makeNodes(for: graph)
        self.nodes = nodes
        fullConnections = Self.geometry(for: graph.links, nodes: nodes, focused: false)
        super.init(frame: .zero, options: nil)

        let scene = SCNScene()
        nodes.values.forEach(scene.rootNode.addChildNode)
        scene.rootNode.addChildNode(connections)
        scene.rootNode.addChildNode(orbit)
        orbit.addChildNode(camera)
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.projectionDirection = .vertical
        self.scene = scene
        pointOfView = camera
        backgroundColor = NSColor(srgbRed: 0.045, green: 0.065, blue: 0.10, alpha: 1)
        antialiasingMode = .multisampling4X
        setAccessibilityLabel("3D")
        frameSelection(nil)
    }

    required init?(coder: NSCoder) { nil }

    func show(pointID: String?, resetCount: Int) {
        guard selectedID != pointID || self.resetCount != resetCount else { return }
        if self.resetCount != resetCount {
            yaw = 0
            pitch = 0
        }
        self.resetCount = resetCount
        selectedID = pointID
        zoom = 1
        frameSelection(pointID)
    }

    override func layout() {
        super.layout()
        updateCamera()
    }

    override func scrollWheel(with event: NSEvent) {
        let delta = Double(event.scrollingDeltaY)
        changeZoom(by: delta * (event.hasPreciseScrollingDeltas ? 0.004 : 0.11))
    }

    override func magnify(with event: NSEvent) {
        changeZoom(by: Double(event.magnification))
    }

    override func mouseDown(with event: NSEvent) {
        mouseOrigin = event.locationInWindow
        mousePrevious = mouseOrigin
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let origin = mouseOrigin, let previous = mousePrevious else { return }
        let current = event.locationInWindow
        guard didDrag || hypot(current.x - origin.x, current.y - origin.y) >= 4 else { return }
        didDrag = true
        yaw -= (current.x - previous.x) * 0.008
        pitch = min(1.5, max(-1.5, pitch + (current.y - previous.y) * 0.008))
        mousePrevious = current
        updateCamera()
    }

    override func mouseUp(with event: NSEvent) {
        defer { mouseOrigin = nil; mousePrevious = nil }
        guard let origin = mouseOrigin, !didDrag else { return }
        let location = event.locationInWindow
        guard hypot(location.x - origin.x, location.y - origin.y) < 4 else { return }
        let point = convert(location, from: nil)
        let hits = hitTest(point, options: [.categoryBitMask: 2, .ignoreHiddenNodes: true,
                                           .searchMode: SCNHitTestSearchMode.closest.rawValue])
        if let id = hits.first?.node.name { select?(id) }
    }

    private func frameSelection(_ id: String?) {
        let links = id.map(graph.directLinks) ?? graph.links
        let visible = id.map { id in
            links.reduce(into: Set([id])) { points, link in
                points.insert(link.printID)
                points.insert(link.pointID)
            }
        }
        var positions: [SCNVector3] = []
        for (key, node) in nodes {
            node.isHidden = visible.map { !$0.contains(key) } ?? false
            let scale: CGFloat = (key == id) ? 1.5 : 1
            node.scale = SCNVector3(scale, scale, scale)
            if !node.isHidden { positions.append(node.position) }
        }
        connections.geometry = id == nil ? fullConnections : Self.geometry(for: links, nodes: nodes, focused: true)
        if let first = positions.first {
            var low = first
            var high = first
            for point in positions.dropFirst() {
                low = SCNVector3(min(low.x, point.x), min(low.y, point.y), min(low.z, point.z))
                high = SCNVector3(max(high.x, point.x), max(high.y, point.y), max(high.z, point.z))
            }
            center = SCNVector3((low.x + high.x) / 2, (low.y + high.y) / 2, (low.z + high.z) / 2)
            let furthest = positions.map { point in
                hypot(hypot(point.x - center.x, point.y - center.y), point.z - center.z)
            }.max() ?? 0
            radius = max(0.75, Double(furthest) + 0.40)
        }
        updateCamera()
    }

    private func changeZoom(by delta: Double) {
        guard delta.isFinite else { return }
        zoom = min(12, max(0.35, zoom * exp(delta)))
        updateCamera()
    }

    private func updateCamera() {
        orbit.position = center
        orbit.eulerAngles = SCNVector3(pitch, yaw, 0)
        camera.position = SCNVector3(0, 0, radius * 3)
        camera.camera?.zNear = 0.01
        camera.camera?.zFar = radius * 8
        let aspect = Double(max(1, bounds.height) / max(1, bounds.width))
        camera.camera?.orthographicScale = radius * 1.18 * max(1, aspect) / zoom
    }

    private static func makeNodes(for graph: MemoryGraph) -> [String: SCNNode] {
        let prints = graph.points.filter { $0.kind == .print }
        let radius = max(4.0, pow(Double(graph.points.count), 1.0 / 3.0) * 1.55)
        let printPositions = Dictionary(uniqueKeysWithValues: prints.enumerated().map { index, point in
            (point.id, prints.count == 1 ? SCNVector3Zero : position(index, count: prints.count, radius: radius * 0.80))
        })
        let spheres = Dictionary(uniqueKeysWithValues: MemoryGraph.Point.Kind.allCases.map { kind in
            let sphere = SCNSphere(radius: kind == .print ? 0.25 : 0.11)
            sphere.segmentCount = 10
            sphere.firstMaterial?.diffuse.contents = kind.tint
            sphere.firstMaterial?.lightingModel = .constant
            return (kind, sphere)
        })
        return Dictionary(uniqueKeysWithValues: graph.points.enumerated().map { index, point in
            let node = SCNNode(geometry: spheres[point.kind])
            node.name = point.id
            node.categoryBitMask = 2
            if let printPosition = printPositions[point.id] {
                node.position = printPosition
                if prints.count <= 18 { node.addChildNode(label(point.label)) }
            } else {
                let scatter = position(index, count: graph.points.count, radius: radius)
                let origins = graph.directLinks(to: point.id).compactMap { printPositions[$0.printID] }
                let divisor = CGFloat(max(1, origins.count))
                let sum = origins.reduce(SCNVector3Zero) {
                    SCNVector3($0.x + $1.x, $0.y + $1.y, $0.z + $1.z)
                }
                node.position = SCNVector3(sum.x / divisor + scatter.x * 0.62,
                                           sum.y / divisor + scatter.y * 0.62,
                                           sum.z / divisor + scatter.z * 0.62)
            }
            return (point.id, node)
        })
    }

    private static func geometry(for links: [MemoryGraph.Link],
                                 nodes: [String: SCNNode], focused: Bool) -> SCNGeometry? {
        let vertices = links.flatMap { link -> [SCNVector3] in
            guard let print = nodes[link.printID], let point = nodes[link.pointID] else { return [] }
            return [print.position, point.position]
        }
        guard !vertices.isEmpty else { return nil }
        let source = SCNGeometrySource(vertices: vertices)
        let element = SCNGeometryElement(indices: vertices.indices.map(UInt32.init), primitiveType: .line)
        let edges = SCNGeometry(sources: [source], elements: [element])
        edges.firstMaterial?.lightingModel = .constant
        edges.firstMaterial?.diffuse.contents = NSColor(srgbRed: 0.48, green: 0.66, blue: 0.84,
                                                        alpha: focused ? 0.85 : 0.5)
        return edges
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

extension MemoryGraph.Point.Kind {
    var tint: NSColor {
        switch self {
        case .print: NSColor(srgbRed: 0.35, green: 0.80, blue: 1, alpha: 1)
        case .tag: NSColor(srgbRed: 0.48, green: 0.93, blue: 0.71, alpha: 1)
        case .datum: NSColor(srgbRed: 1, green: 0.73, blue: 0.40, alpha: 1)
        case .article: NSColor(srgbRed: 0.80, green: 0.68, blue: 1, alpha: 1)
        case .term: NSColor(srgbRed: 0.94, green: 0.58, blue: 0.76, alpha: 1)
        }
    }
}
