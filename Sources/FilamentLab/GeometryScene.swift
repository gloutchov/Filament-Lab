import AppKit
import SceneKit
import SwiftUI
import FilamentLabCore

struct GeometryScene: NSViewRepresentable {
    let preview: GeometryPreview
    let resetCount: Int
    let accessibilityTitle: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = Self.scene(for: preview)
        view.backgroundColor = NSColor(srgbRed: 0.045, green: 0.065, blue: 0.10, alpha: 1)
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        view.defaultCameraController.inertiaEnabled = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.setAccessibilityLabel(accessibilityTitle)
        context.coordinator.reset(view)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        guard context.coordinator.resetCount != resetCount else { return }
        context.coordinator.resetCount = resetCount
        context.coordinator.reset(view)
    }

    static func scene(for preview: GeometryPreview) -> SCNScene {
        let scene = SCNScene()
        let vertices = vertexSource(preview.positions, semantic: .vertex)
        let normals = vertexSource(preview.normals, semantic: .normal)
        let indices = preview.triangleIndices.withUnsafeBytes { Data($0) }
        let faces = SCNGeometryElement(data: indices, primitiveType: .triangles,
                                       primitiveCount: preview.triangleIndices.count / 3,
                                       bytesPerIndex: MemoryLayout<UInt32>.stride)
        let geometry = SCNGeometry(sources: [vertices, normals], elements: [faces])
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(srgbRed: 0.38, green: 0.70, blue: 0.90, alpha: 1)
        material.isDoubleSided = true
        material.lightingModel = .lambert
        geometry.firstMaterial = material
        scene.rootNode.addChildNode(SCNNode(geometry: geometry))

        let camera = SCNNode()
        camera.name = "geometry-camera"
        camera.camera = SCNCamera()
        camera.camera?.zNear = 0.01
        camera.camera?.zFar = 100
        frameCamera(camera)
        scene.rootNode.addChildNode(camera)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 440
        scene.rootNode.addChildNode(ambient)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 1_100
        key.position = SCNVector3(3, 5, 6)
        key.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(key)
        return scene
    }

    private static func frameCamera(_ camera: SCNNode) {
        camera.position = SCNVector3(1.45, 1.12, 2.00)
        camera.look(at: SCNVector3Zero, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        camera.camera?.fieldOfView = 45
    }

    private static func vertexSource(_ values: [SIMD3<Float>], semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
        SCNGeometrySource(data: values.withUnsafeBytes { Data($0) }, semantic: semantic,
                          vectorCount: values.count, usesFloatComponents: true, componentsPerVector: 3,
                          bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                          dataStride: MemoryLayout<SIMD3<Float>>.stride)
    }

    @MainActor
    final class Coordinator {
        var resetCount = 0

        func reset(_ view: SCNView) {
            guard let camera = view.scene?.rootNode.childNode(withName: "geometry-camera", recursively: false) else {
                return
            }
            let controller = view.defaultCameraController
            controller.stopInertia()
            view.pointOfView = camera
            controller.pointOfView = camera
            controller.target = SCNVector3Zero
            GeometryScene.frameCamera(camera)
        }
    }
}
