import Foundation
import Testing
@testable import PawmodoroKit

@Suite struct PomodoroSettingsTests {
    @Test func durationsAreClampedToTheirAllowedRanges() {
        let tooLong = PomodoroSettings(workDuration: 999 * 60, restDuration: 999 * 60, launchAtLogin: false)
        #expect(tooLong.workDuration == PomodoroSettings.workRange.upperBound)
        #expect(tooLong.restDuration == PomodoroSettings.restRange.upperBound)

        let tooShort = PomodoroSettings(workDuration: 0, restDuration: 0, launchAtLogin: false)
        #expect(tooShort.workDuration == PomodoroSettings.workRange.lowerBound)
        #expect(tooShort.restDuration == PomodoroSettings.restRange.lowerBound)
    }
}

/// An in-memory stand-in for the real (UserDefaults-backed) persistence.
final class FakePersistence: SettingsPersistence, @unchecked Sendable {
    var stored: PomodoroSettings?
    func load() -> PomodoroSettings? { stored }
    func save(_ settings: PomodoroSettings) { stored = settings }
}

@Suite struct SettingsStoreTests {
    @Test func workEditAppliesToAutomaticRestAndNextWork() {
        let clock = TestClock()
        let store = SettingsStore(persistence: FakePersistence())
        var engine = store.makeEngine(clock: clock)
        engine.start()
        clock.advance(by: 60)
        let deadline = engine.state
        store.update(PomodoroSettings(workDuration: 1800, restDuration: 600, launchAtLogin: false), engine: &engine)
        #expect(engine.state == deadline)
        clock.advance(by: 1440)
        engine.poll()
        #expect(engine.restRemaining() == 600)
        clock.advance(by: 600)
        #expect(engine.attemptShoo() == .accepted)
        #expect(engine.remaining() == 1800)
    }

    @Test func pausedAndRestEditsPreserveProgressAndEmergencyBudget() {
        let clock = TestClock()
        let store = SettingsStore(persistence: FakePersistence())
        var engine = store.makeEngine(clock: clock)
        engine.startRest()
        engine.emergencyShoo()
        clock.advance(by: 60)
        engine.pause()
        store.update(PomodoroSettings(workDuration: 1800, restDuration: 600, launchAtLogin: false), engine: &engine)
        clock.advance(by: 90)
        engine.resume()
        #expect(engine.remaining() == 1440)
        clock.advance(by: 1440)
        engine.poll()
        #expect(engine.restRemaining() == 600)

        clock.advance(by: 60)
        let deadline = engine.state
        store.update(PomodoroSettings(workDuration: 1200, restDuration: 180, launchAtLogin: true), engine: &engine)
        #expect(engine.state == deadline)
        engine.emergencyShoo()
        #expect(engine.remaining() == 1200)
        #expect(engine.emergencyShoosRemaining() == SessionEngine.emergencyShooDailyLimit - 2)
        engine.startRest()
        #expect(engine.restRemaining() == 180)
    }

    @Test func updatedSettingsSurviveBeingReloadedFromPersistence() {
        let persistence = FakePersistence()
        let store = SettingsStore(persistence: persistence)
        let edited = PomodoroSettings(workDuration: 30 * 60, restDuration: 10 * 60, launchAtLogin: true)

        var engine = store.makeEngine(clock: TestClock())
        store.update(edited, engine: &engine)
        let reloaded = SettingsStore(persistence: persistence)

        #expect(reloaded.settings == edited)
        var restored = reloaded.makeEngine(clock: TestClock())
        restored.start()
        #expect(restored.remaining() == 1800)
        restored.startRest()
        #expect(restored.restRemaining() == 600)
    }

    @Test func fallsBackToTheDefaultsWhenNothingHasBeenPersisted() {
        let store = SettingsStore(persistence: FakePersistence())

        #expect(store.settings == .default)
    }
}
