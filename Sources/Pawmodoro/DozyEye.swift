import SceneKit

/// The iris stays fixed while the upper and lower eyelids glide over a
/// convex cornea. Only a blink needs a new pair of lid strips.
final class PersianEye {
    static let lightMask = 2
    let node = SCNNode()
    private let lids = SCNNode()
    private let side: Float
    private let lidMaterial = SCNMaterial.velvet(0.098)
    private var lastClosure: Float = -1

    init(side: Float) {
        self.side = side
        node.simdPosition = Point3(side * PersianFace.eyeX, PersianFace.eyeY, 0.9)
        var lens = DozySurface()
        lens.patch(150, 127) { u, v in
            let x = (u - 0.5) * 0.435
            let arc = opening(x)
            let y = arc.lower + (arc.upper - arc.lower) * v
            return (Point3(x, y, cornea(x, y)), iris(x, y, edge: min(v, 1-v)))
        }
        let material = SCNMaterial()
        // The iris is under a curved glossy surface. SceneKit computes the
        // reflections in camera space, so the glint slides as the head turns.
        material.lightingModel = .phong
        material.diffuse.contents = NSColor.white
        material.specular.contents = NSColor(white: 0.52, alpha: 1)
        material.shininess = 1
        let surface = SCNNode(geometry: lens.geometry(material))
        surface.categoryBitMask = Self.lightMask
        node.addChildNode(surface)
        node.addChildNode(lids)
        blink(0)
    }

    private func opening(_ x: Float) -> (lower: Float, upper: Float) {
        let u = x / 0.2175
        let arch = sqrt(max(0, 1 - u*u))
        let line = side * x * 0.017 + 0.006
        return (line - 0.19 * arch, line + 0.197 * arch)
    }

    private func cornea(_ x: Float, _ y: Float) -> Float {
        sqrt(max(0.001, 0.328 * 0.328 - x*x - y*y)) - 0.176 - side * 0.162 * x
    }

    private func iris(_ x: Float, _ y: Float, edge: Float) -> Point3 {
        let a = atan2(y, x), r = hypot(x,y) / 0.193
        let ray = a + 0.007 * sin(37 * a + 8 * r)
        let fibre = 0.151 * sin(131 * ray) + 0.093 * sin(79 * ray + 17 * r) + 0.118 * cos(41 * ray - 5 * r)
        let ring = 0.602 + 0.194 * bell((r - 0.734) / 0.161) + fibre + 0.107 * cos(6 * a + r * 5)
        let pupil = hypot((x - 0.002 + side * 0.002 - 0.109 * y) / 0.069, (y - 0.026) / 0.112)
        let border = smooth(0.929, 1.089, pupil) * (1 - smooth(0.805, 1.037, r))
        let shadow = 1 - 0.769 * smooth(-0.011, 0.188, y + 1.437 * x*x)
        let gold = bell((r - 0.664) / 0.169)
        let mottling = 0.91 + 0.131 * sin(47*x + 9*r) * cos(97*y + 6*r) + 0.108 * sin(171*x - 23*y)
        let copper = Point3(0.427 + 0.124 * gold, 0.233 + 0.11 * gold, 0.076 + 0.092 * gold) * (ring * border * shadow * mottling)
        let pane = bell((x - 0.067 - y * 0.12) / 0.024) * bell((y - 0.041 + x * 0.153) / 0.029)
        let glint = bell((x - 0.097) / 0.012) * bell((y - 0.054) / 0.017)
        let sky = bell((y - 0.052 + x*x) / 0.073) * bell(x / 0.131)
        let blue = Point3(0.014, 0.027, 0.029) * sky + Point3(0.52, 0.685, 0.699) * (pane + 0.826 * glint) * (1 + side * 0.48)
        let shade = Point3(0.004, 0.003, 0.005) + copper + blue
        return shade * smooth(0, 0.189, edge)
    }

    func blink(_ closure: Float) {
        guard closure != lastClosure else { return }
        lastClosure = closure
        var skin = DozySurface()
        for sign: Float in [-1,1] {
            func lid(_ u: Float, _ v: Float) -> (Point3, Point3) {
                let x = (u - 0.5) * 0.435
                let arc = opening(x)
                let edge = sign > 0 ? arc.upper : arc.lower
                let arch = sqrt(max(0, 1 - x*x / (0.2175 * 0.2175)))
                let shut = arc.lower * 0.669 + arc.upper * 0.331
                let limit = edge + (shut - edge) * closure - sign * 0.008 * arch
                let outer = 0.017 * side * x + 0.006 + sign * 0.321 * arch
                let s = x * (1 + 0.453 * v)
                let y = limit + (outer - limit) * v
                let distance = abs(y - limit)
                let roll = bell((distance - 0.011) / 0.009)
                let skinZ = PersianFace.front(s + side * PersianFace.eyeX, y + PersianFace.eyeY) - 0.9
                let seal = smooth(0.966, 1.38, hypot(s / 0.218, (y - 0.006 - 0.017 * side * s) / 0.197))
                let z = (cornea(s,y) + 0.007 + 0.006 * roll) * (1 - seal) + (skinZ - 0.005) * seal
                let grain = 0.108 * sin(u * 433 + 33 * v + 2 * cos(u * 43 + 18 * v))
                let tone = 0.089 + (0.64 + grain) * smooth(0.013,0.06,distance) + 0.412 * roll
                return (Point3(s,y,z), Point3(repeating:tone))
            }
            skin.patch(88, 24, reverse: sign < 0, sample: lid)
            for i in 0..<635 {
                let u = (Float(i) + 0.5) / 635
                let w = sin(Float(i*i % 223) * 3.63)
                let v = 0.081 + 0.449 * abs(w)
                let root = lid(u, v).0
                // Blend the outer lashes back into the cheek rather than
                // projecting dark slivers across the inner tear duct.
                let inner = smooth(0.02, 0.175, -root.x * side)
                let direction = lid(u, v + 0.118).0 - root
                let flow = (direction + Point3(side * 0.016, 0, 0)) * (1 - 0.78 * inner)
                let normal = simd_normalize(Point3(root.x * 1.6, sign * 0.083, 1))
                skin.hair(root, direction: flow, normal: normal, width: 0.002,
                          colour: Point3(repeating: 0.768 + 0.14 * w), lift: 0.003, segments: 2)
            }
        }
        lids.geometry = skin.geometry(lidMaterial)
    }
}
