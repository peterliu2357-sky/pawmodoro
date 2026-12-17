import Foundation

/// Identifies a connected display, independent of AppKit. The presentation layer
/// maps these to real screens; the orchestrator only ever compares identities.
public struct DisplayID: Hashable, Sendable {
    public let rawValue: UInt32
    public init(_ rawValue: UInt32) { self.rawValue = rawValue }
}

/// Supplies the set of currently-connected displays. Injected so the
/// orchestrator carries no real `NSScreen` dependency.
@MainActor
public protocol DisplayProvider: AnyObject {
    var displays: [DisplayID] { get }
}

/// One Coverage Visual, abstracted so the orchestrator can manage it without
/// knowing it is an AppKit window.
@MainActor
public protocol CoverageVisual: AnyObject {
    /// A display may keep its ID when the desktop moves or changes size.
    var fitsDisplay: Bool { get }
    func show()
    func close()
    /// The Rest's timer has elapsed (or a fresh Rest reset it): switch the
    /// Visual between its sleepy look and its awake, "Shoo me" look.
    func setRestCompleted(_ restCompleted: Bool)
}

public extension CoverageVisual {
    var fitsDisplay: Bool { true }
}

/// Coordinates Coverage across every connected display. During a Rest there is
/// exactly one Visual per display; during a Work Session there are none. The
/// Rest is a single global state, so one accepted Shoo on any display clears the
/// cats everywhere.
@MainActor
public final class CoverageOrchestrator {
    private let displayProvider: DisplayProvider
    private let onShoo: () -> ShooOutcome
    private let makeVisual: (DisplayID, @escaping () -> ShooOutcome) -> CoverageVisual

    private var visuals: [DisplayID: CoverageVisual] = [:]
    // A display ID can be reused after hotplug or an immediate new Rest.
    private var generations: [DisplayID: UUID] = [:]
    // The fly-off completion holds its controller weakly. Keep it alive until
    // reconciliation, but never count it as coverage for another Rest.
    private var departing: CoverageVisual?
    private var covering = false
    private var restCompleted = false

    public init(
        displayProvider: DisplayProvider,
        onShoo: @escaping () -> ShooOutcome,
        makeVisual: @escaping (DisplayID, @escaping () -> ShooOutcome) -> CoverageVisual
    ) {
        self.displayProvider = displayProvider
        self.onShoo = onShoo
        self.makeVisual = makeVisual
    }

    /// Reconciles the on-screen Visuals to the engine's state and the current
    /// display set. Call whenever the Rest begins/ends, and as the Rest's timer
    /// runs down — `restCompleted` flips the Visuals to their awake look the
    /// moment the timer elapses.
    public func update(covering: Bool, restCompleted: Bool = false) {
        self.covering = covering
        self.restCompleted = restCompleted
        for visual in visuals.values { visual.setRestCompleted(restCompleted) }
        reconcile()
    }

    /// The set of connected displays changed (a monitor was plugged in or
    /// removed). Re-reconciles so a mid-Rest hotplug adds or removes its cat.
    public func displaysChanged() {
        for (id, visual) in visuals where !visual.fitsDisplay {
            generations[id] = nil
            visual.close()
            visuals[id] = nil
        }
        reconcile()
    }

    /// Brings the on-screen Visual set in line with `covering` and the current
    /// displays: one Visual per display while covering, none otherwise.
    private func reconcile() {
        departing?.close()
        departing = nil
        let wanted = covering ? Set(displayProvider.displays) : []
        for (id, visual) in visuals where !wanted.contains(id) {
            generations[id] = nil
            visual.close()
            visuals[id] = nil
        }
        for id in wanted where visuals[id] == nil {
            let generation = UUID()
            generations[id] = generation
            let visual = makeVisual(id) { [weak self] in
                guard let self, self.generations[id] == generation else { return .snappedBack }
                return self.shoo(from: id)
            }
            visuals[id] = visual
            // Seed before showing: a display hotplugged after the Rest's timer
            // elapsed gets an already-awake Visual, never a sleepy flash.
            visual.setRestCompleted(restCompleted)
            visual.show()
        }
    }

    /// A Visual on `id` was flicked off its edge. The Rest is global, so an
    /// accepted Shoo ends Coverage everywhere: the flicked Visual closes itself
    /// as part of its fly-off, and we clear the cats on every other display. A
    /// Snap-back leaves the Visuals in place (the Visual itself springs back).
    private func shoo(from id: DisplayID) -> ShooOutcome {
        let outcome = onShoo()
        if outcome == .accepted {
            covering = false
            generations.removeAll()
            departing = visuals.removeValue(forKey: id)
            for visual in visuals.values { visual.close() }
            visuals.removeAll()
        }
        return outcome
    }
}
