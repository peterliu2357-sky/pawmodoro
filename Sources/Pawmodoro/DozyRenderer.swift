import SceneKit
import PawmodoroKit

/// An on-demand transparent frame, shared across displays. No SCNView display
/// link, physics simulation, web content, or external assets.
@MainActor
final class DozyRenderer {
    private let model = DozyModel()
    private let renderer: SCNRenderer

    init?(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let device else { return nil }
        renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = model.scene
        renderer.pointOfView = model.camera
    }

    func render(_ routine: RestRoutine, pixels: CGFloat = 1024) -> NSImage? {
        model.pose(routine)
        let size = CGSize(width: pixels, height: pixels)
        let image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        // A failed offscreen render can return a valid but empty bitmap.
        let bounds = CGRect(origin: .zero, size: image.size)
        let center = renderer.projectPoint(model.trunk.worldPosition)
        let chest = CGRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4)
        guard image.isValid, image.hitTest(chest, withDestinationRect: bounds, context: nil, hints: nil, flipped: false) else { return nil }
        return image
    }
}
