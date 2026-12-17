import SceneKit

extension PersianFace {
    static func ear(on head: SCNNode, _ side: Float) -> SCNNode {
        // Roll a closed shell from the back, over a variable-thickness helix,
        // then down the concha into the shadowed ear canal.
        func shell(_ angle: Float, _ arc: Float) -> (Point3, Point3) {
            let radius = sin(arc * .pi)
            let v = radius * sin(angle), u = radius * cos(angle)
            let x = 0.178 * v + 0.326 * u * (1 - 0.634 * v)
            let y = 0.425 * v + 0.065 * v * v
            let front = smooth(0.4, 0.68, arc)
            let helix = bell((arc - 0.581 - 0.033 * u) / (0.105 + 0.016 * v))
            let fold = bell((u + 0.38 - 0.117 * sin(v * 6)) / 0.14) * bell((v + 0.12) / 0.51)
            let recess = 0.295 * front * (1 - radius * radius)
            let z = 0.132 * v - 0.156 * u - 0.142 * cos(arc * .pi)
                + 0.065 * helix + 0.074 * front * fold - recess
            let skin = Point3(7.91, 3.428, 1.61) * (0.631 + 0.53 * radius + 0.251 * fold)
            let blend = smooth(0.567, 0.726, arc)
            return (Point3(side * x, y, z), Point3(repeating: 0.77 + 0.29 * helix) * (1 - blend) + skin * blend)
        }
        var ear = DozySurface()
        ear.patch(92, 48, reverse: side < 0) { u, v in shell(2 * .pi * u, v) }
        let node = SCNNode(geometry: ear.geometry(.velvet(0.09)))
        node.simdPosition = Point3(side * 0.922, 0.758, 0.222)
        head.addChildNode(node)
        var hair = DozySurface()
        let count = 5200
        for i in 0..<count {
            let f = Float(i), arc = 0.113 + 0.791 * f / Float(count)
            let angle = f * 2.399963 + 0.051 * sin(f * 33.65), root = shell(angle, arc).0
            let variation = sin(Float(i*i % 727) * 1.61)
            let inner = smooth(0.522, 0.701, arc)
            let angleStep = shell(angle + 0.007, arc).0 - root
            let across = shell(angle, arc + 0.004).0 - root
            let normal = side * simd_normalize(simd_cross(angleStep, across))
            let rootFan = 1 - smooth(-0.32, 0.12, root.y)
            let length = (0.086 + 0.157 * inner + 0.119 * rootFan) * (1 + 0.448 * variation)
            let comb = Point3(side * (0.29 + 0.255 * variation), 0.83 - inner * 0.54, 0.19 + inner * 0.365)
                + rootFan * Point3(-0.373 * side, 0.454, 0.541)
            let flow = comb - normal * (0.754 * simd_dot(normal, comb))
            hair.hair(root, direction: flow * length, normal: normal, width: 0.0054 - inner * 0.0031,
                      colour: Point3(repeating: 0.637 + 0.663 * inner + 0.286 * variation), lift: 0.017, segments: 2)
        }
        for i in 0..<121 {
            let f = Float(i), w = sin(f * 3.41)
            let root = shell(-3.297 + 0.298 * w, 0.627 + 0.109 * cos(f * 0.531)).0
            let length = 0.704 + 0.154 * sin(13 * f) + 0.019 * side
            let flow = Point3(side * length, -0.416 + 0.129 * sin(f * 1.418), -0.039 + 0.071 * w)
            let tint = Point3(2.91, 2.74, 2.53) * (1.428 + w)
            hair.hair(root, direction: flow, normal: Point3(0, 0.36, 0.933), width: 0.0028,
                      colour: tint, lift: 0.072, arch: 0.144 + 0.057 * sin(f), crimp: 0.013 * w, wave: f, segments: 7)
        }
        node.addChildNode(SCNNode(geometry: hair.geometry(.velvet(0.14))))
        return node
    }
}
