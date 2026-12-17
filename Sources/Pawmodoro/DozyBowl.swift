import SceneKit
import PawmodoroKit

final class WaterBowl {
    static let surface = Point3(0, 0.367, 2.126)
    let node = SCNNode()
    private let tongue = SCNNode()
    private let ring = SCNNode(geometry: SCNTorus(ringRadius: 1, pipeRadius: 0.024))

    init() {
        node.simdPosition = Self.surface
        // Revolve a shallow foot, flared wall and rolled ceramic rim.
        let profile: [SIMD2<Float>] = [[0.01,-0.361],[0.427,-0.361],[0.464,-0.344],[0.475,-0.316],
                                      [0.547,-0.264],[0.617,-0.154],[0.657,-0.032],[0.66,0.016],
                                      [0.646,0.039],[0.627,0.043],[0.607,0.027],[0.591,-0.041]]
        var shell = DozySurface()
        shell.patch(96, profile.count-1, reverse: true) { u, v in
            let point = profile[Int((v * Float(profile.count-1)).rounded())]
            let angle = u * 2 * .pi
            let tint = Point3(0.062, 0.516, 0.573) + Point3(0.523, 0.367, 0.306) * smooth(0.61, 0.749, v)
            return (Point3(point.x * cos(angle), point.y, point.x * sin(angle)), tint)
        }
        let glaze = SCNMaterial()
        glaze.lightingModel = .blinn
        glaze.specular.contents = NSColor(white: 0.83, alpha: 1)
        glaze.shininess = 0.64
        node.addChildNode(SCNNode(geometry: shell.geometry(glaze)))
        let water = SCNNode(geometry: SCNCylinder(radius: 0.609, height: 0.021))
        water.simdPosition.y = -0.0105
        let pool = SCNMaterial()
        pool.diffuse.contents = NSColor(srgbRed: 0.173, green: 0.502, blue: 0.594, alpha: 1)
        pool.lightingModel = .blinn
        water.geometry?.materials = [pool]
        node.addChildNode(water)
        let ripple = SCNMaterial()
        ripple.lightingModel = .constant
        ripple.diffuse.contents = NSColor(srgbRed: 0.812, green: 0.971, blue: 1, alpha: 1)
        ring.geometry?.materials = [ripple]
        node.addChildNode(ring)
        node.addChildNode(tongue)
    }

    func update(_ pose: RestRoutine, mouth: Point3) {
        node.isHidden = pose.move != .drink
        guard !node.isHidden else { return }
        node.opacity = CGFloat(pose.hydration)
        let reach = Float(pose.tongue), ripple = Float(pose.ripple)
        tongue.isHidden = reach == 0
        ring.isHidden = ripple == 0
        ring.simdScale = Point3(repeating: 0.047 + ripple * 0.491)
        ring.opacity = CGFloat(0.89 * (1 - ripple * ripple))
        guard reach > 0 else { return }
        let root = mouth - Self.surface
        var mesh = DozySurface()
        mesh.patch(28, 14) { u, v in
            let t = v * reach
            let angle = 2 * Float.pi * u
            let radius = 0.061 * sqrt(1 - pow(v, 7))
            let center = root * (1 - t) + Point3(0, 0, 0.092 * sin(t * .pi))
            return (center + Point3(radius * cos(angle), 0, radius * 0.44 * sin(angle)), Point3(0.575, 0.151, 0.163))
        }
        tongue.geometry = mesh.geometry(tongue.geometry?.firstMaterial ?? SCNMaterial())
    }
}
