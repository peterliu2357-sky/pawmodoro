import AppKit

extension RestBackdrop {
    static func catRect(in screen: CGRect) -> CGRect {
        let side = min(screen.width * 0.99, screen.height * 0.88)
        return CGRect(x: screen.midX - side / 2, y: screen.midY - side / 2 + screen.height * 0.029,
                      width: side, height: side)
    }

    static func actionRect(in screen: CGRect) -> CGRect {
        let height = min(52, max(34, screen.height * 0.086))
        let width = min(screen.width - 20, 5.13 * height)
        return CGRect(x: screen.midX - width / 2, y: screen.minY + screen.height * 0.049,
                      width: width, height: height)
    }

    func drawChrome() {
        let night = NSColor(srgbRed: 0.076, green: 0.071, blue: 0.175, alpha: 0.84)
        let dusk = NSColor(srgbRed: 0.156, green: 0.135, blue: 0.231, alpha: 0.42)
        NSGradient(starting: night, ending: dusk)?.draw(in: bounds, angle: 80)
        let center = CGPoint(x: bounds.midX, y: bounds.midY + bounds.height * 0.10)
        NSGradient(starting: TimerStyle.gold.withAlphaComponent(0.17), ending: .clear)?
            .draw(fromCenter: center, radius: 0, toCenter: center, radius: bounds.height * 0.58, options: [])
        let ready = move == .ready
        let scale = min(1.36, max(0.85, min(bounds.width / 718, bounds.height / 466)))
        let title = ready ? "✓  Break complete" : "Break  \(TimerStyle.time(remaining))"
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 14 * scale, weight: .semibold),
            .foregroundColor: ready ? TimerStyle.gold : NSColor.white])
        let width = text.size().width + (ready ? 24 : 46) * scale
        let height = 31 * scale
        let pill = CGRect(x: bounds.width - width - min(40, bounds.width * 0.032),
                          y: bounds.height - min(38, bounds.height * 0.049) - height, width: width, height: height)
        TimerStyle.night.withAlphaComponent(0.82).setFill()
        NSBezierPath(roundedRect: pill, xRadius: height / 2, yRadius: height / 2).fill()
        if !ready {
            TimerStyle.ring(CGRect(x: pill.minX + 11 * scale, y: pill.midY - 6.5 * scale,
                                   width: 13 * scale, height: 13 * scale), fraction: fraction, width: 1.7 * scale)
        }
        text.draw(at: CGPoint(x: pill.maxX - 12 * scale - text.size().width, y: pill.midY - text.size().height / 2))
        guard !ready else { return }
        let cue: String = switch move {
        case .drink: "A sip of water?"
        case .squat: "A few squats?"
        case .pushup: "Stretch with me?"
        case .breathe: "One slow breath."
        case .ready: ""
        }
        func line(_ title: String, y: CGFloat, size: CGFloat, color: NSColor) {
            let label = NSAttributedString(string: title, attributes: [
                .font: NSFont.systemFont(ofSize: size * scale, weight: size > 14 ? .semibold : .medium),
                .foregroundColor: color])
            label.draw(at: CGPoint(x: bounds.midX - label.size().width / 2, y: bounds.height * y - label.size().height / 2))
        }
        line(attempted ? "A little longer…" : cue, y: 0.105, size: 22, color: .white)
        line(attempted ? "\(TimerStyle.time(remaining)) left" : "↔  Try dragging Dozy", y: 0.042, size: 12, color: TimerStyle.muted)
    }
}

/// A passive acknowledgement, independent of the departing cat's lifetime.
@MainActor
final class FocusFeedback {
    private var window: NSPanel?
    private var timeout: Timer?

    func show() {
        hide()
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let rect = CGRect(x: screen.maxX - 202, y: screen.maxY - 68, width: 180, height: 48)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .init(rawValue: NSWindow.Level.screenSaver.rawValue + 3)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let content = NSView(frame: NSRect(origin: .zero, size: rect.size))
        content.wantsLayer = true
        content.layer?.backgroundColor = TimerStyle.night.withAlphaComponent(0.94).cgColor
        content.layer?.cornerRadius = 16
        let label = TimerStyle.label("Back to focus", size: 15, weight: .semibold)
        label.frame = NSRect(x: 42, y: 13, width: 120, height: 21)
        let paw = NSImageView(image: NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: nil)!)
        paw.contentTintColor = TimerStyle.gold
        paw.frame = NSRect(x: 19, y: 13, width: 22, height: 22)
        content.addSubview(label)
        content.addSubview(paw)
        panel.contentView = content
        window = panel
        panel.orderFrontRegardless()
        timeout = Timer.scheduledTimer(withTimeInterval: 1.8, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hide() }
        }
    }

    func hide() {
        timeout?.invalidate()
        timeout = nil
        window?.orderOut(nil)
        window = nil
    }
}
