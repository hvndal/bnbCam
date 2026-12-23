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

    func testPlanLimitsStopAtTheirSize() {
        for (plan, limit) in [(Plan.duo, 2), (Plan.trio, 3)] {
            let below = Set((1..<limit).map { PlanRules.placeKey("Place \($0)") })
            let full = Set((1...limit).map { PlanRules.placeKey("Place \($0)") })
            XCTAssertTrue(PlanRules.canAddStay(named: "New", activePlaces: below, plan: plan))
            XCTAssertFalse(PlanRules.canAddStay(named: "New", activePlaces: full, plan: plan))
            XCTAssertTrue(PlanRules.canAddStay(named: "place 1", activePlaces: full, plan: plan))
        }
    }

    func testPortfolioHasNoLimit() {
        let many = Set((1...200).map { PlanRules.placeKey("Place \($0)") })
        XCTAssertTrue(PlanRules.canAddStay(named: "New", activePlaces: many, plan: .portfolio))
    }

    func testPlaceKeyIgnoresCaseAndAccents() {
        XCTAssertEqual(PlanRules.placeKey("Café Résidence"), PlanRules.placeKey("cafe residence"))
    }

    func testPlansAreOrdered() {
        XCTAssertTrue(Plan.single < Plan.duo && Plan.duo < Plan.trio && Plan.trio < Plan.portfolio)
    }

    func testEveryOfferHasAUniqueRoundTrippingProductID() {
        XCTAssertEqual(Offer.all.count, Plan.allCases.count * Billing.allCases.count)
        XCTAssertEqual(Set(Offer.all.map(\.productID)).count, Offer.all.count)
        for offer in Offer.all {
            XCTAssertEqual(Offer(productID: offer.productID), offer)
        }
        XCTAssertNil(Offer(productID: "com.example.other"))
        XCTAssertEqual(Offer(plan: .trio, billing: .yearly).productID, "com.beforecam.app.sub.trio.yearly")
        XCTAssertEqual(Offer(plan: .portfolio, billing: .lifetime).productID, "com.beforecam.app.lifetime.portfolio")
    }
}
