import SceneKit

/// A single skin from the buried shoulder through the wrist to the toe tips.
/// The spine controls the pose; the same cross sections fit all four paws.
enum PawMesh {
    private static func ease(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    static func shape(_ node: SCNNode, from root: Point3, to palm: Point3, forward: Point3,
                      load: Float, size: Float = 1, bend: Float = 0, pads: Bool = false) {
        // Extra resolution for the single, held, palm-out wave.
        let rings = pads ? 112 : 44, sides = pads ? 96 : 52
        let direction = simd_normalize(forward)
        let wrist = palm - direction * ((pads ? 0.64 : 0.414) * size)
        let guide = Point3(1, 0, 0)
        let palmAxis = pads ? simd_normalize(simd_cross(direction, Point3(0, 0, 1))) : .zero
        var bare = Set<Int>()
        var points = [Point3](), colors = [SIMD4<Float>]()
        var indices = [Int32]()
        let n = (rings + 1) * sides
        let capacity = n * (pads ? 3 : 7)
        points.reserveCapacity(capacity)
        colors.reserveCapacity(capacity)
        indices.reserveCapacity(n * (pads ? 14 : 25))

        for i in 0...rings {
            let fraction = Float(i) / Float(rings)
            // Denser loops around the rounded end keep the tips smooth.
            let t = fraction < 0.6 ? fraction * 1.25 : 0.75 + 0.25 * sin((fraction - 0.6) * 1.25 * .pi)
            let u = min(1, t / 0.69)
            let a = root + (wrist - root) * u
            let b = wrist + (palm - wrist) * u
            let extensionLength = size * max(0, t - 0.69)
            var center = a + (b - a) * u + direction * extensionLength
            // Bow the elbow back without displacing the load-bearing paw.
            center.z -= bend * 4 * u * (1-u) * (1-u)
            let tangent = simd_normalize(b - a - Point3(0, 0, bend * 2 * (1-u) * (1-3*u)))
            let back = simd_normalize(simd_cross(tangent, guide))
            let across = simd_cross(back, tangent)
            let taper = ease(0, 0.55, t), spread = ease(0.46, 0.79, t)
            let end = max(0, (t - 0.762) / 0.238)
            let cap = i == rings ? 0 : sqrt(max(0, 1 - end * end))
            let width = size * (0.292 - 0.092 * taper + (0.065 + load * 0.018) * spread)
            let depth = size * (0.292 - 0.101 * taper + 0.013 * spread)
            let tone = 0.32 + 0.65 * ease(0.31, 0.87, t)
            for j in 0..<sides {
                let angle = Float(j) * 2 * .pi / Float(sides)
                let x = cap * cos(angle), y = cap * sin(angle)
                // Shallow partings continue around the toe edge, never across the sole.
                let groove = 1 - ease(0, 0.153, min(abs(x), abs(abs(x) - 0.462 - 0.059 * end)))
                let split = groove * ease(0.71, 0.927, t) * ease(-0.48, 0.18, y + (pads ? 0.71 : 0.41) * end)
                var p = center + across * (width * x) + back * (depth * y * (1 - 0.083 * split))
                let scallop = 0.017 * bell((abs(x) - 0.222) / 0.194) - 0.012 * abs(x)
                p += tangent * (end * (scallop - 0.021 * split))
                var tint = SIMD4<Float>(repeating: tone * (1 - 0.251 * split))
                // The turned wrist exposes the long, warm underside of the
                // foreleg. Fade the sleeve before the bare palm and toes.
                if pads {
                    tint += SIMD4<Float>(2.25, 1.68, 1.32, 0) * (1 - ease(0.43, 0.72, t))
                }
                if pads && y < 0 {
                    // Project onto a fixed palm plane so the pads don't stretch
                    // around the wrist as the cross sections change direction.
                    let rel = (p - palm) / size
                    let pad = cushion(simd_dot(rel, palmAxis), simd_dot(rel, direction))
                    if pad > 0 { bare.insert(points.count) }
                    p -= back * (0.024 * size * pad)
                    let leather = 0.91 + 0.09 * sin(376 * rel.x) * cos(447 * rel.y)
                    tint += (SIMD4<Float>(2.92, 1.58, 1.24, 1) * leather - tint) * pad
                }
                // Weight flattens only the sole, not the rounded upper surface.
                p.y += load * max(0, 0.024 - p.y)
                points.append(p)
                tint.w = 1
                colors.append(tint)
                if i < rings {
                    let k = Int32(i * sides + j), next = Int32(i * sides + (j + 1) % sides), step = Int32(sides)
                    indices += [k, next, k + step, next, next + step, k + step]
                }
            }
        }

        // Differentiate the deformed surface so normals flow across the wrist
        // and follow both toe relief and the flattened contact patch.
        var normals = [Point3]()
        normals.reserveCapacity(capacity)
        for i in 0...rings {
            for j in 0..<sides {
                let row = i * sides
                let side = points[row + (j + 1) % sides] - points[row + (j + sides - 1) % sides]
                let along = points[min(i + 1, rings) * sides + j] - points[max(0, i - 1) * sides + j]
                let surfaceNormal = simd_cross(side, along)
                normals.append(simd_length_squared(surfaceNormal) < 1e-14 ? direction : simd_normalize(surfaceNormal))
            }
        }
        // Keep follicles in skin coordinates. Follow the knuckle curvature
        // and part around each toe rather than growing radially like fuzz.
        for k in stride(from: sides, to: n - 3 * sides, by: pads ? 3 : 1) {
            let next = k % sides == sides - 1 ? k + 1 - sides : k + 1
            if pads && (bare.contains(k) || bare.contains(next) || bare.contains(k + sides)) { continue }
            let fraction = Float(k) / Float(n)
            let random = sin(Float(k * k % 1747) * 4.546)
            let phase = Float(k % sides) * 2 * .pi / Float(sides)
            let along = points[k + sides] - points[k]
            let side = points[next] - points[k]
            guard simd_length_squared(along) > 1e-10, simd_length_squared(side) > 1e-10 else { continue }
            let root = points[k] + side * (0.5 + 0.41 * random) + along * (0.39 + 0.39 * cos(Float(k)))
            let comb = simd_normalize(side)
            let fringe = 1 - ease(0.12, 0.54, fraction)
            let toe = ease(0.48, 0.77, fraction)
            let part = sin(cos(phase) * 4 * .pi) * toe
            let sweep = 0.145 * sin(phase * 8 + 7 * fraction) + 0.174 * random + 0.22 * part
            let sleeve = pads ? 1 - ease(0.31, 0.53, fraction) : 0
            let normal = simd_normalize(normals[k] + comb * (0.19 * random) + Point3(0, 0.57, 0.28) * sleeve)
            let guardHair = k % 11 == 0
            // Long furnishings taper into the short fur over the knuckles.
            // Gravity draws the outer locks down even on an extended leg.
            let fall = pads ? 0 : (1 - ease(0.29, 0.57, fraction)) * ease(0.07, 0.46, root.y)
            let length = (0.093 + 0.111 * fringe - 0.048 * toe + 0.187 * fall) * (1 + 0.297 * random + (guardHair ? 0.42 : 0))
            let flow = simd_normalize(along) * (1 - 0.48 * fall) + comb * sweep
                - Point3(0, 0.297 * fringe + 0.83 * sleeve + 0.269 * fall, 0) + normal * (0.131 * fall)
            let bend = root + length * (0.478 * flow + 0.319 * normal)
            var tip = root + length * (flow + normal * (0.237 + 0.052 * random))
            if fall > 0 { tip.y = max(0.033 + 0.059 * (1 + random), tip.y) }
            if min(root.y, bend.y, tip.y) < 0.022 { continue }
            let id = Int32(points.count)
            let tuft = comb * (guardHair ? 0.0034 : 0.012 - 0.005 * toe - 0.004 * fall)
            let half = tuft * 0.63
            points += [root - tuft, root + tuft, bend - half, bend + half, tip]
            normals += [normals[k], normals[k], normal, normal, normals[k + sides]]
            var highlight = colors[k] * (1.271 + 0.429 * random)
            highlight += SIMD4<Float>(2.29,1.86,1.58,0) * (fall * (1 + 0.54 * random))
            highlight *= 1 + sleeve * (1.31 + 0.67 * random)
            highlight.w = 1
            colors += [colors[k], colors[k], highlight, highlight, colors[k + sides]]
            // Both sides retain the outward skin normal to avoid a lit fringe.
            indices += [id,id+1,id+2, id+2,id+1,id, id+1,id+3,id+2, id+2,id+3,id+1,
                        id+2,id+3,id+4, id+4,id+3,id+2]
        }
        let tint = SCNGeometrySource(data: colors.withUnsafeBytes { Data($0) }, semantic: .color,
                                     vectorCount: colors.count, usesFloatComponents: true,
                                     componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let mesh = SCNGeometry(sources: [.init(vertices: points.map(SCNVector3.init)),
                                         .init(normals: normals.map(SCNVector3.init)), tint],
                               elements: [.init(indices: indices, primitiveType: .triangles)])
        mesh.materials = [node.geometry?.firstMaterial ?? material()]
        node.geometry = mesh
    }

    private static func material() -> SCNMaterial {
        let surface = SCNMaterial()
        surface.lightingModel = .blinn
        surface.diffuse.contents = NSColor(srgbRed: 0.091, green: 0.088, blue: 0.093, alpha: 1)
        surface.specular.contents = NSColor(white: 0.071, alpha: 1)
        surface.shininess = 0.076
        return surface
    }

    /// Relief in the underside of the skin, not separate pieces laid on top.
    private static func cushion(_ x: Float, _ y: Float) -> Float {
        func oval(_ dx: Float, _ dy: Float) -> Float {
            1 - ease(0.51, 1, dx * dx + dy * dy)
        }
        let a = abs(x)
        let pad = oval(a / 0.142, (y + 0.013 - 0.021 * cos(23 * x)) / 0.098)
        let inner = oval((a - 0.061) / 0.049, (y - 0.192) / 0.062)
        let outer = oval((a - 0.169) / 0.047, (y - 0.118) / 0.058)
        return max(pad, inner, outer)
    }
}
