import XCTest
@testable import BattleCore

final class CustomFighterTests: XCTestCase {
    override func tearDown() { FighterRoster.registerCustom([]) }

    func testEveryRoleAndRarityGeneratesAValidFighter() {
        for rarity in Rarity.allCases {
            for role in CustomFighterSpec.Role.allCases {
                let spec = CustomFighterSpec(id: CustomFighterSpec.newID(), nameZH: "测试", element: .grn, rarity: rarity, role: role)
                let d = FighterRoster.make(spec)
                XCTAssertTrue(FighterRoster.isCustom(d.id))
                XCTAssertEqual(d.rarity, rarity)
                XCTAssertEqual(d.deck.count, 5)
                for c in d.deck {
                    switch c.kind {
                    case .strike: XCTAssertEqual(c.cost, 20); XCTAssertTrue((6...8).contains(c.hits))
                    case .blast: XCTAssertEqual(c.cost, 30); XCTAssertEqual(c.hits, 6)
                    case .special: XCTAssertEqual(c.cost, 50)
                    case .support: XCTAssertNotNil(c.support)
                    case .ultimate: XCTFail("ultimates are not in decks")
                    }
                }
                XCTAssertEqual(d.ultimate.kind, .ultimate)
                XCTAssertEqual(d.gauge == nil, rarity == .sp, "only LL / UL get a unique gauge")
                XCTAssertGreaterThan(d.benchmark.hp, 2_000_000)
            }
        }
    }

    func testRegisteredCustomFightersAreFoundAndCanBattle() {
        let spec = CustomFighterSpec(id: "custom.test1", nameZH: "自建", element: .pur, rarity: .ul, role: .striker)
        FighterRoster.registerCustom([spec])
        XCTAssertEqual(FighterRoster.byID("custom.test1")?.nameZH, "自建")
        XCTAssertEqual(FighterRoster.everyone.count, FighterRoster.all.count + 1)
        XCTAssertEqual(FighterRoster.all.count, 10, "built-in roster unchanged")

        let mine = [FighterLoadout(def: FighterRoster.byID("custom.test1")!), FighterLoadout(def: FighterRoster.lan)]
        var b = BattleEngine(player: mine, enemy: [FighterLoadout(def: FighterRoster.nova)], seed: 8)
        var a0 = AIController(side: 0, difficulty: .challenge), a1 = AIController(side: 1, difficulty: .standard)
        var frames = 0
        while !b.over && frames < 60 * 300 {
            var ev = b.advance(1.0 / 60)
            a0.update(&b, &ev)
            a1.update(&b, &ev)
            frames += 1
        }
        XCTAssertTrue(b.over)
    }

    func testSpecRoundTripsAsJSON() throws {
        let spec = CustomFighterSpec(id: "custom.x", nameZH: "月", nameEN: "Moon", title: "测试", element: .blu, rarity: .ll,
                                     role: .support, moveStyle: "dancer", lookTemplate: "aria", tags: [.psychic])
        let data = try JSONEncoder().encode([spec])
        XCTAssertEqual(try JSONDecoder().decode([CustomFighterSpec].self, from: data), [spec])
    }
}
