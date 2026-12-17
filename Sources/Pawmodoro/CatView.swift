import AppKit
import PawmodoroKit

/// One clock and one frame per Rest, even when a display joins mid-set.
@MainActor
final class RestStage {
    private let views = NSHashTable<CatView>.weakObjects()
    private var renderer: DozyRenderer?
    private var timer: Timer?
    private var start: TimeInterval?
    private var completed = false
    private var lastPose: RestRoutine?
    private var wasReduced = false
    private var remaining: TimeInterval = 0
    private var duration: TimeInterval = 1
    var isCovering: Bool { !views.allObjects.isEmpty }

    func finishFromKeyboard() -> Bool {
        guard completed, let view = views.allObjects.first else { return false }
        view.onThrow?(.zero, true, true)
        return true
    }

    func updateTime(remaining: TimeInterval, duration: TimeInterval) {
        // The animation epoch belongs to the break, not to a particular
        // window. Even the last display may be replaced during a resize.
        if start == nil { start = CACurrentMediaTime() }
        self.remaining = remaining
        self.duration = duration
        for view in views.allObjects { view.backdrop.updateTime(remaining, duration) }
    }

    func endRest() { start = nil }

    func join(_ view: CatView) {
        if views.allObjects.isEmpty {
            renderer = DozyRenderer()
        }
        views.add(view)
        view.backdrop.updateTime(remaining, duration)
        lastPose = nil
        tick()
    }

    func leave(_ view: CatView) {
        view.layer?.removeAnimation(forKey: "breath")
        views.remove(view)
        if views.allObjects.isEmpty {
            timer?.invalidate()
            timer = nil
            renderer = nil
        }
    }

    func setCompleted(_ value: Bool) {
        guard value != completed else { return }
        completed = value
        if !views.allObjects.isEmpty { tick() }
    }

    private func tick() {
        timer?.invalidate()
        timer = nil
        guard let start else { return }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let elapsed = CACurrentMediaTime() - start
        let pose = RestRoutine(elapsed: elapsed, completed: completed, reduced: reduced)
        let held = reduced || completed || pose.move == .breathe
        if pose != lastPose || reduced != wasReduced {
            // Spend extra pixels on held poses, cap the cost of moving frames.
            let views = self.views.allObjects
            let largest = views.map { $0.convertToBacking($0.bounds).width }.max() ?? 1024
            let pixels = min(held ? 2048 : 1024, max(768, largest.rounded(.up)))
            let image = renderer?.render(pose, pixels: pixels) ?? renderer?.render(pose, pixels: 768)
            if image == nil { renderer = nil }
            for view in views {
                if !reduced, let previous = lastPose, previous.move != pose.move, pose.move == .ready {
                    let dissolve = CATransition()
                    dissolve.type = .fade
                    dissolve.duration = 0.22
                    view.layer?.add(dissolve, forKey: "setChange")
                }
                view.present(image, pose: pose, entrance: reduced || completed ? 1 : min(1, elapsed / 0.38))
                view.breathe(from: pose.move == .breathe && !reduced ? start + elapsed : nil)
            }
            lastPose = pose
            wasReduced = reduced
        }
        guard !completed, renderer != nil, isCovering else { return }
        // Between sets the compositor breathes a single held frame. Check for
        // accessibility changes once a second, without taking more snapshots.
        let interval = held ? 1 - elapsed.truncatingRemainder(dividingBy: 1) : 1.0 / 24
        let next = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }
}

/// The cue and contact shadows live on the click-through dim window. Only
/// Dozy's transparent cutout belongs to the draggable window (ADR-0001).
@MainActor
final class RestBackdrop: NSView {
    var move = RestRoutine.Move.breathe { didSet { if oldValue != move { needsDisplay = true } } }
    var grounded = true { didSet { needsDisplay = true } }
    var placement: CatPlacement? { didSet { if oldValue != placement { needsDisplay = true } } }
    var attempted = false { didSet { needsDisplay = true } }
    private(set) var remaining: TimeInterval = 0
    private(set) var fraction: Double = 1

    func updateTime(_ left: TimeInterval, _ duration: TimeInterval) {
        guard left != remaining else { return }
        remaining = left
        fraction = min(1, left / max(1, duration))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        drawChrome()
        let area = Self.catRect(in: bounds)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let transform = NSAffineTransform()
        transform.translateX(by: area.minX, yBy: area.minY)
        transform.scale(by: area.width / 720)
        transform.concat()
        if grounded, let placement {
            func shadow(_ point: Point3, _ width: Float, _ depth: Float, opacity: CGFloat = 0.62) {
                let rect = placement.shadow(point, width: width, depth: depth)
                NSGraphicsContext.saveGraphicsState()
                let scale = NSAffineTransform()
                scale.translateX(by: rect.midX, yBy: rect.midY)
                scale.scaleX(by: rect.width / 2, yBy: rect.height / 2)
                scale.concat()
                NSGradient(starting: .black.withAlphaComponent(opacity), ending: .clear)?
                    .draw(fromCenter: .zero, radius: 0, toCenter: .zero, radius: 1, options: [])
                NSGraphicsContext.restoreGraphicsState()
            }
            shadow(.zero, 4.5 + placement.stretch, 1.01, opacity: 0.4)
            for side: Float in [-1,1] {
                shadow(placement.rear(side), 1.3, 0.39)
                if !placement.ready || side < 0 { shadow(placement.front(side), 1.09, 0.29) }
            }
            let seated = 1 - placement.squat - placement.stretch
            shadow(Point3(-1.69 + placement.sitting, 0, 0.856 - placement.sitting), 2.68, 0.52, opacity: 0.5 * CGFloat(seated))
            if move == .drink { shadow(WaterBowl.surface, 1.78, 0.375, opacity: 0.8 * CGFloat(placement.drink)) }
        }
    }
}

@MainActor
final class CatView: NSView {
    var onGrab: (() -> Void)?
    var onThrow: ((CGVector, Bool, Bool) -> Void)?
    let backdrop = RestBackdrop()
    private var image: NSImage?
    private var entrance: CGFloat = 1
    private var grabOffset: CGSize = .zero
    private var lastLocation: CGPoint = .zero
    private var lastTime: TimeInterval = 0
    private var velocity: CGVector = .zero
    private var press: CGPoint?
    private var dragged = false
    private var beganReady = false

    func present(_ frame: NSImage?, pose: RestRoutine, entrance: CGFloat) {
        image = frame
        self.entrance = entrance
        backdrop.move = frame == nil && pose.move != .ready ? .breathe : pose.move
        backdrop.placement = frame == nil ? nil : CatPlacement(pose)
        needsDisplay = true
    }

    func breathe(from epoch: TimeInterval?) {
        guard let epoch else {
            layer?.removeAnimation(forKey: "breath")
            return
        }
        let breath = CABasicAnimation(keyPath: "transform.scale.y")
        breath.fromValue = 1
        breath.toValue = 1.014
        breath.duration = 2
        breath.beginTime = epoch
        breath.autoreverses = true
        breath.repeatCount = .infinity
        breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer?.add(breath, forKey: "breath")
    }

    private var imageRect: NSRect {
        let side = min(bounds.width, bounds.height)
        let pop = 1 - 0.46 * pow(1 - entrance, 3)
        let size = side * 0.949 * pop
        return CGRect(x: bounds.midX - size / 2, y: bounds.midY - side * 0.449, width: size, height: size)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = imageRect
        if let image {
            image.draw(in: rect)
        } else {
            let cat = NSAttributedString(string: "🐱", attributes: [.font: NSFont.systemFont(ofSize: rect.width * 0.71)])
            cat.draw(at: CGPoint(x: bounds.midX - cat.size().width / 2, y: bounds.midY - cat.size().height / 2))
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let point = convert(event.locationInWindow, from: nil)
        let hit = NSRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2)
        guard image?.hitTest(hit, withDestinationRect: imageRect, context: nil, hints: nil, flipped: false) ?? true else { return }
        let loc = window.convertPoint(toScreen: event.locationInWindow)
        press = loc
        dragged = false
        beganReady = backdrop.move == .ready
        onGrab?()
        let origin = window.frame.origin
        grabOffset = CGSize(width: loc.x - origin.x, height: loc.y - origin.y)
        lastLocation = loc
        lastTime = event.timestamp
        velocity = .zero
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let press else { return }
        let loc = window.convertPoint(toScreen: event.locationInWindow)
        guard dragged || hypot(loc.x - press.x, loc.y - press.y) >= 5 else { return }
        dragged = true
        window.setFrameOrigin(CGPoint(x: loc.x - grabOffset.width, y: loc.y - grabOffset.height))
        let dt = event.timestamp - lastTime
        if dt > 0 {
            let instant = CGVector(dx: (loc.x - lastLocation.x) / dt, dy: (loc.y - lastLocation.y) / dt)
            velocity = CGVector(dx: velocity.dx * 0.4 + instant.dx * 0.6,
                                dy: velocity.dy * 0.4 + instant.dy * 0.6)
        }
        lastLocation = loc
        lastTime = event.timestamp
    }

    override func mouseUp(with event: NSEvent) {
        guard let window, let press else { return }
        self.press = nil
        let loc = window.convertPoint(toScreen: event.locationInWindow)
        let click = !dragged && beganReady && hypot(loc.x - press.x, loc.y - press.y) < 5
        if event.timestamp - lastTime > 0.12 { velocity = .zero }
        onThrow?(velocity, click, beganReady)
    }
}
