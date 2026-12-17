import Foundation

/// Where `PomodoroSettings` is persisted between launches. Injected so the store
/// can be tested in memory; the app backs it with `UserDefaults`.
public protocol SettingsPersistence: Sendable {
    /// The persisted settings, or `nil` if nothing has been saved yet.
    func load() -> PomodoroSettings?
    func save(_ settings: PomodoroSettings)
}

/// Holds the current `PomodoroSettings`, seeding from persistence on launch and
/// writing every change straight back and applying it to the Session Engine.
public final class SettingsStore {
    public private(set) var settings: PomodoroSettings
    private let persistence: SettingsPersistence

    /// Loads the persisted settings, falling back to the defaults on first run.
    public init(persistence: SettingsPersistence) {
        self.persistence = persistence
        self.settings = persistence.load() ?? .default
    }

    public func makeEngine(clock: Clock) -> SessionEngine {
        SessionEngine(workDuration: settings.workDuration, restDuration: settings.restDuration, clock: clock)
    }

    /// Configure future transitions without replacing the current session.
    public func update(_ settings: PomodoroSettings, engine: inout SessionEngine) {
        self.settings = settings
        engine.configure(workDuration: settings.workDuration, restDuration: settings.restDuration)
        persistence.save(settings)
    }
}
