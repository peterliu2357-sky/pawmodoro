import Foundation
import Testing
@testable import PawmodoroKit

/// A display set the test controls by hand.
@MainActor
final class FakeDisplayProvider: DisplayProvider {
    var displays: [DisplayID]
    init(_ displays: [DisplayID]) { self.displays = displays }
}

/// A stand-in for a real Coverage window; records whether it is on screen and
/// can replay a Shoo (a flick off the edge) the way a real window would.
@MainActor
final class FakeVisual: CoverageVisual {
    var fitsDisplay = true
    private(set) var isShown = false
    private(set) var restCompleted = false
    private let onShoo: () -> ShooOutcome
    init(onShoo: @escaping () -> ShooOutcome) { self.onShoo = onShoo }
    func show() { isShown = true }
    func close() { isShown = false }
    func setRestCompleted(_ restCompleted: Bool) { self.restCompleted = restCompleted }

    /// Models a real flick: report the Shoo, and on `.accepted` the Visual
    /// closes itself as part of its fly-off (the orchestrator clears the rest).
    @discardableResult func flickOffEdge(finishFlyOff: Bool = true) -> ShooOutcome {
        let outcome = onShoo()
        if outcome == .accepted && finishFlyOff { close() }
        return outcome
    }
}

@MainActor
@Suite struct CoverageOrchestratorTests {
    /// Builds an orchestrator and tracks every visual it creates so tests can
    /// count the ones currently on screen.
    private func makeOrchestrator(
        displays: FakeDisplayProvider,
        onShoo: @escaping () -> ShooOutcome = { .snappedBack }
    ) -> (CoverageOrchestrator, () -> [FakeVisual]) {
        var created: [FakeVisual] = []
        let orchestrator = CoverageOrchestrator(
            displayProvider: displays,
            onShoo: onShoo,
            makeVisual: { _, shoo in
                let v = FakeVisual(onShoo: shoo)
                created.append(v)
                return v
            }
        )
        return (orchestrator, { created.filter(\.isShown) })
    }

    @Test func noVisualsWhenNotCovering() {
        let displays = FakeDisplayProvider([DisplayID(1), DisplayID(2)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays)

        orchestrator.update(covering: false)

        #expect(shown().count == 0)
    }

    @Test func oneVisualPerDisplayWhileCovering() {
        let displays = FakeDisplayProvider([DisplayID(1)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays)

        orchestrator.update(covering: true)

        #expect(shown().count == 1)
    }

    @Test func oneVisualPerDisplayAcrossMultipleDisplays() {
        let displays = FakeDisplayProvider([DisplayID(1), DisplayID(2)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays)

        orchestrator.update(covering: true)

        #expect(shown().count == 2)
    }

    @Test func oneAcceptedShooClearsEveryDisplay() {
        let displays = FakeDisplayProvider([DisplayID(1), DisplayID(2)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays, onShoo: { .accepted })
        orchestrator.update(covering: true)

        shown().first?.flickOffEdge()   // a single Shoo on one display

        #expect(shown().count == 0)
    }

    @Test(arguments: [1, 2], [true, false])
    func immediateRestAfterShooGetsFreshCoverage(displayCount: Int, finishFlyOff: Bool) throws {
        let clock = TestClock()
        var engine = SessionEngine(restDuration: 600, clock: clock)
        let displays = FakeDisplayProvider((1...displayCount).map { DisplayID(UInt32($0)) })
        let (coverage, shown) = makeOrchestrator(displays: displays) { engine.attemptShoo() }
        engine.startRest()
        clock.advance(by: 600)
        coverage.update(covering: true, restCompleted: engine.restCompleted())
        let previous = shown()
        let outgoing = try #require(previous.first)
        #expect(outgoing.flickOffEdge(finishFlyOff: finishFlyOff) == .accepted)
        #expect(outgoing.isShown == !finishFlyOff)

        // Take a Rest Now before the first Work tick.
        engine.startRest()
        coverage.update(covering: true, restCompleted: engine.restCompleted())
        let fresh = shown()
        #expect(fresh.count == displayCount)
        #expect(fresh.allSatisfy { !$0.restCompleted })
        #expect(previous.allSatisfy { !$0.isShown && $0.restCompleted })

        outgoing.close() // A late animation completion only closes the old Visual.
        clock.advance(by: 1)
        coverage.update(covering: true, restCompleted: engine.restCompleted())
        #expect(engine.restRemaining() == 599)
        #expect(shown().count == displayCount)
        #expect(fresh.allSatisfy { $0.isShown && !$0.restCompleted })
    }

    @Test func retainsFlyingVisualUntilReconciliation() {
        weak var flying: FakeVisual?
        let coverage = CoverageOrchestrator(
            displayProvider: FakeDisplayProvider([DisplayID(1)]),
            onShoo: { .accepted },
            makeVisual: { _, shoo in
                let visual = FakeVisual(onShoo: shoo)
                flying = visual
                return visual
            }
        )
        coverage.update(covering: true)
        flying?.flickOffEdge(finishFlyOff: false)
        #expect(flying?.isShown == true)
        flying?.close()
        coverage.update(covering: false)
        #expect(flying == nil)
    }

    @Test func snappedBackShooLeavesEveryVisualInPlace() {
        let displays = FakeDisplayProvider([DisplayID(1), DisplayID(2)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays, onShoo: { .snappedBack })
        orchestrator.update(covering: true)

        shown().first?.flickOffEdge()   // an early Shoo, rejected

        #expect(shown().count == 2)
    }

    @Test func staleInputCannotDismissAReplacementOnTheSameDisplay() {
        let displays = FakeDisplayProvider([DisplayID(1), DisplayID(2)])
        var accepted = 0
        let (coverage, shown) = makeOrchestrator(displays: displays) {
            accepted += 1
            return .accepted
        }
        coverage.update(covering: true, restCompleted: true)
        let first = shown()
        first[0].fitsDisplay = false
        coverage.displaysChanged()
        #expect(!first[0].isShown && first[1].isShown)
        #expect(first[0].flickOffEdge() == .snappedBack)
        let second = shown()
        #expect(second[0].flickOffEdge() == .accepted)
        coverage.update(covering: true, restCompleted: true)
        #expect(second[1].flickOffEdge() == .snappedBack)
        #expect(accepted == 1)
        #expect(shown().count == 2)
    }

    @Test func restCompletionIsForwardedToEveryVisual() {
        let displays = FakeDisplayProvider([DisplayID(1), DisplayID(2)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays)

        orchestrator.update(covering: true)                       // Rest running
        #expect(shown().allSatisfy { !$0.restCompleted })

        orchestrator.update(covering: true, restCompleted: true)  // timer hit 00:00
        #expect(shown().allSatisfy { $0.restCompleted })
    }

    @Test func aVisualCreatedByHotplugReceivesTheCurrentRestCompletion() {
        let displays = FakeDisplayProvider([DisplayID(1)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays)
        orchestrator.update(covering: true)
        orchestrator.update(covering: true, restCompleted: true)   // timer hit 00:00

        displays.displays = [DisplayID(1), DisplayID(2)]           // monitor plugged in
        orchestrator.displaysChanged()

        #expect(shown().count == 2)
        #expect(shown().allSatisfy { $0.restCompleted })
    }

    @Test func displayHotplugUpdatesTheVisualSetMidRest() {
        let displays = FakeDisplayProvider([DisplayID(1)])
        let (orchestrator, shown) = makeOrchestrator(displays: displays)
        orchestrator.update(covering: true)
        #expect(shown().count == 1)

        displays.displays = [DisplayID(1), DisplayID(2)]   // a display is connected
        orchestrator.displaysChanged()
        #expect(shown().count == 2)

        displays.displays = [DisplayID(2)]                 // display 1 is disconnected
        orchestrator.displaysChanged()
        #expect(shown().count == 1)
    }
}
