import AppKit
import PawmodoroKit

enum TimerStyle {
    static let gold = NSColor(srgbRed: 1, green: 0.862, blue: 0.588, alpha: 1)
    static let ink = NSColor(srgbRed: 0.18, green: 0.12, blue: 0.06, alpha: 1)
    static let muted = NSColor(srgbRed: 0.84, green: 0.82, blue: 0.88, alpha: 1)
    static let night = NSColor(srgbRed: 0.125, green: 0.12, blue: 0.19, alpha: 1)

    static func time(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.up))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    static func ring(_ rect: CGRect, fraction: Double, width: CGFloat) {
        NSColor.white.withAlphaComponent(0.19).setStroke()
        let track = NSBezierPath(ovalIn: rect)
        track.lineWidth = width
        track.stroke()
        guard fraction > 0 else { return }
        let arc = NSBezierPath()
        arc.appendArc(withCenter: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                      startAngle: 90, endAngle: 90 - 360 * min(1, fraction), clockwise: true)
        arc.lineWidth = width
        arc.lineCapStyle = .round
        gold.setStroke()
        arc.stroke()
    }

    @MainActor static func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .medium) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = .white
        field.alignment = .center
        return field
    }
}

/// Keep native button tracking, key equivalents and accessibility actions.
final class CardButton: NSButton {
    var handler: (() -> Void)?
    var primary = false { didSet { needsDisplay = true } }
    var radius: CGFloat = 12
    var symbol: String? { didSet { needsDisplay = true } }
    var filled = false

    init(_ title: String, symbol: String? = nil, primary: Bool = false, size: CGFloat = 15) {
        super.init(frame: .zero)
        self.title = title
        self.symbol = symbol
        self.primary = primary
        self.font = .systemFont(ofSize: size, weight: .semibold)
        isBordered = false
        target = self
        action = #selector(performAction)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func performAction() { handler?() }

    // The borderless NSButtonCell masks only the title line. AppKit draws
    // keyboard focus separately, so give it the same outline as the fill.
    private var outline: NSBezierPath {
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
    }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { outline.fill() }

    override func draw(_ dirtyRect: NSRect) {
        let path = outline
        if primary {
            NSGradient(starting: NSColor(srgbRed: 1, green: 0.9, blue: 0.68, alpha: 1),
                       ending: NSColor(srgbRed: 1, green: 0.817, blue: 0.51, alpha: 1))?.draw(in: path, angle: 28)
        } else if filled {
            NSColor.white.withAlphaComponent(0.105).setFill()
            path.fill()
        }
        if isHighlighted {
            NSColor.black.withAlphaComponent(0.17).setFill()
            path.fill()
        }
        let color = isEnabled ? (primary ? TimerStyle.ink : .white) : NSColor.disabledControlTextColor
        let font = font ?? NSFont.systemFont(ofSize: 15)
        let text = NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: color])
        let image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }?
            .withSymbolConfiguration(.init(pointSize: font.pointSize, weight: .medium))?
            .withSymbolConfiguration(.init(paletteColors: [color]))
        let iconWidth = image?.size.width ?? 0
        var x = bounds.midX - (text.size().width + iconWidth + (title.isEmpty || image == nil ? 0 : 8)) / 2
        if let image {
            image.draw(in: CGRect(x: x, y: bounds.midY - image.size.height / 2, width: iconWidth, height: image.size.height),
                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            x += iconWidth + 8
        }
        text.draw(at: CGPoint(x: x, y: bounds.midY - text.size().height / 2))
    }
}

final class TimerCard: NSView {
    let primary = CardButton("Start focus", symbol: "play.fill", primary: true)
    let stop = CardButton("", symbol: "stop.fill")
    let secondary = CardButton("Take a break now", symbol: "cup.and.saucer", size: 14)
    let settings = CardButton("", symbol: "slider.horizontal.3", size: 16)
    let preferences = SettingsView()
    private let time = TimerStyle.label("", size: 52)
    private let subtitle = TimerStyle.label("", size: 14)
    private let timer = NSView(frame: CGRect(x: 0, y: 0, width: 304, height: 386))
    private let portrait = NSImageView()
    private var fraction: Double?
    var onClose: (() -> Void)?

    init() {
        super.init(frame: timer.frame)
        appearance = NSAppearance(named: .darkAqua)
        addSubview(timer)
        preferences.frame = bounds
        addSubview(preferences)
        preferences.isHidden = true
        let title = TimerStyle.label("Pawmodoro", size: 16, weight: .semibold)
        let paw = NSImageView(image: NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: nil)!)
        paw.contentTintColor = TimerStyle.gold
        paw.imageScaling = .scaleProportionallyUpOrDown
        time.font = .monospacedDigitSystemFont(ofSize: 52, weight: .medium)
        subtitle.textColor = TimerStyle.muted
        stop.filled = true
        stop.toolTip = "Stop focus"
        stop.setAccessibilityLabel("Stop focus")
        settings.toolTip = "Settings and Quit"
        settings.setAccessibilityLabel("Settings and Quit")
        primary.keyEquivalent = "\r"
        portrait.imageScaling = .scaleProportionallyUpOrDown
        func place(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            view.frame = NSRect(x: x, y: y, width: w, height: h)
            timer.addSubview(view)
        }
        place(paw, 18, 346, 21, 21)
        place(title, 44, 345, 94, 22)
        place(settings, 252, 338, 38, 37)
        place(portrait, 76, 191, 152, 152)
        place(time, 12, 136, 280, 62)
        place(subtitle, 6, 113, 292, 22)
        place(primary, 18, 54, 268, 44)
        place(stop, 242, 54, 44, 44)
        place(secondary, 14, 10, 276, 36)
        preferences.cancel.handler = { [weak self] in self?.showTimer() }
    }

    required init?(coder: NSCoder) { fatalError() }

    func preparePortrait() {
        guard portrait.image == nil else { return }
        portrait.image = DozyRenderer()?.render(RestRoutine(elapsed: 15, completed: false, reduced: true), pixels: 512)
    }

    func showSettings(_ value: PomodoroSettings) {
        preferences.load(value)
        primary.keyEquivalent = ""
        preferences.done.keyEquivalent = "\r"
        timer.isHidden = true
        preferences.isHidden = false
        window?.makeFirstResponder(NSApp.currentEvent?.type == .keyDown ? preferences.cancel : nil)
        needsDisplay = true
    }

    func showTimer() {
        primary.keyEquivalent = "\r"
        preferences.done.keyEquivalent = ""
        timer.isHidden = false
        preferences.isHidden = true
        window?.makeFirstResponder(NSApp.currentEvent?.type == .keyDown ? primary : nil)
        needsDisplay = true
    }

    override func cancelOperation(_ sender: Any?) {
        if preferences.isHidden { onClose?() } else { showTimer() }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.keyCode == 53 {
            cancelOperation(nil)
            return true
        }
        if event.modifierFlags.intersection([.command, .option, .shift, .control]) == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case ",":
                if preferences.isHidden { settings.performClick(nil) }
                return true
            case "q": NSApp.terminate(nil); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    func update(_ engine: SessionEngine) {
        let next = "\(Int(engine.restDuration / 60)) min break"
        let left = engine.remaining()
        // Don't hide and immediately re-show a focused button on every tick.
        let showsStop: Bool
        let showsBreak: Bool
        primary.isEnabled = true
        fraction = nil
        switch engine.state {
        case .idle:
            showsStop = false
            showsBreak = true
            time.stringValue = TimerStyle.time(engine.workDuration)
            subtitle.stringValue = "Focus time  ·  \(next)"
            primary.title = "Start focus"
            primary.symbol = "play.fill"
        case .working, .paused:
            let paused: Bool = if case .paused = engine.state { true } else { false }
            time.stringValue = TimerStyle.time(left)
            subtitle.stringValue = (paused ? "Paused" : "Focusing") + "  ·  \(next) next"
            primary.title = paused ? "Resume" : "Pause"
            primary.symbol = paused ? "play.fill" : "pause.fill"
            showsStop = true
            showsBreak = true
            fraction = left / engine.phaseDuration
        case .resting:
            time.stringValue = TimerStyle.time(engine.restRemaining())
            subtitle.stringValue = engine.restCompleted() ? "Break complete" : "Taking a break"
            primary.title = engine.restCompleted() ? "Start focus" : "Back to Dozy"
            primary.symbol = "pawprint.fill"
            showsStop = false
            showsBreak = false
            fraction = engine.restRemaining() / engine.phaseDuration
        }
        stop.isHidden = !showsStop
        secondary.isHidden = !showsBreak
        primary.frame.size.width = showsStop ? 214 : 268
        preferences.updateEmergency(engine)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let panel = NSBezierPath(roundedRect: bounds, xRadius: 19, yRadius: 19)
        NSGradient(starting: TimerStyle.night.withAlphaComponent(0.96),
                   ending: NSColor(srgbRed: 0.22, green: 0.21, blue: 0.28, alpha: 0.93))?.draw(in: panel, angle: 113)
        guard !timer.isHidden else { return }
        let halo = CGRect(x: 90, y: 205, width: 124, height: 124)
        NSGradient(starting: TimerStyle.gold.withAlphaComponent(0.68), ending: .clear)?
            .draw(fromCenter: CGPoint(x: 152, y: 259), radius: 17, toCenter: CGPoint(x: 152, y: 267), radius: 79, options: [.drawsBeforeStartingLocation])
        if let fraction {
            TimerStyle.ring(halo.insetBy(dx: -9, dy: -9), fraction: fraction, width: 2.7)
        } else {
            TimerStyle.gold.withAlphaComponent(0.44).setStroke()
            NSBezierPath(ovalIn: halo.insetBy(dx: 4, dy: 4)).stroke()
            for (x, y, size) in [(73, 278, 22), (219, 244, 14)] {
                ("✦" as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: CGFloat(size)), .foregroundColor: TimerStyle.gold])
            }
        }
    }
}
