import AppKit
import PawmodoroKit

/// Accept pointer tracking without activating the menu-bar agent or taking
/// keyboard focus from the app underneath the break.
private final class BreakPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(_ frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
}

/// Only the transparent cat and the tightly fitted completion button accept
/// pointer events. The backdrop never takes focus or intercepts clicks.
///
///   • a **dim window** — the full display, dimmed, `ignoresMouseEvents`, so
///     every click outside the cat falls straight through to the app behind it;
///   • a **cat window** — a large Visual spanning the shorter axis, grabbable,
///     riding above the dim.
///
/// Flicking the cat off a screen edge asks the engine to end the Rest; its
/// verdict drives the animation (`.accepted` flies the cat off, `.snappedBack`
/// springs it home with a rubber-band bounce). Neither window steals key focus,
/// so the user can keep typing into apps in the uncovered area. No Accessibility
/// or Input-Monitoring permission is ever requested. Verified by manual QA.
@MainActor
final class VisualWindowController: CoverageVisual {
    private let dimWindow: NSWindow
    private let catWindow: NSWindow
    private let cat: CatView
    private let stage: RestStage
    private let actionWindow: NSWindow
    private let actionButton: CardButton
    private var shown = false
    private var completed = false
    private var hintTimer: Timer?

    /// The display this Visual covers, in screen coordinates.
    private let screenFrame: CGRect
    private let displayID: DisplayID
    var fitsDisplay: Bool {
        NSScreen.screens.first { $0.pawDisplayID == displayID }?.visibleFrame == screenFrame
    }

    /// Asks the engine to end the Rest; returns its verdict.
    private let onShoo: () -> ShooOutcome

    // The spring only runs during snap-back. A fixed anchor keeps feet planted.
    private var motionTimer: Timer?
    private var windowVelocity: CGVector = .zero
    private var springPosition: CGPoint = .zero
    private var releasedAt: TimeInterval = 0
    private let home: CGPoint

    private static let velocityCap: CGFloat = 2200  // keep a hard flick on-screen

    /// Both Visual windows sit above the screen saver level so they can ride over
    /// another app's true-fullscreen Space (ADR-0002). The cat sits one step
    /// above the dim so the grabbable Visual is always in front of the backdrop.
    private static let dimLevel = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
    private static let catLevel = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2)

    init(displayID: DisplayID, screenFrame: CGRect, stage: RestStage, onShoo: @escaping () -> ShooOutcome) {
        self.displayID = displayID
        self.onShoo = onShoo
        self.stage = stage

        // visibleFrame (not frame) so nothing covers the menu bar — the status
        // item stays visible and clickable during a Rest.
        self.screenFrame = screenFrame

        // Dim: the whole display, dimmed, click-through (purely visual).
        dimWindow = NSWindow(contentRect: screenFrame, styleMask: .borderless, backing: .buffered, defer: false)
        dimWindow.isOpaque = false
        dimWindow.backgroundColor = .clear
        dimWindow.hasShadow = false
        // Above the screen saver, with all-Spaces + fullscreen-auxiliary
        // behavior, so the dim can reach over another app's true-fullscreen
        // Space (ADR-0002 — best-effort, degrades gracefully if the OS blocks it).
        dimWindow.level = Self.dimLevel
        dimWindow.ignoresMouseEvents = true   // clicks pass through to apps behind
        dimWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let catRect = RestBackdrop.catRect(in: screenFrame)
        home = catRect.origin
        cat = CatView(frame: NSRect(origin: .zero, size: catRect.size))
        cat.wantsLayer = true
        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: screenFrame.size))
        blur.blendingMode = .behindWindow
        blur.material = .underWindowBackground
        blur.state = .active
        blur.appearance = NSAppearance(named: .darkAqua)
        cat.backdrop.frame = blur.bounds
        cat.backdrop.autoresizingMask = [.width, .height]
        blur.addSubview(cat.backdrop)
        dimWindow.contentView = blur
        catWindow = BreakPanel(catRect)
        catWindow.hasShadow = false
        catWindow.level = Self.catLevel       // one step above the dim
        catWindow.contentView = cat

        let rect = RestBackdrop.actionRect(in: screenFrame)
        actionButton = CardButton("Flick or click to focus  ↗", primary: true, size: rect.height * 0.363)
        actionButton.radius = rect.height / 2
        actionWindow = BreakPanel(rect)
        actionWindow.level = .init(rawValue: Self.catLevel.rawValue + 1)
        actionWindow.contentView = actionButton
        actionButton.handler = { [weak self] in self?.handleThrow(.zero, click: true) }
        cat.onGrab = { [weak self] in self?.beginDrag() }
        cat.onThrow = { [weak self] velocity, click, beganReady in
            self?.handleThrow(velocity, click: click, beganReady: beganReady)
        }
    }

    func show() {
        shown = true
        catWindow.ignoresMouseEvents = false
        windowVelocity = .zero
        catWindow.setFrameOrigin(home)
        stage.join(cat)
        // orderFrontRegardless (not makeKey/activate) so we float above without
        // stealing key focus — the user can keep typing into apps behind us.
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        dimWindow.alphaValue = animate ? 0 : 1
        dimWindow.orderFrontRegardless()
        if animate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.38
                dimWindow.animator().alphaValue = 1
            }
        }
        catWindow.orderFrontRegardless()
        if completed { actionWindow.orderFrontRegardless() }
    }

    func close() {
        shown = false
        hintTimer?.invalidate()
        hintTimer = nil
        stopMotion()
        stage.leave(cat)
        actionWindow.orderOut(nil)
        catWindow.orderOut(nil)
        dimWindow.orderOut(nil)
    }

    func setRestCompleted(_ restCompleted: Bool) {
        stage.setCompleted(restCompleted)
        guard completed != restCompleted else { return }
        completed = restCompleted
        if completed && shown { actionWindow.orderFrontRegardless() }
        else { actionWindow.orderOut(nil) }
    }

    // MARK: - Snap-back

    private func startMotion() {
        stopMotion()
        springPosition = catWindow.frame.origin
        releasedAt = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepMotion() }
        }
        RunLoop.main.add(timer, forMode: .common)
        motionTimer = timer
    }

    private func stopMotion() {
        motionTimer?.invalidate()
        motionTimer = nil
    }

    private func stepMotion() {
        let time = CACurrentMediaTime() - releasedAt
        if time >= 1 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            settle()
            return
        }
        // Solve the original spring (stiffness 120, damping 16) at wall time,
        // so timer coalescing and slow frames cannot prolong the bounce.
        let omega = sqrt(56.0)
        func offset(_ distance: CGFloat, _ velocity: CGFloat) -> CGFloat {
            let sine = (velocity + 8 * distance) / omega
            return exp(-8 * time) * (distance * cos(omega * time) + sine * sin(omega * time))
        }
        catWindow.setFrameOrigin(CGPoint(
            x: home.x + offset(springPosition.x - home.x, windowVelocity.dx),
            y: home.y + offset(springPosition.y - home.y, windowVelocity.dy)))
    }

    private func beginDrag() {
        guard shown else { return }
        stopMotion()
        cat.backdrop.grounded = false
        if !completed { cat.backdrop.attempted = true }
        windowVelocity = .zero
    }

    private func settle() {
        stopMotion()
        catWindow.setFrameOrigin(home)
        cat.backdrop.grounded = true
    }

    /// The cat was released. Decide whether the throw carries it off a screen
    /// edge; if so ask the engine, then animate based on the verdict.
    private func handleThrow(_ velocity: CGVector, click: Bool, beganReady: Bool = true) {
        guard shown else { return }
        if !completed || !beganReady {
            hintTimer?.invalidate()
            hintTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.cat.backdrop.attempted = false }
            }
            seedThrow(velocity)
            return
        }
        // Project where the cat's centre lands a short moment after release.
        let projectionTime: CGFloat = 0.35
        let center = CGPoint(x: catWindow.frame.midX, y: catWindow.frame.midY)
        let landing = CGPoint(x: center.x + velocity.dx * projectionTime,
                              y: center.y + velocity.dy * projectionTime)

        let leavesEdge = landing.x < screenFrame.minX || landing.x > screenFrame.maxX
            || landing.y < screenFrame.minY || landing.y > screenFrame.maxY

        guard click || leavesEdge else {
            seedThrow(velocity)
            return
        }

        switch onShoo() {
        case .accepted:
            shown = false
            actionWindow.orderOut(nil)
            catWindow.ignoresMouseEvents = true
            stage.leave(cat)
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { close(); return }
            let direction = click ? CGVector(dx: 1, dy: 0.44) : velocity
            let offset = CGVector(dx: center.x - screenFrame.midX, dy: center.y - screenFrame.midY)
            flyOff(direction: hypot(direction.dx, direction.dy) > 1 ? direction : offset) { [weak self] in
                MainActor.assumeIsolated { self?.close() }
            }
        case .snappedBack:
            seedThrow(velocity)
        }
    }

    private func seedThrow(_ velocity: CGVector) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { settle(); return }
        let cap = Self.velocityCap
        windowVelocity = CGVector(dx: max(-cap, min(cap, velocity.dx)),
                                  dy: max(-cap, min(cap, velocity.dy)))
        startMotion()
    }

    // MARK: - Animations (act on the cat window)

    /// Flings the cat window off the screen along the throw direction, then
    /// completes (which closes the Visual).
    private func flyOff(direction velocity: CGVector, completion: @escaping @Sendable () -> Void) {
        stopMotion()
        let mag = max(1, (velocity.dx * velocity.dx + velocity.dy * velocity.dy).squareRoot())
        let unit = CGVector(dx: velocity.dx / mag, dy: velocity.dy / mag)
        let distance = screenFrame.width + screenFrame.height
        let origin = catWindow.frame.origin
        let target = CGPoint(x: origin.x + unit.dx * distance, y: origin.y + unit.dy * distance)

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.4
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            catWindow.animator().setFrameOrigin(target)
        }, completionHandler: completion)
    }
}
