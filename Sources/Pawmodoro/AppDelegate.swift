import AppKit
import Carbon.HIToolbox
import PawmodoroKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let settingsStore: SettingsStore
    private var engine: SessionEngine
    private lazy var statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let card = TimerCard()
    private let stage = RestStage()
    private let feedback = FocusFeedback()
    private var coverage: CoverageOrchestrator?
    private var timer: Timer?
    private var emergencyHotKey: GlobalHotKey?

    init(persistence: SettingsPersistence = UserDefaultsSettingsPersistence(), clock: PawmodoroKit.Clock = SystemClock()) {
        settingsStore = SettingsStore(persistence: persistence)
        engine = settingsStore.makeEngine(clock: clock)
        super.init()
        configureCard()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        coverage = CoverageOrchestrator(
            displayProvider: ScreenDisplayProvider(),
            onShoo: { [weak self] in self?.resolveShoo() ?? .snappedBack },
            makeVisual: { [stage] id, shoo in
                let screen = NSScreen.screens.first { $0.pawDisplayID == id } ?? NSScreen.screens[0]
                return VisualWindowController(displayID: id, screenFrame: screen.visibleFrame, stage: stage, onShoo: shoo)
            }
        )
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Pawmodoro")
            button.image?.isTemplate = true
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            button.target = self
            button.action = #selector(togglePopover)
            button.toolTip = "Pawmodoro"
        }
        render()
        NSLog("Pawmodoro: idle, status item visible=%d, paw configured=%d", statusItem.isVisible, statusItem.button?.image != nil)
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.coverage?.displaysChanged() }
        }
        emergencyHotKey = GlobalHotKey(keyCode: UInt32(kVK_ANSI_Period), modifiers: UInt32(controlKey | optionKey | cmdKey)) {
            [weak self] in self?.emergencyShoo()
        }
    }

    private func configureCard() {
        let controller = NSViewController()
        controller.view = card
        popover.contentViewController = controller
        popover.contentSize = card.bounds.size
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.behavior = .transient
        popover.delegate = self
        card.onClose = { [weak self] in self?.popover.close() }
        card.settings.handler = { [weak self] in
            guard let self else { return }
            card.showSettings(settingsStore.settings)
        }
        card.preferences.onSave = { [weak self] settings in self?.applySettings(settings) }
        card.preferences.emergency.handler = { [weak self] in self?.emergencyShoo() }
        card.primary.handler = { [weak self] in self?.primaryAction() }
        card.stop.handler = { [weak self] in self?.stop() }
        card.secondary.handler = { [weak self] in self?.takeRestNow() }
    }

    @objc private func togglePopover() {
        if popover.isShown { popover.close(); return }
        guard let button = statusItem.button else { return }
        tick()
        card.update(engine)
        // Only an explicit click on the status item activates the agent.
        // Passive breaks and their nonactivating panels leave typing alone.
        NSApp.activate()
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        card.window?.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 4)
        card.window?.makeKey()
        card.showTimer()
        DispatchQueue.main.async { [weak self] in
            guard let self, popover.isShown else { return }
            card.preparePortrait()
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if NSApp.isActive && !popover.isShown { NSApp.deactivate() }
    }

    private func primaryAction() {
        engine.poll()
        switch engine.state {
        case .idle: engine.start(); popover.close()
        case .working: engine.pause()
        case .paused: engine.resume()
        case .resting:
            popover.close()
            if engine.restCompleted() {
                render() // The deadline can fall between status ticks.
                if stage.finishFromKeyboard() { return }
            }
        }
        render()
    }

    private func stop() {
        engine.poll()
        if !isResting { engine.stop() }
        render()
    }

    private func takeRestNow() {
        engine.startRest()
        popover.close()
        render()
    }

    private func emergencyShoo() {
        guard isResting, !engine.restCompleted(), engine.emergencyShoosRemaining() > 0 else { return }
        engine.emergencyShoo()
        popover.close()
        render()
        feedback.show()
    }

    private func applySettings(_ settings: PomodoroSettings) {
        let loginChanged = settings.launchAtLogin != settingsStore.settings.launchAtLogin
        if loginChanged {
            do {
                if settings.launchAtLogin { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Pawmodoro: failed to update launch at login: \(error)")
                card.preferences.login.state = settingsStore.settings.launchAtLogin ? .on : .off
                card.preferences.login.title = "Launch at login (change failed)"
                return
            }
        }
        settingsStore.update(settings, engine: &engine)
        card.showTimer()
        tick()
    }

    private func tick() {
        engine.poll()
        render()
    }

    private func resolveShoo() -> ShooOutcome {
        let outcome = engine.attemptShoo()
        if outcome == .accepted {
            // Coverage owns the retiring visual. Reconciliation here would
            // interrupt its fly-off before the gesture handler returns.
            stage.endRest()
            popover.close()
            timer?.invalidate()
            timer = nil
            renderStatus()
            feedback.show()
        }
        return outcome
    }

    private var isResting: Bool {
        if case .resting = engine.state { return true }
        return false
    }

    private func render() {
        if isResting {
            if !stage.isCovering { popover.close(); feedback.hide() }
            stage.updateTime(remaining: engine.restRemaining(), duration: engine.phaseDuration)
        } else {
            stage.endRest()
        }
        renderStatus()
        coverage?.update(covering: isResting, restCompleted: engine.restCompleted())
    }

    private func renderStatus() {
        let text: String
        switch engine.state {
        case .idle: text = ""
        case .working: text = TimerStyle.time(engine.remaining())
        case .paused: text = "Ⅱ " + TimerStyle.time(engine.remaining())
        case .resting: text = engine.restCompleted() ? "✓" : TimerStyle.time(engine.restRemaining())
        }
        statusItem.button?.title = text.isEmpty ? "" : " " + text
        if popover.isShown { card.update(engine) }
        // A fresh timer on transition gives the outgoing visual a complete
        // animation interval. Idle and paused phases need no clock ticks.
        let running: Bool
        switch engine.state {
        case .working: running = true
        case .resting: running = !engine.restCompleted()
        default: running = false
        }
        if !running { timer?.invalidate(); timer = nil; feedback.hide() }
        else if timer == nil {
            let tickTimer = Timer(fire: Date().addingTimeInterval(0.5), interval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(tickTimer, forMode: .common)
            timer = tickTimer
        }
    }
}

@MainActor
final class ScreenDisplayProvider: DisplayProvider {
    var displays: [DisplayID] { NSScreen.screens.compactMap(\.pawDisplayID) }
}

extension NSScreen {
    var pawDisplayID: DisplayID? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return DisplayID(number.uint32Value)
    }
}
