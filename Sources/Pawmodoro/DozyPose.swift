import SceneKit
import PawmodoroKit

/// Floor anchors and the orthographic projection shared by the 3D rig and
/// the click-through backdrop. Positive Z points toward the viewer.
struct CatPlacement: Equatable {
    let squat: Float
    let stretch: Float
    let drink: Float
    let ready: Bool

    init(_ pose: RestRoutine) {
        squat = pose.move == .squat ? Float(pose.stance) : 0
        stretch = Float(pose.bow)
        drink = Float(pose.hydration)
        ready = pose.move == .ready
    }

    var sitting: Float { 1 - squat - stretch - drink }
    var yaw: Float { -0.012 * sitting + 0.88 * squat + 1.141 * stretch + drink * 0.667 }
    var span: Float { 4.446 * sitting + 6.127 * squat + 7.09 * stretch + 5.253 * drink }
    var focusX: Float {
        let transition = 4 * sitting * (1 - sitting)
        return 0.021 * sitting - 0.052 * stretch - 0.466 * squat - 0.349 * transition - 0.064 * drink
    }
    var focusY: Float { 1.877 * sitting + 2.313 * squat + 1.963 * stretch + 1.965 * drink }
    var hipX: Float { -0.231 * (1 - stretch - squat) + 0.228 * sitting }

    func front(_ s: Float) -> Point3 {
        Point3(s * (0.356 + 0.216 * stretch + 0.031 * sitting), 0.164, 0.967 + s * 0.041 + 1.119 * stretch)
    }

    func rear(_ s: Float) -> Point3 {
        Point3(hipX + s * (0.752 - 0.185 * stretch - 0.372 * sitting), 0.171, -0.482 - 0.846 * squat - 1.164 * stretch - 0.246 * sitting)
    }

    func shadow(_ point: Point3, width: Float, depth: Float) -> CGRect {
        let x = point.x * cos(yaw) + point.z * sin(yaw)
        let z = point.z * cos(yaw) - point.x * sin(yaw)
        let scale = 720 * 0.949 / span
        let y = (0.021 - focusY) * cos(0.14) - z * sin(0.14)
        return CGRect(x: CGFloat(360 + (x - focusX - width / 2) * scale),
                      y: CGFloat(378.36 + (y - depth / 2) * scale),
                      width: CGFloat(width * scale), height: CGFloat(depth * scale))
    }
}

extension DozyModel {
    func pose(_ routine: RestRoutine) {
        let t = Float(routine.phase)
        func pulse(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            smooth(a, b, t) - smooth(c, d, t)
        }
        let drinking = routine.move == .drink, ready = routine.move == .ready
        let placement = CatPlacement(routine)
        let squat = placement.squat, stretch = placement.stretch
        let wave = sin(2 * Float.pi * t)
        let depth = pulse(0.213, 0.467, 0.56, 0.782)
        let crouch = depth * squat
        let press = depth * stretch
        let dip = drinking ? pulse(0.061, 0.31, 0.69, 0.927) : 0
        let lap = Float(routine.tongue)
        let breath = 0.031 * wave * (1 - dip)
        let blink = pulse(0.799, 0.84, 0.849, 0.927)

        // Turn the view around the floor contacts, not the feet around the cat.
        let yaw = placement.yaw
        root.simdEulerAngles.y = yaw
        camera.camera?.orthographicScale = Double(placement.span / 2)
        camera.simdPosition = Point3(placement.focusX, placement.focusY + 12 * tan(0.14), 12)

        // The haunches lift away from the hocks in the rise. For the stretch,
        // keep the rump up while the chest travels down between the forelegs.
        let raised = squat - crouch
        let nest = (1 - squat - stretch) * (1 - dip)
        let hipHeight = 1.04 + 0.514 * raised + 0.615 * stretch - 0.118 * press + 0.331 * dip
        let hips = Point3(placement.hipX, hipHeight, -0.61 - 0.357 * squat - 0.559 * stretch)
        let chest = Point3(0, 2.092 + breath + 0.227 * raised - 0.697 * crouch - 0.341 * stretch - 0.758 * press - 0.727 * dip - 0.501 * nest,
                           0.298 + 0.15 * crouch + 0.049 * stretch + 0.498 * press + 0.356 * dip)
        haunches.simdPosition = hips
        haunches.simdScale = Point3(1.141 - 0.072 * stretch - 0.139 * nest,
                                    0.941 + 0.188 * raised + 0.191 * stretch + 0.136 * dip, 1.144 + 0.227 * stretch)
        trunk.simdPosition = chest
        trunk.simdScale = Point3(1.085 - 0.139 * stretch + 0.076 * nest, 1.054 - 0.309 * press - 0.204 * dip + 0.071 * nest, 0.93 + 0.204 * stretch + 0.10 * nest - 0.045 * dip)
        spine.simdPosition = (hips + chest) * 0.5 + Point3(0, 0.082, 0)
        spine.simdOrientation = simd_quatf(from: Point3(0, 1, 0), to: simd_normalize(chest - hips))
        spine.simdScale = Point3(1.239, simd_length(chest - hips) * 0.501 + 0.335, 1.136 + 0.092 * stretch - 0.146 * press)
        // The long front locks drape over the tucked legs when seated, then
        // gather back over the shoulders as she reaches out or bends to lap.
        mantle.simdPosition = chest + Point3(0, 0.035 + 0.136 * dip - 0.059 * nest, -0.271 * dip - 0.136 * stretch)
        mantle.simdScale = Point3(0.918 + 0.044 * nest, 0.745 + 0.248 * nest + 0.321 * raised - 0.167 * press - 0.073 * dip,
                                  0.807 + 0.244 * nest - 0.344 * dip - 0.151 * placement.drink * nest)
        mantle.simdEulerAngles.x = 0.17 * stretch + 0.087 * dip
        mantle.simdPosition.z -= 0.146 * placement.drink * nest
        mantle.geometry?.firstMaterial?.diffuse.intensity = CGFloat(0.63 + 0.37 * nest)

        let normalY = 3.298 + 0.127 * raised - 1.075 * crouch - 0.993 * stretch - 0.951 * press - 0.718 * nest
        let normalZ = 0.582 + 0.383 * crouch + 0.857 * stretch + 0.584 * press
        let pitch = -0.125 + 0.213 * crouch + 0.157 * stretch + 0.25 * press - 0.084 * nest
        let look = -yaw * (0.823 - 0.386 * stretch - 0.261 * squat) + 0.053 * wave - 0.029 * nest
        let roll = ready ? 0.121 : 0.036 * wave - 0.032 * nest
        head.simdScale = Point3(0.786, 0.801, 0.749)
        head.simdEulerAngles = Point3(pitch + (0.56 - pitch) * dip, look * (1 - dip) - 0.152 * dip, roll * (1 - dip))
        let rest = Point3(0, normalY + breath, normalZ)
        let lip = head.simdOrientation.act(PersianFace.lip * head.simdScale)
        let target = WaterBowl.surface + Point3(0, 0.279 - lap * 0.032, -0.079)
        head.simdPosition = rest + (target - lip - rest) * dip
        jawFringe.simdPosition = Point3(0, -0.43, -0.36 * dip)
        jawFringe.simdScale = Point3(1, 1 - 0.69 * dip - 0.49 * press, 1 - 0.18 * dip)
        let reach = stretch - press
        bib.simdPosition = head.simdPosition + Point3(0, 0, -0.211 - 0.517 * dip - 0.278 * stretch + 0.074 * nest + 0.38 * reach)
        bib.simdScale = head.simdScale * Point3(1.014 + 0.094 * nest, 1 + 0.22 * nest - 0.536 * dip - 0.402 * press, 0.944 + 0.067 * nest)
        bib.simdEulerAngles = Point3(0.13 + 0.43 * stretch + 0.357 * dip - 0.232 * nest - 0.27 * reach, 0, roll * 0.429)
        bowl.update(routine, mouth: head.simdPosition + lip)

        for i in 0...1 {
            let s: Float = i == 0 ? -1 : 1
            eyes[i].blink(max(blink, 0.077 * dip, 0.195 * press))
            ears[i].simdEulerAngles = Point3(0.059 * wave - 0.15 * dip, -s * (0.154 + 0.064 * wave),
                                             -s * (0.044 + 0.074 * press + 0.053 * dip))
            let toe = placement.rear(s)
            let hock = hips + Point3(s * 0.432, -0.136, -0.295)
            PawMesh.shape(feet[i], from: hock, to: toe, forward: Point3(s * 0.09, -0.081, 1), load: 1, bend: 0.153)

            let wavePaw = ready && i == 1
            let shoulder = chest + Point3(s * (0.392 + 0.148 * stretch), -0.079, 0.232)
            let paw = placement.front(s)
            let lifted = Point3(1.073, 1.569, 1.901)
            let axis = wavePaw ? Point3(0.167, 0.84, 0.24) : Point3(s * 0.039, -0.079, 1)
            PawMesh.shape(hands[i], from: shoulder, to: wavePaw ? lifted : paw, forward: axis,
                          load: wavePaw ? 0 : 1, size: wavePaw ? 1 : 1 + 0.063 * placement.sitting,
                          bend: 0.059 + 0.413 * press + 0.319 * crouch + 0.205 * dip, pads: wavePaw)
        }
        sweepTail(hips, stretch: stretch, squat: squat, drink: placement.drink, phase: t)
    }

    private func sweepTail(_ hips: Point3, stretch: Float, squat: Float, drink: Float, phase: Float) {
        // A travelling bend rather than a pivot. The long sweep eases into
        // a hold; a smaller counter-curl catches up at the end of the stroke.
        func sweep(_ delay: Float) -> Float {
            let angle = (phase - delay) * 2 * .pi
            return sin(angle + 0.42 * sin(angle - 1.12))
        }
        let delay = 0.105 * stretch
        let lead = sweep(delay - 0.06), follow = sweep(delay + 0.042), sway = sweep(delay + 0.16)
        let flick = pow(max(0, cos((phase - delay - 0.794) * 2 * .pi)), 12)
        let start = hips + Point3(-0.44, -0.23, -0.406)
        let tucked = 1 - drink - squat - stretch
        let a = Point3(-1.781, 0.482 + 0.267 * drink, -0.614) + Point3(2.528, 0, -1.633) * tucked
        let b = Point3(-2.157, 0.438, 0.634) + Point3(1.57, 0, -3.053) * tucked
        let c = Point3(-1.892, 0.422, 1.353) + Point3(0.594, 0, -3.177) * tucked
        let curled = Point3(-1.089 - 0.267 * drink, 0.377, 1.382) + Point3(-0.296, 0, -2.047) * tucked
        let lift = 0.5 - 0.5 * sway
        let tip = curled + Point3(-0.257 * lift, 0.561 * lift + 0.234 * flick, 0.24 * sway) * drink
        // Unfurl sideways before lifting, rather than passing through the hips.
        let stance = squat + stretch
        let swing = 4 * stance * (1 - stance) * (1 - 0.78 * tucked)
        let highBase = Point3(-0.493 + 0.102 * lead, 1.45, -2.14 + 0.096 * lead)
        let highMid = Point3(-0.142 + 0.128 * lead + 0.156 * stretch, 2.01, -2.579 + 0.114 * lead + 0.126 * stretch)
        let highBend = Point3(-0.15 + 0.264 * follow + 0.147 * stretch, 2.948 + 0.097 * lead, -2.482 + 0.223 * follow + 0.118 * stretch)
        let highTip = Point3(0.038 + 0.369 * sway, 3.519 - 0.233 * sway - 0.198 * flick,
                             -1.946 + 0.511 * sway + 0.304 * flick)
        let lowBend = Point3(0.092 * follow, 0.191 * (1 - follow), 0.045 * follow) * drink
        let controls = [start,
            a + (highBase - a) * stance - Point3(0.74, 0.483, 0) * swing,
            b + (highMid - b) * stance - Point3(0.79, 0.098, 0) * swing,
            c + (highBend - c) * stance - Point3(0.768, -0.372, 0) * swing + lowBend,
            tip + (highTip - tip) * stance - Point3(0.895, -1.17, 0) * swing]
        let samples = (0...60).map { index -> Point3 in
            let u = Float(index) / 15
            let k = min(3, Int(u)), t = u - Float(k)
            let p = controls[k], q = controls[k + 1]
            let m = (q - controls[max(0, k - 1)]) / 2
            let n = (controls[min(4, k + 2)] - p) / 2
            return p + (q - p) * (t*t*(3-2*t)) + m * (t*(1-t)*(1-t)) - n * (t*t*(1-t))
        }
        // Resample at fixed arc length so the tail neither collapses nor
        // stretches when its direction changes during a turn.
        var lengths: [Float] = [0]
        for i in 1..<samples.count {
            lengths.append(lengths[i - 1] + simd_distance(samples[i - 1], samples[i]))
        }
        let total = lengths[60]
        let scale = 4.115 / total
        var path = [start]
        var cursor = 1
        for i in 1...plume.count {
            let distance = total * Float(i) / Float(plume.count)
            while cursor < samples.count - 1 && lengths[cursor] < distance { cursor += 1 }
            let f = (distance - lengths[cursor-1]) / max(0.0001, lengths[cursor] - lengths[cursor-1])
            let p = samples[cursor-1] + (samples[cursor] - samples[cursor-1]) * f
            var point = start + (p - start) * scale
            let floor = 0.451 - 0.087 * smooth(18, 30, Float(i))
            let seated = 1 - smooth(0, 0.29, stance)
            // The grounded portion rests on its fur, even when the rump
            // shifts forward for a lap and raises the base of the tail.
            point.y += (p.y - point.y) * seated
            point.y = max(floor, point.y)
            // A fixed stride also preserves length after the floor constraint.
            let step = 4.115 / Float(plume.count)
            let delta = point - path[i - 1]
            let length = simd_length(delta)
            path.append(path[i - 1] + delta * (step / max(length, 0.0001)))
        }
        tube(path)
        for (index, tuft) in plume.enumerated() {
            // Lay each long lock along the arc it covers, rather than shooting
            // straight out from a tight bend. The tip trails the turn.
            let trail = (sweep(delay + 0.204) - sway) * smooth(16, 28, Float(index))
            let lean = Point3(0.17, -0.113, 0.28) * stance + Point3(0.12, -0.136, 0) * drink
            let delta = path[min(index + 5, plume.count)] - path[max(0, index - 1)] + lean * trail
            let tangent = simd_length_squared(delta) < 1e-10 ? Point3(0,0,1) : simd_normalize(delta)
            let station = Float(index)
            let radius = 0.586 + 0.324 * smooth(3, 17, station) - 0.211 * smooth(22, 30, station)
            let bend = 4 * tucked * (1 - tucked)
            var transform = simd_float4x4(simd_quatf(from: Point3(0,1,0), to: tangent))
            transform.columns.0 *= radius * (1 - 0.126 * bend)
            transform.columns.1 *= 0.869 - 0.186 * bend
            transform.columns.2 *= radius * (1 - 0.126 * bend)
            transform.columns.3 = SIMD4(path[index], 1)
            // Flatten the underside as the plume settles on the floor.
            let flatten = min(1, (path[index].y - 0.035) / (0.806 + max(0, -tangent.y) * 0.821))
            transform.columns.0.y *= flatten
            transform.columns.1.y *= flatten
            transform.columns.2.y *= flatten
            tuft.simdTransform = transform
            // The body shades the low plume. Compressed fibres otherwise all
            // catch the warm rim light along a single line above the floor.
            let exposed = smooth(0.65, 1.57, path[index].y)
            tuft.geometry?.firstMaterial?.diffuse.intensity = CGFloat(0.28 + 0.72 * exposed)
        }
    }
}
