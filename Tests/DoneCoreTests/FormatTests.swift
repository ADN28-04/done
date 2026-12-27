import XCTest
@testable import DoneCore

/// Dates en toutes lettres.
final class FormatTests: XCTestCase {
    func testLongDayTitleStartsWithACapital() {
        XCTAssertEqual(Format.longDay(day(17)), "jeudi 17 décembre")
        XCTAssertEqual(Format.longDayTitle(day(17)), "Jeudi 17 décembre")
    }
}
