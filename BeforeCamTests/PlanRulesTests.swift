import XCTest
@testable import BeforeCam

final class PlanRulesTests: XCTestCase {
    func testNoPlanAllowsNothing() {
        XCTAssertFalse(PlanRules.canAddStay(named: "Beach house", activePlaces: [], plan: nil))
    }

    func testSinglePlanCoversOnePropertyAndRepeatStaysThere() {
        let active: Set<String> = [PlanRules.placeKey("Beach House")]
        XCTAssertTrue(PlanRules.canAddStay(named: "Beach house", activePlaces: [], plan: .single))
        XCTAssertTrue(PlanRules.canAddStay(named: "  beach house ", activePlaces: active, plan: .single))
        XCTAssertFalse(PlanRules.canAddStay(named: "City flat", activePlaces: active, plan: .single))
    }

    func testPlusPlanStopsAtFive() {
        let four = Set((1...4).map { PlanRules.placeKey("Place \($0)") })
        let five = Set((1...5).map { PlanRules.placeKey("Place \($0)") })
        XCTAssertTrue(PlanRules.canAddStay(named: "New", activePlaces: four, plan: .plus))
        XCTAssertFalse(PlanRules.canAddStay(named: "New", activePlaces: five, plan: .plus))
    }

    func testPortfolioHasNoLimit() {
        let many = Set((1...200).map { PlanRules.placeKey("Place \($0)") })
        XCTAssertTrue(PlanRules.canAddStay(named: "New", activePlaces: many, plan: .portfolio))
    }

    func testPlaceKeyIgnoresCaseAndAccents() {
        XCTAssertEqual(PlanRules.placeKey("Café Résidence"), PlanRules.placeKey("cafe residence"))
    }

    func testPlansAreOrderedAndMapToProductIDs() {
        XCTAssertTrue(Plan.single < Plan.plus && Plan.plus < Plan.portfolio)
        for plan in Plan.allCases {
            XCTAssertEqual(Plan(productID: plan.productID), plan)
        }
        XCTAssertNil(Plan(productID: "com.example.other"))
    }
}
