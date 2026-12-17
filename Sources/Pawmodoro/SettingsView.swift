import AppKit
import PawmodoroKit

/// Draft edits live only in the controls until Done. Closing the popover or
/// going back leaves both the running deadline and saved preferences alone.
final class SettingsView: NSView {
    let cancel = CardButton("", symbol: "chevron.left")
    let done = CardButton("Done", primary: true)
    let quit = CardButton("Quit Pawmodoro", size: 12)
    let emergency = CardButton("", size: 12)
    let login = NSButton(checkboxWithTitle: "Launch at login", target: nil, action: nil)
    let focus = DurationControl("Focus", presets: [15, 25, 45], range: PomodoroSettings.workRange)
    let rest = DurationControl("Break", presets: [3, 5, 10], range: PomodoroSettings.restRange)
    var onSave: ((PomodoroSettings) -> Void)?

    init() {
        super.init(frame: .zero)
        func row(_ view: NSView, _ y: CGFloat, _ height: CGFloat) {
            view.frame = NSRect(x: 18, y: y, width: 268, height: height)
            addSubview(view)
        }
        row(TimerStyle.label("Session lengths", size: 16, weight: .semibold), 344, 24)
        row(cancel, 339, 36)
        cancel.frame.size.width = 32
        cancel.setAccessibilityLabel("Cancel changes")
        cancel.toolTip = "Cancel changes"
        row(focus, 257, 73)
        row(rest, 172, 73)
        row(login, 139, 24)
        let hint = TimerStyle.label("Changes apply to the next focus or break.", size: 12)
        hint.textColor = TimerStyle.muted
        row(hint, 116, 18)
        row(done, 66, 42)
        row(emergency, 32, 28)
        row(quit, 5, 26)
        quit.keyEquivalent = "q"
        quit.keyEquivalentModifierMask = .command
        quit.handler = { NSApp.terminate(nil) }
        done.handler = { [weak self] in
            guard let self else { return }
            onSave?(PomodoroSettings(workDuration: focus.seconds, restDuration: rest.seconds,
                                     launchAtLogin: login.state == .on))
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func load(_ settings: PomodoroSettings) {
        login.title = "Launch at login"
        focus.seconds = settings.workDuration
        rest.seconds = settings.restDuration
        login.state = settings.launchAtLogin ? .on : .off
    }

    func updateEmergency(_ engine: SessionEngine) {
        let left = engine.emergencyShoosRemaining()
        emergency.title = "Emergency Shoo (\(left) left)   ⌃⌥⌘."
        if case .resting = engine.state {
            emergency.isEnabled = left > 0 && !engine.restCompleted()
        } else {
            emergency.isEnabled = false
        }
    }
}

final class DurationControl: NSView {
    private let value = TimerStyle.label("", size: 13)
    private let stepper = NSStepper()
    private var choices: [CardButton] = []
    var seconds: TimeInterval {
        get { stepper.doubleValue }
        set {
            stepper.doubleValue = newValue
            value.stringValue = "\(stepper.integerValue / 60) min"
            choices.forEach { button in
                button.primary = button.tag == stepper.integerValue
                button.setAccessibilityValue(button.primary ? "Selected" : "Not selected")
            }
        }
    }

    init(_ name: String, presets: [Int], range: ClosedRange<TimeInterval>) {
        super.init(frame: .zero)
        let title = TimerStyle.label(name, size: 14, weight: .semibold)
        title.alignment = .left
        title.frame = NSRect(x: 0, y: 47, width: 100, height: 20)
        addSubview(title)
        value.frame = NSRect(x: 170, y: 46, width: 66, height: 21)
        addSubview(value)
        stepper.minValue = range.lowerBound
        stepper.maxValue = range.upperBound
        stepper.increment = 60
        stepper.valueWraps = false
        stepper.target = self
        stepper.action = #selector(step)
        stepper.setAccessibilityLabel("\(name) length in seconds")
        stepper.frame = NSRect(x: 241, y: 42, width: 24, height: 29)
        addSubview(stepper)
        for (i, minutes) in presets.enumerated() {
            let button = CardButton("\(minutes) min", size: 13)
            button.filled = true
            button.tag = 60 * minutes
            button.frame = NSRect(x: i * 91, y: 0, width: 86, height: 37)
            button.setAccessibilityLabel("\(name) \(minutes) minutes")
            button.handler = { [weak self] in self?.seconds = Double(minutes * 60) }
            choices.append(button)
            addSubview(button)
        }
    }

    @objc private func step() { seconds = stepper.doubleValue }
    required init?(coder: NSCoder) { fatalError() }
}
