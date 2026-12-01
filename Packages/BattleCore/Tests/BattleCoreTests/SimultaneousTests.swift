import XCTest
@testable import BattleCore

/// Simultaneous releases: blasts cancel shot for shot; ultimate / special / rush clashes are random on odd-numbered
/// occurrences and decided by the hands (special 4 · support 3 · strike 2 · blast 1) on even ones.
final class SimultaneousTests: XCTestCase {
    private let blast = ArtsCard(id: "t.b", en: "B", zh: "B", kind: .blast, power: 1, hits: 3)
    private let special = ArtsCard(id: "t.sp", en: "SP", zh: "SP", kind: .special, power: 2, hits: 1)
    private let strike = ArtsCard(id: "t.s", en: "S", zh: "S", kind: .strike, power: 1, hits: 3)
    private let support = ArtsCard(id: "t.su", en: "SU", zh: "SU", kind: .support, power: 0, hits: 0)

    private func engine(seed: UInt64 = 7) -> BattleEngine {
        var b = BattleEngine(player: [FighterRoster.kai, FighterRoster.sera, FighterRoster.lan],
                             enemy: [FighterRoster.lan, FighterRoster.sephi, FighterRoster.kross], seed: seed)
        b.sides[0].ki = 100
        b.sides[1].ki = 100
        b.timerPaused = true
        return b
    }

    private func run(_ e: inout BattleEngine, _ s: Double) -> [BattleEvent] {
        var out: [BattleEvent] = []
        var t = 0.0
        while t < s - 1e-9 { out += e.advance(1.0 / 60); t += 1.0 / 60 }
        return out
    }

    func testSimultaneousBlastsCancelShotForShot() {
        var b = engine()
        b.setHand(side: 0, slot: 0, card: blast)
        b.setHand(side: 1, slot: 0, card: blast)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        XCTAssertTrue(b.apply(.play(0), side: 1))
        let hp0 = b.sides[0].current.hp, hp1 = b.sides[1].current.hp
        let ev = run(&b, 1.5)
        let cancels = ev.filter { if case .shotsCancelled = $0 { return true } else { return false } }.count
        XCTAssertEqual(cancels, 3, "three shots each: all cancelled")
        XCTAssertEqual(b.sides[0].current.hp, hp0)
        XCTAssertEqual(b.sides[1].current.hp, hp1)
    }

    private func clash(_ b: inout BattleEngine) -> (winner: Int, byHand: Bool)? {
        b.setHand(side: 0, slot: 0, card: special)
        b.setHand(side: 1, slot: 0, card: special)
        b.sides[0].ki = 100
        b.sides[1].ki = 100
        var ev: [BattleEvent] = []
        _ = b.apply(.play(0), side: 0, events: &ev)
        _ = b.apply(.play(0), side: 1, events: &ev)
        ev += run(&b, 0.1)
        for e in ev { if case .superClash(let w, let h, _) = e { return (w, h) } }
        return nil
    }

    func testOddClashIsRandomEvenClashComparesHands() {
        var b = engine()
        let first = clash(&b)
        XCTAssertNotNil(first)
        XCTAssertEqual(first?.byHand, false, "1st clash: random")
        let loser = 1 - first!.winner
        XCTAssertNil(b.sides[loser].current.action, "the loser's move is cancelled")
        _ = run(&b, 4)
        // 2nd clash: side 1 holds the stronger hand (specials / supports) → side 1 wins.
        b.sides[0].current.hp = b.sides[0].current.maxHP
        b.sides[1].current.hp = b.sides[1].current.maxHP
        for i in 1..<4 {
            b.setHand(side: 0, slot: i, card: blast)
            b.setHand(side: 1, slot: i, card: i == 1 ? support : special)
        }
        let second = clash(&b)
        XCTAssertEqual(second?.byHand, true, "2nd clash: hand comparison")
        XCTAssertEqual(second?.winner, 1, "4+4+3 beats 1+1+1")
    }

    func testHandScoreWeights() {
        var b = engine()
        b.setHand(side: 0, slot: 0, card: special)
        b.setHand(side: 0, slot: 1, card: support)
        b.setHand(side: 0, slot: 2, card: strike)
        b.setHand(side: 0, slot: 3, card: blast)
        XCTAssertEqual(b.handScore(side: 0), 4 + 3 + 2 + 1)
    }
}
