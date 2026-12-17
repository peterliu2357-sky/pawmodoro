import SceneKit

/// Parametric patches and swept hairs share vertex colour and normal handling.
struct DozySurface {
    private var points = [Point3]()
    private var normals = [Point3]()
    private var colours = [SIMD4<Float>]()
    private var indices = [Int32]()

    mutating func patch(_ columns: Int, _ rows: Int, reverse: Bool = false,
                        sample: (Float, Float) -> (Point3, Point3)) {
        let base = points.count, stride = columns + 1
        for j in 0...rows {
            for i in 0...columns {
                let (point, colour) = sample(Float(i) / Float(columns), Float(j) / Float(rows))
                points.append(point)
                colours.append(SIMD4(colour, 1))
            }
        }
        for j in 0...rows {
            for i in 0...columns {
                let k = base + j * stride + i
                let dx = points[i == columns ? k : k+1] - points[i == 0 ? k : k-1]
                let dy = points[j == rows ? k : k+stride] - points[j == 0 ? k : k-stride]
                let n = simd_cross(dx, dy) * (reverse ? -1 : 1)
                normals.append(simd_length_squared(n) > 1e-18 ? simd_normalize(n) : Point3(0, 0, 1))
                if i < columns && j < rows {
                    let a = Int32(k), b = a + Int32(stride)
                    indices += reverse ? [a,b,a+1,b,b+1,a+1] : [a,a+1,b,b,a+1,b+1]
                }
            }
        }
    }

    mutating func hair(_ p: Point3, direction: Point3, normal: Point3, width: Float,
                       colour: Point3, lift: Float, arch: Float = 0, crimp: Float = 0, wave: Float = 0,
                       featherRoot: Bool = false, segments: Int = 3) {
        let side = simd_cross(normal, direction)
        guard simd_length_squared(side) > 1e-12 else { return }
        let axis = simd_normalize(side)
        for j in 0...segments {
            let t = Float(j) / Float(segments)
            let bend = crimp * (sin(t * 2.54 * .pi + wave) - sin(wave))
            let centre = p + direction * t + normal * (lift * sin(t * 2.16)) + Point3(0, arch * sin(t * .pi), 0) + axis * bend
            let emerge: Float = featherRoot ? 0.124 + 0.876 * smooth(0, 0.54, t) : 1
            let edge = axis * (width * (1 - t) * emerge)
            let k = Int32(points.count)
            let c = SIMD4(colour * (0.7 + 0.43 * t) * emerge, 1)
            points.append(centre - edge)
            let n = crimp == 0 ? normal : simd_normalize(normal + axis * (3.6 * bend))
            normals.append(n)
            colours.append(c)
            if j == segments { break }
            points.append(centre + edge)
            normals.append(n)
            colours.append(c)
            // Keep the same outward normal on both sides of fine strands.
            indices += [k,k+1,k+2,k+2,k+1,k]
            if j + 1 < segments { indices += [k+1,k+3,k+2,k+2,k+3,k+1] }
        }
    }

    func geometry(_ material: SCNMaterial) -> SCNGeometry {
        let tint = SCNGeometrySource(data: colours.withUnsafeBytes { Data($0) }, semantic: .color,
                                     vectorCount: colours.count, usesFloatComponents: true,
                                     componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let mesh = SCNGeometry(sources: [.init(vertices: points.map(SCNVector3.init)),
                                         .init(normals: normals.map(SCNVector3.init)), tint],
                               elements: [.init(indices: indices, primitiveType: .triangles)])
        mesh.materials = [material]
        return mesh
    }

}

extension SCNMaterial {
    static func velvet(_ highlight: CGFloat = 0.15) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = NSColor(srgbRed: 0.176, green: 0.164, blue: 0.18, alpha: 1)
        material.specular.contents = NSColor(white: highlight, alpha: 1)
        material.shininess = 0.11
        return material
    }
}

func smooth(_ low: Float, _ high: Float, _ x: Float) -> Float {
    let u = max(0, min(1, (x - low) / (high - low)))
    return u * u * (3 - 2 * u)
}

func bell(_ x: Float) -> Float { exp(-x*x) }
