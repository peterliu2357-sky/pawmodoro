import SceneKit

/// A fixed groom on each body panel. Broad overlapping locks provide the
/// volume; fine guard hairs follow the same comb lines with looser ends.
enum PersianCoat: CaseIterable {
    case ruff, flanks, bib, back

    /// Three overlapping lengths: shoulder guard hairs, a wavy frill, and
    /// the longer flared skirt. Each lock shares its wave with nearby fibres.
    static func mantle() -> SCNGeometry {
        var hair = DozySurface()
        let count = 16800
        for i in 0..<count {
            let f = Float(i), a = f * 2.399963 + 0.052 * cos(12.513 * f)
            let noise = sin(Float(i*i % 1823) * 3.749)
            let ray = Point3(cos(a), 0, sin(a))
            let side = Point3(-ray.z, 0, ray.x)
            let layer = f / Float(count)
            let lock = sin(23 * a + 1.045 * sin(9 * a) + layer * 5.4)
            let comb = cos(13 * a + 1.6 * sin(5 * a) - layer * 6.3)
            let breast = smooth(-0.34, 0.946, ray.z)
            let rootY = 0.541 + 0.233 * breast - layer * 0.936 + 0.172 * noise
            let wrap = smooth(0.043, 0.63, layer)
            let radius = 0.531 + 0.645 * wrap + 0.054 * comb
            let start = Point3(ray.x * radius, rootY, ray.z * (0.342 + 0.472 * wrap))
            let wave = side * (0.141 * noise + 0.138 * comb)
            let fall = 0.996 + 0.18 * noise + 0.173 * lock + 0.119 * comb
            let centre = smooth(0.82, 0.999, ray.z)
            let hem = -1.083 + 0.086 * comb - 0.059 * noise - 0.147 * centre
            let tipY = max(hem, rootY - fall)
            let taper = 1.507 + 0.104 * sin(layer * 3.21) - 0.406 * smooth(0.511, 1.19, -tipY)
            // The lowest ends turn back above the toes rather than crossing
            // the rim when the bowl fades in at the start of a drink.
            let tuck = 0.403 * smooth(0.68, 1.168, -tipY)
            let finish = Point3(ray.x * taper, tipY, ray.z * (1.139 + 0.176 * (1 - layer) - tuck)) + wave
            let normal = simd_normalize(ray + side * (0.281 * lock + 0.268 * noise) + Point3(0, 0.185 * comb, 0))
            let silver = smooth(0.32, 1, noise) * (2.6 + 1.976 * lock + 2.11 * centre)
            let base = Point3(2.27,1.271,0.862) * (1.01 + 0.496 * comb + 0.38 * noise)
            let tone = (base + Point3(2.109,1.981,1.694) * silver) * (0.309 + 0.889 * breast) * (0.249 + 1.282 * layer)
            let phase = 18 * a + layer * 3.54 + 0.23 * noise
            hair.hair(start, direction: finish - start, normal: normal, width: 0.0048 + 0.0016 * noise,
                      colour: tone, lift: 0.198 + 0.101 * lock, arch: 0.078 * noise,
                      crimp: 0.094 + 0.045 * comb, wave: phase, featherRoot: true, segments: 8)
        }
        // Longer, loosely crimped tendrils over the undercoat. Neighbouring
        // filaments share a wave but have staggered roots and fine split ends.
        for lock in 0..<28 {
            let angle = Float(lock) * 2.399963
            let x = (Float(lock % 14) - 6.5) / 7.4 + 0.041 * sin(angle)
            let z = sqrt(max(0, 1 - x * x))
            let layer: Float = lock < 14 ? 0 : 1
            let phase = 3.03 * sin(angle * 5.3)
            let end = -0.346 - 0.698 * layer - 0.21 * z + 0.119 * cos(angle * 9)
            let height = 0.709 - 0.861 * layer + 0.135 * sin(11 * angle)
            let cool = smooth(-0.6, 1, cos(angle * 7))
            let tone = Point3(3.77,1.873,0.994) + Point3(0.16,1.47,2.13) * cool
            for i in 0..<142 {
                let f = Float(i), w = sin(f * 2.546 + phase)
                let offset = cos(f * 41.21)
                let root = Point3(1.17 * x + 0.119 * w, height + 0.184 * offset, z * (0.762 + 0.521 * layer))
                let tipY = end + 0.129 * sin(f * 15)
                // Only roll the very ends inward. The lighter mid-lengths
                // stand proud of the chest and bend towards the two feet.
                let tuck = smooth(1.006, 1.254, -tipY)
                let tipZ = 1.209 + 0.061 * offset - 0.528 * tuck
                let sweep = 0.141 * layer * sin(6 * x)
                let tip = Point3(1.16 * x + sweep + 0.078 * w, tipY, z * tipZ)
                let normal = simd_normalize(Point3(x + 0.13 * w, 0.173 + 0.081 * offset, z))
                let silk = Point3(4.22,3.91,3.67) * (0.719 + 0.692 * z) * smooth(-0.3,1,w)
                let light = 0.338 + 0.169 * sin(angle * 17) + 0.121 * offset + 0.794 * layer
                hair.hair(root, direction: tip - root, normal: normal, width: 0.0039, colour: (tone + silk) * light,
                          lift: 0.206 + 0.049 * offset + 0.095 * layer, arch: 0.056 * w, crimp: 0.088 + 0.037 * w,
                          wave: phase + 0.58 * offset, featherRoot: true, segments: 13)
            }
        }
        return hair.geometry(.velvet(0.109))
    }

    /// Taper the lower breeches towards the hocks. These locks hang vertically
    /// off the pelvis even as the back rotates into the stretch.
    static func trousers() -> SCNGeometry {
        var hair = DozySurface()
        for i in 0..<6400 {
            let f = Float(i), a = 2.399963 * f
            let noise = sin(Float(i * i % 1279) * 3.16)
            let n = Point3(cos(a),0,sin(a))
            let comb = sin(15 * a + sin(4 * a))
            let y = 0.931 - 1.091 * f / 6400 + 0.062 * noise
            let r = sqrt(1 - y*y)
            let fold = smooth(0.08, 0.82, n.z)
            let root = Point3(1.31 * n.x * r, y, 0.949 * n.z * r + 0.161 * fold * r)
            let end = -0.789 + 0.116 * comb + 0.104 * noise + 0.209 * y + 0.056 * fold
            // The forward rim turns into the ribs, away from the rim light.
            // Fan the locks back over the thigh instead of tracing its outline.
            let tip = Point3(n.x * (1.19 + 0.217 * fold), end,
                             n.z * 0.994 + 0.174 * comb - fold * (0.194 + 0.16 * noise))
            let silk = smooth(0.33,1,noise) * (0.71 + 0.608 * comb)
            let tone = Point3(1.19,0.884,0.757) + Point3(2.91,2.38,1.93) * silk
            let normal = simd_normalize(n + Point3(0, 0.28 * y, 0.14 * noise - 0.654 * max(0,n.z)))
            hair.hair(root, direction: tip - root, normal: normal, width: 0.0047, colour: tone * (1 - 0.57 * fold),
                      lift: 0.282 + 0.052 * noise, crimp: 0.074 + 0.032 * comb,
                      wave: 13 * a + 0.64 * noise, featherRoot: true, segments: 8)
        }
        // Stagger the overlap from the waist to the outer hock, keeping the
        // fibre normals closer to the side of the body than the rounded hip.
        for side: Float in [-1, 1] {
            for i in 0..<720 {
                let f = Float(i), u = f / 720
                let loose = sin(f * 2.399963), wave = cos(f * 1.364)
                let part = sin(21 * u + 0.74 * loose)
                let root = Point3(side * (0.671 + 0.224 * u), 0.362 - 0.487 * u + 0.144 * wave,
                                  0.72 + 0.311 * u + 0.11 * loose)
                let tip = Point3(side * (1.431 - 0.213 * u + 0.101 * wave),
                                 -0.347 - 0.347 * u + 0.152 * loose, 0.164 + 0.601 * u + 0.194 * part)
                let normal = simd_normalize(Point3(side, 0.182 + 0.172 * wave, 0.153 + 0.144 * loose))
                let colour = Point3(1.47,1.263,1.162) * (1.129 + 0.21 * part + 0.247 * wave)
                hair.hair(root, direction: tip - root, normal: normal, width: 0.0036, colour: colour,
                          lift: 0.236 + 0.065 * loose, crimp: 0.064, wave: 11 * u + wave,
                          featherRoot: true, segments: 7)
            }
        }
        return hair.geometry(.velvet(0.101))
    }

    var radii: Point3 {
        switch self {
        case .ruff: Point3(1.182, 0.789, 0.786)
        case .flanks: Point3(1.326, 1.016, 0.952)
        case .bib: Point3(1.026, 1.14, 1.047)
        case .back: Point3(0.813, 1, 0.755)
        }
    }

    func geometry() -> SCNGeometry {
        let count = self == .back ? 4480 : self == .bib ? 7520 : self == .ruff ? 8820 : 10400
        var points = [SCNVector3](), normals = [SCNVector3](), indices = [Int32]()
        points.reserveCapacity(count * 8)
        normals.reserveCapacity(points.capacity)
        indices.reserveCapacity(count * 36)
        for i in 0..<count {
            let f = Float(i)
            let variation = sin(Float((i * i) % 1237) * 1.895)
            let latitude = (f + 0.5) / Float(count) + 0.012 * variation
            let y = self == .bib ? -0.259 - 0.592 * latitude + 0.078 * variation : 0.978 - 1.79 * latitude
            let angle = f * 2.399963 + 0.042 * sin(f * 27.61)
            let radial = Point3(cos(angle), 0, sin(angle))
            let tangent = Point3(-radial.z, 0, radial.x)
            let radius = sqrt(max(0, 1 - y * y))
            let root = Point3(radial.x * radius, y, radial.z * radius)
            let fine = i % 4 != 0
            let segments = fine ? 3 : 5
            let lock = sin(angle * 29 + 4.1 * y + 1.4 * sin(angle * 6))
            let wave = sin(angle * 11 - 2.3 * y)
            let front = max(0, radial.z)
            if self == .bib && radial.z < -0.094 + 0.15 * variation { continue }
            let bib = self == .ruff ? front * front : 0
            let trousers = self == .flanks ? 1 - smooth(0.4, 0.95, front) : 0
            let length = self == .bib ? 0.695 + 0.256 * front : 0.733 + 0.38 * bib + 0.416 * trousers
            let drop = length * (1 + 0.189 * variation + 0.125 * wave + 0.151 * lock)
            // Sweep the bottom layers back under the body, not into a flat hem.
            let room = (y + 1) * radii.y + 0.417 * bib
            let back = self == .flanks ? max(0, y) : 0
            let fall = self == .bib ? drop : (1 - 0.379 * back) * drop * room / sqrt(room * room + drop * drop)
            let width: Float = (fine ? 0.0034 : 0.0062) * (1 + 0.362 * variation)
            let hip = self == .flanks ? max(0, 1 - abs(y + 0.05) * 2.4) * abs(radial.x) : 0
            let loft: Float = (fine ? 0.361 : 0.293) + 0.049 * lock + 0.058 * variation + 0.116 * hip + 0.116 * trousers
            let start = Int32(points.count)
            for j in 0...segments {
                let t = Float(j) / Float(segments)
                let bend = sin(t * .pi)
                let height = y * radii.y - t * fall
                let sweep = t * (0.108 * lock + 0.158 * variation) + bend * (0.12 * wave + 0.059 * variation)
                let lift = loft * (t + 0.39 * bend) * (1 - 0.64 * y * y)
                var center = root * radii + tangent * sweep
                center.y = height
                if self == .bib {
                    // Root inside the jaw. Fan out only after emerging below
                    // the cheek, so a turn never exposes the edge of the bib.
                    let fan = smooth(0, 0.83, t)
                    center.x += radial.x * (0.273 * fan + 0.077 * bend - 0.421 * t * front)
                    center.z += radial.z * (0.097 * bend - 0.218 * t + 0.042 * lock + 0.059 * variation)
                } else if self == .back {
                    center.y += 0.47 * fall * t
                    center += radial * lift * 0.496
                } else {
                    let tuck = max(0, -height - 0.22)
                    center.x += radial.x * (lift - (0.549 - 0.244 * trousers) * tuck * tuck - 0.152 * bib * t)
                    center.z += radial.z * (lift * 0.54 - 0.219 * tuck * tuck) + 0.097 * bib * t
                    center.y += (0.139 * max(0, y) + 0.094 * back) * bend
                    center.z -= back * t * 0.172
                    if self == .ruff {
                        center.y += abs(radial.x) * (0.034 * y + 0.082 * bend)
                    }
                }
                let edge = tangent * (width * (1 - t))
                let light = 0.3 * y + 0.172 + 0.144 * wave + 0.177 * variation + 0.132 * lock - 0.442 * t
                    - (self == .bib ? 0.066 : 0)
                let comb = radial + Point3(0, light, 0)
                    + tangent * (0.371 * lock + 0.141 * variation + 0.282 * wave * bend)
                // Follow the back over the shoulder ridge. Radial normals at
                // the crown would reflect the blue rim light into the camera.
                let crown = min(1, max(0, y - 0.42) * 1.89 * (1 - 0.38 * t))
                let normal = self == .bib ? radial + (comb - radial) * 0.54 : comb + (root - comb) * crown
                if j == segments {
                    points.append(SCNVector3(center))
                    normals.append(SCNVector3(simd_normalize(normal)))
                    break
                }
                points += [SCNVector3(center - edge), SCNVector3(center + edge)]
                normals += [SCNVector3(simd_normalize(normal - tangent * 0.13)),
                            SCNVector3(simd_normalize(normal + tangent * 0.13))]
                let k = start + Int32(2 * j)
                // Retain the outward shading normal on both sides of a lock.
                indices += [k, k+1, k+2, k+2, k+1, k]
                if j + 1 < segments { indices += [k+1, k+3, k+2, k+2, k+3, k+1] }
            }
        }
        return SCNGeometry(sources: [.init(vertices: points), .init(normals: normals)],
                           elements: [.init(indices: indices, primitiveType: .triangles)])
    }
}
