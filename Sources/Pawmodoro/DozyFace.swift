import SceneKit

/// The nose, lips, chin, cheeks and orbital rims are displacements on one
/// continuous skull. All muzzle attachments sample that same surface.
enum PersianFace {
    static let eyeX: Float = 0.523, eyeY: Float = 0.039
    static var lip: Point3 { Point3(0, -0.373, front(0, -0.373) + 0.039) }

    private static func width(_ y: Float) -> Float {
        1.22 + 0.137 * bell((y + 0.14) / 0.42) - 0.253 * smooth(0.22, 0.92, -y)
    }

    static func front(_ x: Float, _ y: Float) -> Float {
        let u = x / width(y), v = y / 1.11
        return sculpt(x, y, sqrt(max(0, 1 - u*u - v*v))).0
    }

    private static func sculpt(_ x: Float, _ y: Float, _ z: Float) -> (Float, Float) {
        if z < 0.05 { return (z * 1.024, 0.72) }
        // Smooth the centreline between the two inner brows. Keep the lip
        // cleft below the nose sharply defined.
        let a = sqrt(x*x + 0.004 * smooth(0.127, 0.271, y))
        func mound(_ px: Float, _ py: Float, _ w: Float, _ h: Float) -> Float {
            bell((a - px) / w) * bell((y - py) / h)
        }
        let cheek = mound(0.752, -0.223, 0.432, 0.321)
        let socket = mound(eyeX, eyeY, 0.296, 0.279)
        let brow = mound(0.514, 0.506 - 0.117 * (a - 0.5), 0.413, 0.243)
        let stop = mound(0.156, 0.121, 0.146, 0.127)
        var depth = 0.101 * cheek + 0.054 * brow - 0.118 * socket - 0.046 * stop
        depth += 0.066 * mound(0, 0.48, 0.644, 0.382)
        depth += 0.113 * mound(0, -0.303, 0.491, 0.313)
        depth += 0.133 * mound(0.173, -0.263, 0.223, 0.171)
        depth += 0.215 * mound(0, -0.54, 0.328, 0.155)
        let lipY = lipLine(a)
        let seam = bell((y - lipY) / 0.019) * bell(a / 0.225)
        let philtrum = mound(0, -0.282, 0.022, 0.095)
        depth -= 0.048 * seam + 0.029 * philtrum
        depth += 0.039 * mound(0, lipY - 0.034, 0.147, 0.035)

        // A short bridge and a softly triangular leather plane. Each alar
        // wing folds around a deep, oblique opening with a raised inner rim.
        let bridge = mound(0, -0.071, 0.162, 0.198)
        let ridge = y + 0.109 - 0.424 * a
        let noseDistance = pow(a / 0.113, 3) + pow(abs(ridge / 0.073), 2.4)
        let leather = 1 - smooth(0.63, 1.28, noseDistance)
        let nx = (a - 0.061) / 0.027
        let ny = (y + 0.098 - 0.36 * (a - 0.073) + 0.01 * nx * nx) / 0.023
        let naris = sqrt(nx * nx + ny * ny)
        let hollow = 1 - smooth(0.52, 1.09, naris)
        let pores = 0.0018 * sin(238 * x + 3 * sin(177 * y)) * sin(186 * y)
        depth += 0.036 * bridge + 0.06 * leather + 0.024 * mound(0.077, -0.094, 0.071, 0.071)
        depth += 0.018 * bell((naris - 1.13) / 0.241) - 0.129 * hollow + pores * leather
        let blend = smooth(0.05, 0.39, z)
        let roots = bell(sin(51 * a) * 3.1) * bell(sin(83 * y + 9 * a) * 2.18)
            * mound(0.251, -0.276, 0.137, 0.069)
        depth -= 0.009 * roots
        var shade = 0.269 + 0.412 * cheek + 0.127 * brow - 0.151 * socket
        shade += 0.102 * mound(0.173, -0.275, 0.25, 0.138) + 0.081 * mound(0, -0.51, 0.243, 0.103)
        shade *= (1 - 0.85 * seam) * (1 - 0.66 * philtrum) * (1 - 0.49 * leather) * (1 - 0.97 * hollow)
        shade *= 1 - 0.612 * roots
        shade += 3.412 * leather * smooth(0.005, 0.059, ridge) * (1 - hollow)
        return (z * 1.024 + depth * blend, shade)
    }

    private static func lipLine(_ a: Float) -> Float {
        -0.362 - 0.052 * smooth(0, 0.199, a) + 0.047 * smooth(0.148, 0.335, a)
    }

    static func build(on head: SCNNode, bib: SCNNode) {
        var skull = DozySurface()
        skull.patch(438, 284) { u, v in
            // Concentrate the samples around the mouth and nostrils.
            let a = 2*u - 1, b = 2*v - 1
            let az = a * (0.93 + (.pi - 0.93) * a*a)
            let lat = b * (0.655 + (.pi/2 - 0.655) * b*b)
            let r = cos(lat), y = crown(sin(lat))
            let x = width(y) * r * sin(az)
            let (z, shade) = sculpt(x, y, r * cos(az))
            return (Point3(x, y, z), Point3(repeating: shade))
        }
        head.addChildNode(SCNNode(geometry: skull.geometry(.velvet(0.117))))
        var hair = DozySurface(), whiskers = DozySurface()
        groom(&hair)
        for side: Float in [-1, 1] {
            vibrissae(&whiskers, side)
        }
        head.addChildNode(SCNNode(geometry: hair.geometry(.velvet(0.081))))
        head.addChildNode(SCNNode(geometry: whiskers.geometry(.velvet(0.17))))
        throat(on: bib)
    }

    /// Start on the rounded jaw, then sweep back to overlap the chest even
    /// when the head turns independently of the shoulders.
    static func jawFringe() -> SCNGeometry {
        var hair = DozySurface()
        for i in 0..<4900 {
            let f = Float(i), x = 1.014 * sin(f * 2.399963)
            let noise = sin(f * 1.817), curl = cos(15 * x + sin(8 * x))
            let y = -0.54 + 0.126 * noise + 0.079 * abs(x)
            let root = Point3(x, y + 0.43, front(x, y) - 0.032)
            let length = 0.682 + 0.153 * curl + 0.107 * sin(f * 3.35)
            let flow = Point3(0.13 * x + 0.092 * noise, -length, -0.365 - 0.209 * noise)
            let normal = simd_normalize(Point3(x, 0.072, 1))
            let sheen = (0.71 + 0.41 * curl) * smooth(-0.38, 1, cos(f * 3.01))
            hair.hair(root, direction: flow, normal: normal, width: 0.0046,
                      colour: Point3(0.57,0.414,0.342) + Point3(1.58,1.35,1.17) * sheen,
                      lift: 0.115, crimp: 0.043, wave: 8 * x + noise, featherRoot: true, segments: 7)
        }
        return hair.geometry(.velvet(0.093))
    }

    /// Shorter, crossing layers under the jaw hide the origins of the long
    /// locks. Attach them to the ruff so they fall with gravity as Dozy nods.
    private static func throat(on bib: SCNNode) {
        var hair = DozySurface()
        let count = 8500
        for i in 0..<count {
            let f = Float(i), a = f * 2.399963
            let variation = sin(Float(i*i % 1073) * 2.361)
            let y = -0.392 - 0.582 * f / Float(count) + 0.063 * variation
            let x = sin(a) * sqrt(max(0, 1 - y*y)) * 1.16
            let z = min(0.847, front(x, y) - 0.106) + 0.048 * cos(13 * a)
            let n = simd_normalize(Point3(x * 0.76, 0.156 * variation, z))
            let sway = 0.214 * sin(17 * x + 7 * y) + 0.256 * variation
            let length = 0.935 + 0.256 * sin(23 * a) + 0.246 * variation
            let flow = Point3(sway - 0.174 * x, -1, 0.105 - 0.085 * cos(17 * a))
            let lock = 0.65 + 0.35 * sin(x * 19 + 4 * y)
            let streak = smooth(0.178, 0.946, variation) * lock
            hair.hair(Point3(x,y,z), direction: flow * length, normal: n,
                      width: 0.0038 + 0.0009 * variation,
                      colour: Point3(1.421,0.912,0.641) + Point3(2.76,2.54,2.253) * streak,
                      lift: 0.161 + 0.108 * sin(a * 29), arch: 0.083 * variation,
                      crimp: 0.096 + 0.026 * variation, wave: 12 * x + 3.27 * y + 0.693 * variation,
                      featherRoot: true, segments: 9)
        }
        bib.addChildNode(SCNNode(geometry: hair.geometry(.velvet(0.117))))
    }

    private static func crown(_ v: Float) -> Float {
        v * 1.11 - 0.127 * smooth(0.46, 1, v)
    }

    private static func groom(_ hair: inout DozySurface) {
        let count = 45600
        for i in 0..<count {
            let f = Float(i)
            let noise = sin(Float(i*i % 1297) * 1.276)
            let angle = 2.399963 * f + 0.025 * noise
            let v = (f + 0.5) * 2 / Float(count) - 1
            let r = sqrt(1 - v*v), y = crown(v)
            let n = Point3(r * sin(angle), v, r * cos(angle))
            let x = width(y) * n.x, a = abs(x)
            let (z, shade) = sculpt(x, y, n.z)
            let sign: Float = x < 0 ? -1 : 1
            var length: Float = 0.162 + 0.316 * bell((y + 0.33) / 0.55)
            var flow = Point3(0.63 * sign, -0.744, -0.219)
            var normal = n
            if n.z > -0.19 {
                let sideBlend = smooth(-0.19, 0.419, n.z)
                let socket = hypot((a - eyeX) / 0.216, (y - eyeY) / 0.199)
                if socket < 1.022 || (a < 0.116 && abs(y + 0.109 - 0.424 * a) < 0.072) { continue }
                let muzzle = a < 0.448 && y < 0.187 && y > -0.554
                if muzzle && abs(y - lipLine(a)) < 0.008 { continue }
                let fan = smooth(0.503, 1.122, a)
                let pad = (1 - smooth(0.284, 0.558, a)) * smooth(-0.61, -0.477, y) * (1 - smooth(0.079, 0.25, y))
                length *= 0.512 + 0.743 * fan - 0.123 * pad
                let combY = -0.32 - 0.51 * fan + smooth(eyeY - 0.1, eyeY + 0.1, y) * (1.11 - 0.49 * fan)
                flow.y += (combY - flow.y) * sideBlend
                flow.x += (sign * (0.12 + 0.85 * smooth(0, 0.235, a)) - flow.x) * sideBlend
                let away = Point3(x - sign * eyeX, y - eyeY, 0) * 3
                flow += (away - flow) * (1 - smooth(1.12, 1.51, socket))
                length *= 0.374 + 0.626 * smooth(1.04, 1.42, socket)
                if a < 1.157 && abs(y) < 0.87 {
                    let dx = front(x + 0.014, y) - front(x - 0.014, y)
                    let dy = front(x, y + 0.014) - front(x, y - 0.014)
                    let blend = sideBlend * (1 - smooth(0.94, 1.157, a)) * (1 - smooth(0.73, 0.87, abs(y)))
                    normal += (simd_normalize(Point3(-dx, -dy, 0.028)) - normal) * blend
                }
            }
            let curl = 0.218 * sin(18 * angle + 7 * y) + 0.226 * noise
            flow.x = flow.x * smooth(0, 0.231, a) + 0.172 * sin(angle * 63 + 8 * y) + 0.086 * noise
            flow.y += curl
            flow.z += 0.137 * sin(f * 1.34)
            length *= 0.842 + 0.275 * noise
            let cheek = smooth(0.23, 0.79, -y)
            flow.y -= 0.477 * cheek
            // Side whisker furnishings follow the cheek down into the chest.
            // Keep the shorter muzzle and the eye margins clear.
            let fringe = smooth(0.619, 1.037, a) * smooth(0.085, 0.487, -y)
            flow.y -= (0.706 + 0.269 * noise) * fringe
            flow.z -= (0.251 + 0.192 * sin(17 * angle + 6 * y)) * fringe
            normal.y += 0.477 * fringe
            normal = simd_normalize(normal)
            let direction = flow - normal * (simd_dot(normal, flow) * (1 - 0.58 * cheek)) + normal * 0.179
            let tone = shade * (0.932 + 0.32 * sin(f * 3.427) + 0.369 * fringe)
            let short = smooth(0.29, 0.738, a)
            let tuft = smooth(0.63, 0.909, y) * (0.735 + 0.265 * sin(17 * x + cos(angle)))
            let silver = smooth(0.43, 1.067, a) * (0.53 + 0.47 * sin(22 * angle + 4 * y))
            let streak = smooth(0.755, 1, noise) * (3.46 * silver + 0.72 * tuft)
            let guardHair = Point3(0.393 * x + 0.156 * noise, 0.202 + 0.074 * noise + 0.027 * sin(17 * x), 0.014) * tuft
            hair.hair(Point3(x,y,z), direction: length * direction + guardHair, normal: normal,
                      width: min(0.004 + 0.004 * short, length * 0.071), colour: Point3(repeating: tone) + streak * Point3(1.2,1.12,0.91),
                      lift: (0.137 + 0.157 * short) * length, crimp: 0.022 * fringe, wave: 7 * x, segments: 3)
        }
        // Soft fans radiate from the brows and whisker pads, with longer
        // streaks in the temple coat. Keep all roots behind the eye openings.
        for s: Float in [-1, 1] {
            for i in 0..<3310 {
                let f = Float(i), w = sin(f * 3.549), arc = 2.399963 * f
                let x = s * (0.051 + 0.834 * abs(cos(arc)))
                let y = -0.21 - 0.417 * abs(sin(f*0.988)) + 0.057 * w
                let root = Point3(x, y, front(x,y))
                let length = (0.407 + 0.123 * sin(arc * 13) + 0.108 * w) * smooth(0.03, 0.736, abs(x))
                let flow = Point3(0.37 * x + s * 0.139 * w, -length, -0.893 * length + 0.039 * w)
                let flare = smooth(0.59,1,w) * (0.5 + 0.5 * sin(22 * x + 11 * y))
                let colour = Point3(0.273,0.204,0.179) + Point3(2.672,2.322,1.963) * flare
                hair.hair(root, direction: flow, normal: simd_normalize(Point3(x, -0.083, 1)),
                          width: 0.0031, colour: colour, lift: 0.067 + 0.054 * abs(x),
                          crimp: 0.031 * w, wave: 13 * x + 7 * y, segments: 5)
            }
            // Fine silver and espresso streaks fan out from the inner cheeks.
            // Keep the lower fan behind the lip and curl the brow away from the lids.
            for i in 0..<499 {
                let f = Float(i), w = sin(Float(i*i % 883) * 3.48)
                let upper = i % 3 == 0
                let x = s * (upper ? 0.34 + 0.299 * abs(cos(f)) : 0.139 + 0.337 * abs(cos(2.711 * f)))
                let y = upper ? 0.251 + 0.192 * abs(sin(f)) : -0.192 - 0.153 * abs(sin(f))
                let root = Point3(x,y,front(x,y))
                let flow = Point3(s * (0.381 + 0.201 * w), upper ? 0.302 + 0.177 * cos(f) : -0.154 - 0.167 * cos(f), -0.229 - 0.162 * w)
                let colour = Point3(1.154,1.092,0.991) * (0.43 + 3.8 * smooth(0.704,1,w))
                hair.hair(root, direction: flow, normal: simd_normalize(Point3(0.391*x, 0.219, 1)),
                          width: 0.0018, colour: colour, lift: 0.075 + 0.032 * w,
                          arch: upper ? 0.037 : -0.044, crimp: 0.011 * w, wave: f, segments: 5)
            }
            for i in 0..<1720 {
                let f = Float(i), temple = i > 880
                let a = 2.399963 * f
                let w = sin(Float(i*i % 991) * 1.53)
                let x = s * (temple ? 0.432 + 0.383 * abs(sin(a)) : 0.078 + 0.298 * abs(sin(a)))
                let y = temple ? 0.4 + 0.152 * w : -0.265 - 0.149 * w
                if hypot((abs(x) - eyeX) / 0.221, (y - eyeY) / 0.204) < 1.12 { continue }
                let root = Point3(x, y, front(x,y))
                let length = (temple ? 0.216 : 0.212) + 0.135 * cos(33 * a)
                let flow = Point3(s * length, temple ? 0.238 + 0.101 * w : -0.126 + 0.116 * sin(f*2), -0.159 - 0.133 * w)
                let colour = Point3(0.821,0.757,0.726) * (0.51 + 1.742 * smooth(0.897, 1, w))
                hair.hair(root, direction: flow, normal: simd_normalize(Point3(x,0.08,1)),
                          width: 0.0019, colour: colour, lift: 0.051 + 0.023 * w, arch: temple ? 0.031 : -0.044, segments: 4)
            }
        }
    }

    private static func vibrissae(_ mesh: inout DozySurface, _ side: Float) {
        for i in 0..<7 {
            let s = Float(i) * 1.729, upper = i == 6
            let x = side * (upper ? 0.411 + s * 0.014 : 0.193 + 0.056 * Float(i % 3))
            let y = upper ? 0.367 + s * 0.002 : -0.212 - s * 0.013
            let root = Point3(x,y,front(x,y))
            let dx = side * (upper ? 0.214 + 0.173 * sin(s * 2.7 + side) : 1.381 + 0.358 * sin(s * 4.72 + side * 0.31))
            let drop = upper ? -0.36 : 0.073 + 0.037 * s + 0.136 * cos(s * 4)
            let brightness: Float = upper ? 1.9 : 4.8 + 1.73 * sin(s * 3.73 + side)
            let arc: Float = upper ? 0.043 : -0.081 + 0.095 * cos(s*7)
            mesh.hair(root, direction: Point3(dx, -drop, -0.352 + 0.083 * sin(s)),
                      normal: Point3(0,0,1), width: 0.0036, colour: Point3(repeating: brightness),
                      lift: 0.127, arch: arc, segments: 14)
        }
    }
}
