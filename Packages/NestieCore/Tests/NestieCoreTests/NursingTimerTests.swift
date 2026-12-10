import Foundation
import Testing
@testable import NestieCore

private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

@Suite("NursingTimer")
struct NursingTimerTests {
    @Test func startedTimerRunsOnOneSide() {
        let timer = NursingTimer.started(on: .left, at: t0)
        #expect(timer.isRunning)
        #expect(timer.activeSide == .left)
        #expect(timer.lastSide == .left)
        #expect(timer.duration(of: .left, at: t0 + 90) == TimeInterval(90))
        #expect(timer.duration(of: .right, at: t0 + 90) == TimeInterval(0))
        #expect(timer.total(at: t0 + 90) == TimeInterval(90))
    }

    @Test func switchingBanksTheRunningSide() {
        var timer = NursingTimer.started(on: .left, at: t0)
        timer.switchSide(at: t0 + 600)
        #expect(timer.activeSide == .right)
        #expect(timer.lastSide == .right)
        #expect(timer.left == TimeInterval(600))
        #expect(timer.duration(of: .right, at: t0 + 900) == TimeInterval(300))
        #expect(timer.total(at: t0 + 900) == TimeInterval(900))
    }

    @Test func switchingBackAccumulates() {
        var timer = NursingTimer.started(on: .left, at: t0)
        timer.switchSide(at: t0 + 300)
        timer.switchSide(at: t0 + 500)
        timer.stop(at: t0 + 600)
        #expect(timer.left == TimeInterval(300 + 100))
        #expect(timer.right == TimeInterval(200))
        #expect(timer.lastSide == .left)
    }

    @Test func stopFreezesTotals() {
        var timer = NursingTimer.started(on: .right, at: t0)
        timer.stop(at: t0 + 420)
        #expect(!timer.isRunning)
        #expect(timer.activeSince == nil)
        #expect(timer.total(at: t0 + 10_000) == TimeInterval(420))
        #expect(timer.lastSide == .right)
    }

    @Test func startingTheRunningSideIsNoOp() {
        var timer = NursingTimer.started(on: .left, at: t0)
        timer.start(.left, at: t0 + 60)
        #expect(timer.activeSince == t0)
        #expect(timer.left == TimeInterval(0))
    }

    @Test func switchWhileStoppedIsNoOp() {
        var timer = NursingTimer(left: 120)
        timer.switchSide(at: t0)
        #expect(!timer.isRunning)
        #expect(timer.left == TimeInterval(120))
    }

    @Test func clockGoingBackwardsNeverSubtracts() {
        var timer = NursingTimer.started(on: .left, at: t0)
        #expect(timer.duration(of: .left, at: t0 - 60) == TimeInterval(0))
        timer.stop(at: t0 - 60)
        #expect(timer.left == TimeInterval(0))
    }

    @Test func halfSetActiveStateIsTreatedAsStopped() {
        let timer = NursingTimer(left: 60, activeSide: .right, activeSince: nil)
        #expect(!timer.isRunning)
        #expect(timer.total(at: t0) == TimeInterval(60))
    }

    @Test func setBankedOnlyWhileStopped() {
        var running = NursingTimer.started(on: .left, at: t0)
        running.setBanked(left: 999, right: 999)
        #expect(running.left == TimeInterval(0))

        var stopped = NursingTimer(left: 60, right: 60)
        stopped.setBanked(left: 300, right: -5)
        #expect(stopped.left == TimeInterval(300))
        #expect(stopped.right == TimeInterval(0))
    }

    @Test func suggestedStartAlternates() {
        #expect(BreastSide.suggestedStart(afterLastSide: nil) == .left)
        #expect(BreastSide.suggestedStart(afterLastSide: .left) == .right)
        #expect(BreastSide.suggestedStart(afterLastSide: .right) == .left)
    }

    @Test func persistedRawValuesAreStable() {
        #expect(FeedKind.breast.rawValue == "breast")
        #expect(FeedKind.bottle.rawValue == "bottle")
        #expect(BreastSide.left.rawValue == "left")
        #expect(BreastSide.right.rawValue == "right")
        #expect(BottleContent.breastMilk.rawValue == "breastMilk")
        #expect(BottleContent.formula.rawValue == "formula")
        #expect(DiaperKind.wet.rawValue == "wet")
        #expect(DiaperKind.dirty.rawValue == "dirty")
        #expect(DiaperKind.both.rawValue == "both")
    }
}
