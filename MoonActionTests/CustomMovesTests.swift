import XCTest
import simd
@testable import MoonAction

/// Custom moves made in Moon Studio (.moonmove / .moonmoves, see docs/moonmove-format.md).
@MainActor
final class CustomMovesTests: XCTestCase {
    override func tearDown() async throws {
        try? CustomMoves.install([])
        CustomMoves.battleIDs = []
    }

    private let sample = #"""
    {
      "format": "moonaction.move", "version": 1,
      "id": "thunderElbow", "name": "雷霆肘击", "category": "strike",
      "impact": 0.14, "blendOut": 0.18, "hitReact": "spin", "hitStop": 0.08, "shake": 0.05,
      "keys": [
        { "t": 0.06, "ease": "out", "pose": { "spine": [0.1, 0.5, 0], "shoulderL": [-1.2, 0, 1.0], "elbowL": [-2.3, 0, 0] }, "rot": [0, 0.6, 0] },
        { "t": 0.14, "ease": "snap", "pose": { "spine": [0.2, -0.6, 0], "shoulderL": [-1.6, 0, 0.05], "elbowL": [0, 0, 0] }, "body": [0, -0.04, 0.14], "rot": [0, 6.03, 0] },
        { "t": 0.22, "pose": { "spine": [0.2, -0.55, 0] } }
      ]
    }
    """#

    func testParsesSampleMove() throws {
        let pack = try CustomMoves.parse(Data(sample.utf8))
        XCTAssertEqual(pack.moves.count, 1)
        let clip = try pack.moves[0].clip()
        XCTAssertEqual(clip.name, "custom:thunderElbow")
        XCTAssertEqual(clip.keys.count, 3)
        XCTAssertEqual(clip.impact, 0.14)
        XCTAssertEqual(clip.keys[1].ease, .snap)
        XCTAssertEqual(clip.keys[2].ease, .out, "ease defaults to out")
        XCTAssertEqual(clip.keys[1].rot!.y, 6.03, accuracy: 1e-5)
        XCTAssertEqual(HitReact.of(clip), .spin)
        XCTAssertEqual(clip.hitStop, 0.08)
        XCTAssertEqual(clip.shake, 0.05)
    }

    /// Every built-in strike and finisher survives the file format unchanged, so presets exported from the game and
    /// moves authored in Moon Studio describe motion exactly the way the animator plays it.
    func testBuiltInMovesRoundTrip() throws {
        let styles = FightStyle.allCases
        let clips = styles.flatMap { $0.strikes + $0.finishers + $0.shots }
        XCTAssertGreaterThan(clips.count, 20)
        let enc = JSONEncoder(), dec = JSONDecoder()
        for c in clips {
            let file = MoveFile(clip: c, id: c.name, name: c.name, category: "strike")
            let back = try dec.decode(MoveFile.self, from: enc.encode(file)).clip()
            XCTAssertEqual(back.keys.count, c.keys.count, c.name)
            XCTAssertEqual(back.impact, c.impact, c.name)
            XCTAssertEqual(back.blendOut, c.blendOut, c.name)
            for (a, b) in zip(c.keys, back.keys) {
                XCTAssertEqual(a.t, b.t, c.name)
                XCTAssertEqual(a.ease, b.ease, c.name)
                XCTAssertEqual(a.pose, b.pose, c.name)
                XCTAssertEqual(a.body, b.body, c.name)
                XCTAssertEqual(a.rot, b.rot, c.name)
            }
        }
    }

    func testRejectsBrokenFiles() {
        func expectInvalid(_ edit: (inout [String: Any]) -> Void, file: StaticString = #filePath, line: UInt = #line) {
            var obj = try! JSONSerialization.jsonObject(with: Data(sample.utf8)) as! [String: Any]
            edit(&obj)
            let data = try! JSONSerialization.data(withJSONObject: obj)
            XCTAssertThrowsError(try CustomMoves.parse(data), file: file, line: line)
        }
        expectInvalid { o in var k = o["keys"] as! [[String: Any]]; k[1]["t"] = 0.05; o["keys"] = k }        // time goes back
        expectInvalid { o in var k = o["keys"] as! [[String: Any]]; k[0]["pose"] = ["tail": [0, 0, 0]]; o["keys"] = k }
        expectInvalid { o in o["impact"] = 0.1 }                                                            // not on a key
        expectInvalid { o in o["impact"] = 0 }                                                              // strike needs impact
        expectInvalid { o in o["format"] = "something.else" }
        expectInvalid { o in o["version"] = 2 }
        expectInvalid { o in o["id"] = "bad id!" }
        expectInvalid { o in o["hitReact"] = "explode" }
        expectInvalid { o in var k = o["keys"] as! [[String: Any]]; k[0]["ease"] = "bounce"; o["keys"] = k }
        expectInvalid { o in var k = o["keys"] as! [[String: Any]]; k[0]["body"] = [0, 99, 0]; o["keys"] = k }
        XCTAssertThrowsError(try CustomMoves.parse(Data("not json".utf8)))
    }

    func testAssignedMovesLeadStrikeCardsAndFinish() throws {
        var move = try CustomMoves.parse(Data(sample.utf8)).moves[0]
        var finisher = move
        finisher.id = "meteorDrop"
        finisher.name = "流星坠"
        finisher.category = "finisher"
        finisher.hitReact = "slam"
        move.id = "thunderElbow"
        let pack = MovePack(name: "test", moves: [move, finisher],
                            assign: [MoveAssignment(fighters: [Roster.kai.id], strikes: ["thunderElbow"], finishers: ["meteorDrop"])])
        try CustomMoves.install([pack])

        let sig = Signatures.of(cardID: "strike_test", Roster.kai)
        XCTAssertEqual(sig.strikes.first?.name, "custom:thunderElbow", "assigned strike comes first")
        XCTAssertGreaterThan(sig.strikes.count, 5, "style moves still fill the rest of the card")
        XCTAssertEqual(sig.finisher.name, "custom:meteorDrop")
        XCTAssertEqual(HitReact.of(sig.finisher), .slam)

        let other = Roster.playable.first { $0.id != Roster.kai.id }!
        XCTAssertFalse(Signatures.of(cardID: "strike_test", other).strikes.contains { $0.name.hasPrefix("custom:") },
                       "other fighters keep their own moves")
    }

    func testViewerBattleToggleAppliesToEveryone() throws {
        try CustomMoves.install([CustomMoves.parse(Data(sample.utf8))])
        XCTAssertTrue(CustomMoves.strikes(for: Roster.kai.id).isEmpty, "unassigned moves stay out of battle")
        CustomMoves.battleIDs = ["thunderElbow"]
        XCTAssertEqual(CustomMoves.strikes(for: Roster.kai.id).first?.name, "custom:thunderElbow")
        XCTAssertEqual(Signatures.of(cardID: "x", Roster.kai).strikes.first?.name, "custom:thunderElbow")
    }

    func testCustomMovePlaysOnFighter() throws {
        let clip = try CustomMoves.parse(Data(sample.utf8)).moves[0].clip()
        let m = FighterModel(def: Roster.kai)
        m.play(clip)
        var t = 0.0
        while t < clip.impact { m.animatorTick(1.0 / 120); t += 1.0 / 120 }
        // Impact pose (with the animator's overshoot): left arm forward, elbow straight.
        XCTAssertLessThan(m.joints[.shoulderL]!.simdEulerAngles.x, -1.5)
        XCTAssertEqual(m.joints[.elbowL]!.simdEulerAngles.x, 0, accuracy: 0.15)
    }

    func testImportFileFromDisk() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("thunder.moonmove")
        try Data(sample.utf8).write(to: url)
        defer { CustomMoves.remove("thunderElbow") }
        let names = try CustomMoves.importFile(url)
        XCTAssertEqual(names, ["雷霆肘击"])
        XCTAssertNotNil(CustomMoves.clip("thunderElbow"))
        XCTAssertTrue(ViewerMoves.categories.contains { $0.id == "custom" && $0.moves.contains { $0.id == "custom:thunderElbow" } })
        CustomMoves.reload()
        XCTAssertNotNil(CustomMoves.clip("thunderElbow"), "survives a reload from Documents/Moves")
    }
}
