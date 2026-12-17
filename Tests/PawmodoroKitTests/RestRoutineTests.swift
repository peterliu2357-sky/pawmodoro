import Testing
import PawmodoroKit

@Test(arguments: [60, 300])
func everyMinuteIncludesThreeSetsAndRecovery(duration: Int) {
    let frames = (0..<duration).map { RestRoutine(elapsed: Double($0), completed: false, reduced: false) }
    let starts = frames.filter { $0.phase == 0 }
    #expect(starts.filter { $0.move == .drink }.count == 2 * duration / 60)
    #expect(starts.filter { $0.move == .squat }.count == 3 * duration / 60)
    #expect(starts.filter { $0.move == .pushup }.count == 3 * duration / 60)
    #expect(frames.filter { $0.move == .breathe }.count == 26 * duration / 60)
    #expect(frames.last?.move == .breathe)
}

@Test func completionOverridesReducedMotionAndAnyPointInASet() {
    for time in [0.5, 23, 42.5, 60, 300] {
        for reduced in [true, false] {
            #expect(RestRoutine(elapsed: time, completed: true, reduced: reduced).move == .ready)
        }
    }
}

@Test func stillPosesHoldBetweenCues() {
    for start in [0.0, 10, 20, 32, 40, 52] {
        let still = RestRoutine(elapsed: start, completed: false, reduced: true)
        #expect(still.move == RestRoutine(elapsed: start, completed: false, reduced: false).move)
        #expect(still == RestRoutine(elapsed: start + 7.9, completed: false, reduced: true))
        if still.move == .breathe {
            #expect(still == RestRoutine(elapsed: start + 7.9, completed: false, reduced: false))
        }
    }
}

@Test(arguments: [0.0, 20.0, 40.0])
func kittenSettlesOnlyAtTheEndsOfASet(start: Double) {
    func stance(_ offset: Double) -> Double {
        RestRoutine(elapsed: start + offset, completed: false, reduced: false).stance
    }
    let end = start == 0 ? 10.0 : 12.0
    #expect(stance(0) == 0 && stance(end) == 0)
    #expect(stance(0.3) > 0 && stance(0.3) < stance(0.5))
    #expect(stance(4) == 1 && stance(8) == 1)
    #expect(stance(end - 0.5) > stance(end - 0.3) && stance(end - 0.3) > 0)
}

@Test func waterMovesOnlyAfterContactAndSettlesBeforeTheHeadLifts() {
    var contacts = 0, touching = false, splashed = false
    for i in 0..<1000 {
        let pose = RestRoutine(elapsed: Double(i) / 100, completed: false, reduced: false)
        if pose.tongue == 0 { splashed = false }
        if pose.tongue == 1 && !touching { contacts += 1; splashed = true }
        touching = pose.tongue == 1
        if pose.ripple > 0 { #expect(splashed && pose.phase < 0.69) }
        if !(0.31...0.69).contains(pose.phase) { #expect(pose.ripple == 0 && pose.tongue == 0) }
    }
    #expect(contacts == 6)
    let still = RestRoutine(elapsed: 2.5, completed: false, reduced: true)
    #expect(still.tongue == 0 && still.ripple == 0)
}
