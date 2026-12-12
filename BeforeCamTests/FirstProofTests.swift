import XCTest
@testable import BeforeCam

final class FirstProofTests: XCTestCase {
    override func setUp() {
        super.setUp()
        FreeProof.reset()
    }

    override func tearDown() {
        FreeProof.reset()
        super.tearDown()
    }

    func testOneFreePhotoWithoutPlan() {
        XCTAssertTrue(FreeProof.allowsCapture(plan: nil))
        FreeProof.markUsed()
        XCTAssertFalse(FreeProof.allowsCapture(plan: nil))
    }

    func testAnyPlanAlwaysAllowsCapture() {
        FreeProof.markUsed()
        for plan in Plan.allCases {
            XCTAssertTrue(FreeProof.allowsCapture(plan: plan))
        }
    }

    func testRolesSuggestTheExpectedPlans() {
        XCTAssertEqual(UserRole.owner.suggestedPlan, .duo)
        XCTAssertEqual(UserRole.manager.suggestedPlan, .portfolio)
        XCTAssertEqual(UserRole.guest.suggestedPlan, .single)
        XCTAssertEqual(UserRole.guest.stayRole, .guest)
    }
}
