import SceneKit

typealias Point3 = SIMD3<Float>

/// Dozy's rig. Local +Z faces forward, +Y is up, and the floor is at y = 0.
final class DozyModel {
    let scene = SCNScene()
    let camera = SCNNode()
    let root = SCNNode()
    let head = SCNNode()
    let bib = SCNNode()
    let trunk = SCNNode()
    let haunches = SCNNode()
    let spine = SCNNode()
    let mantle = SCNNode()
    let bowl = WaterBowl()
    private(set) var ears: [SCNNode] = []
    let tail = SCNNode()
    let jawFringe = SCNNode()
    let eyes = [PersianEye(side: -1), PersianEye(side: 1)]
    let feet = [SCNNode(), SCNNode()]
    let hands = [SCNNode(), SCNNode()]
    let fur = 0x201C1B
    let plume = (0..<30).map { _ in SCNNode() }

    init() {
        scene.background.contents = NSColor.clear
        scene.rootNode.addChildNode(root)
        scene.rootNode.addChildNode(camera)
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.screenSpaceAmbientOcclusionIntensity = 0.62
        camera.camera?.screenSpaceAmbientOcclusionRadius = 0.32
        camera.simdEulerAngles.x = -0.14
        light(.ambient, 0xFFF3E7, 351, .zero)
        light(.directional, 0xFFF0D3, 1330, Point3(-0.547, 0.92, 0))
        light(.directional, 0xF3F7FF, 2780, Point3(-0.56, -2.338, 0))
        light(.directional, 0xFFD4AB, 3110, Point3(-0.22, 2.281, 0))
        // Reflect a softer frontal light in the corneas without bleaching
        // the black coat. The highlights follow the view as the cat turns.
        light(.directional, 0xFFFAED, 849, Point3(-0.339, 0.419, 0), mask: PersianEye.lightMask)
        light(.directional, 0xE0EFFA, 253, Point3(-0.187, -0.96, 0), mask: PersianEye.lightMask)
        for node in [head, bib, trunk, haunches, bowl.node, tail] + feet + hands { root.addChildNode(node) }
        for (index, node) in plume.enumerated() {
            root.addChildNode(node)
            node.geometry = brush(seed: index)
        }
        // Keep the grooms upright as the cat bows, so the hair always
        // falls toward the ground instead of swinging forward with the spine.
        for panel in PersianCoat.allCases {
            let parent = switch panel {
            case .ruff: trunk
            case .flanks: haunches
            case .bib: bib
            case .back: spine
            }
            if panel != .bib { ball(parent, fur, .zero, panel.radii) }
            _ = part(parent, panel.geometry(), fur)
        }
        PersianFace.build(on: head, bib: bib)
        haunches.addChildNode(SCNNode(geometry: PersianCoat.trousers()))
        head.addChildNode(jawFringe)
        jawFringe.geometry = PersianFace.jawFringe()
        root.addChildNode(mantle)
        mantle.geometry = PersianCoat.mantle()
        root.addChildNode(spine)
        for i in 0...1 {
            let s: Float = i == 0 ? -1 : 1
            head.addChildNode(eyes[i].node)
            ears.append(PersianFace.ear(on: head, s))
        }
    }

    private func light(_ type: SCNLight.LightType, _ rgb: Int, _ intensity: CGFloat, _ rotation: Point3, mask: Int = 1) {
        let lamp = SCNNode()
        lamp.light = SCNLight()
        lamp.light?.type = type
        lamp.light?.color = color(rgb)
        lamp.light?.intensity = intensity
        lamp.light?.categoryBitMask = type == .ambient ? 1 | PersianEye.lightMask : mask
        lamp.simdEulerAngles = rotation
        scene.rootNode.addChildNode(lamp)
    }

    private func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private func part(_ parent: SCNNode, _ geometry: SCNGeometry, _ rgb: Int) -> SCNNode {
        let node = SCNNode(geometry: geometry)
        parent.addChildNode(node)
        geometry.materials = [surface(rgb)]
        return node
    }

    private func surface(_ rgb: Int) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color(rgb)
        material.lightingModel = .lambert
        if rgb == fur {
            material.lightingModel = .blinn
            material.specular.contents = color(0x302E38)
            material.shininess = 0.055
        }
        return material
    }

    @discardableResult
    private func ball(_ parent: SCNNode, _ rgb: Int, _ center: Point3, _ radii: Point3) -> SCNNode {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = radii.x > 0.5 ? 64 : 28
        let node = part(parent, sphere, rgb)
        node.simdPosition = center
        node.simdScale = radii
        return node
    }

    /// Local +Y runs along the tail. Lay the fibres back along the curve,
    /// with a different but repeatable comb pattern at each station.
    private func brush(seed: Int) -> SCNGeometry {
        var strands = DozySurface()
        let station = Float(seed)
        let cap = smooth(22, 30, station)
        for i in 0..<675 {
            let f = Float(i), angle = 2.399963 * f + Float(seed) * 0.372
            let variation = sin(Float(i*i % 1279) * 3.167 + Float(seed))
            let n = Point3(cos(angle), 0, sin(angle))
            let across = Point3(-n.z, 0, n.x)
            // Sloping tracks of long guard hairs over a closer undercoat.
            // Adjacent stations share a lock, but not its exact tip or glint.
            let offset = 2 * (Float((i * 613 + seed * 127) % 1327) / 1327) - 1
            let root = n * (0.26 - 0.103 * cap) + Point3(0, 0.104 * offset, 0)
            let phase = 8 * angle + 0.35 * station + sin(3 * angle - 0.27 * station)
            let lock = cos(phase), guardHair = i % 3 == 0
            let radial = 0.146 + 0.113 * lock + 0.063 * variation - 0.33 * cap
            let length = (guardHair ? 0.895 : 0.571) + 0.124 * offset + 0.097 * lock
            let sweep = 0.113 * sin(phase) + 0.047 * variation
            let flow = Point3(0, length * (1 - 0.41 * cap), 0) + across * sweep + n * radial
            let normal = simd_normalize(n + across * (0.257 * sin(phase) + 0.083 * variation) + Point3(0, 0.26 * cap, 0))
            let silk = Point3(1.86,1.61,1.38) * smooth(0.24,1,variation) * (0.71 + 0.44 * lock)
            let colour = Point3(0.89,0.692,0.591) * (0.97 + 0.305 * offset) + silk
            strands.hair(root, direction: flow, normal: normal, width: guardHair ? 0.0034 : 0.0068,
                         colour: colour, lift: (0.171 + 0.053 * offset) * (1 - 0.433 * cap),
                         crimp: 0.038 + 0.017 * variation, wave: 0.44 * station + 3 * angle, segments: guardHair ? 7 : 4)
        }
        // Silky overhairs split into small swept fans along the plume.
        // Offset the parts between stations to avoid concentric bands.
        for fan in 0..<6 {
            let angle = Float(fan) * 1.0472 + 0.219 * station
            let wave = sin(3 * angle + 0.37 * station)
            for i in 0..<21 {
                let f = Float(i), noise = sin(3.81 * f + angle)
                let a = angle + 0.211 * noise
                let n = Point3(cos(a),0,sin(a))
                let root = n * (0.313 - 0.17 * cap) + Point3(0,0.119 * cos(f),0)
                let fall = (0.879 + 0.179 * wave + 0.086 * noise) * (1 - 0.474 * cap)
                let flow = n * (0.218 - 0.415 * cap) + Point3(-n.z,0,n.x) * (0.152 * wave) + Point3(0,fall,0)
                let colour = Point3(2.71,2.19,1.814) * (1.12 + 0.53 * wave + 0.31 * noise)
                strands.hair(root, direction: flow, normal: n, width: 0.0041, colour: colour,
                             lift: (0.218 + 0.076 * noise) * (1 - 0.54 * cap), crimp: 0.069,
                             wave: angle + 0.271 * noise, featherRoot: true, segments: 8)
            }
        }
        return strands.geometry(.velvet(0.105))
    }

    /// Sweep tapered cross sections along the tail's centreline.
    func tube(_ path: [Point3]) {
        var vertices = [SCNVector3](), normals = [SCNVector3](), indices = [Int32]()
        let rings = path.count - 1, sides = 20
        var axis = Point3(0, 0, 1)
        for i in 0...rings {
            let center = path[i]
            let tangent = simd_normalize(path[min(i+1,rings)] - path[max(i-1,0)])
            let radius = 0.26 * sqrt(max(0, 1 - pow(Float(i) / Float(rings), 8)))
            if abs(simd_dot(axis, tangent)) > 0.99 { axis = abs(tangent.x) < 0.9 ? Point3(1,0,0) : Point3(0,0,1) }
            let v = simd_normalize(simd_cross(tangent, axis))
            axis = simd_cross(v, tangent)
            for j in 0..<sides {
                let angle = Float(j) * 2 * .pi / Float(sides)
                let normal = axis * cos(angle) + v * sin(angle)
                vertices.append(SCNVector3(center + normal * radius))
                normals.append(SCNVector3(normal))
                if i < rings {
                    let k = Int32(i * sides + j), next = Int32(i * sides + (j + 1) % sides), n = Int32(sides)
                    indices += [k, next, k+n, next, next+n, k+n]
                }
            }
        }
        let mesh = SCNGeometry(sources: [.init(vertices: vertices), .init(normals: normals)],
                               elements: [.init(indices: indices, primitiveType: .triangles)])
        mesh.materials = [tail.geometry?.firstMaterial ?? surface(fur)]
        tail.geometry = mesh
    }
}
