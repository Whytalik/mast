import XCTest
@testable import MastCore

final class PhoneCodeTests: XCTestCase {
    let secret = Data("12345678901234567890".utf8)   // RFC 6238, appendix B

    func testKnownCodes() {
        for (t, code) in [(59, "287082"), (1_111_111_109, "081804"), (1_234_567_890, "005924"), (20_000_000_000, "353130")] {
            XCTAssertEqual(PhoneCode.code(secret, step: t / 30), code)
        }
    }

    func testBase32() {
        XCTAssertEqual(PhoneCode.text(secret), "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")
        XCTAssertEqual(PhoneCode.secret("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"), secret)
        XCTAssertNil(PhoneCode.secret("GEZDGNBV"))
        XCTAssertNil(PhoneCode.secret("gezdgnbvgy3tqojqgezdgnbvgy3tqoj!"))
        let zeros = Data(count: 20); XCTAssertEqual(PhoneCode.secret(PhoneCode.text(zeros)), zeros)
    }

    func testACodeWorksOnceAndNotForLong() {
        let now = Date(timeIntervalSince1970: 3000), code = PhoneCode.code(secret, step: 100)
        XCTAssertEqual(PhoneCode.match(code, secret, at: now, used: 0), 100)
        XCTAssertNil(PhoneCode.match(code, secret, at: now, used: 100))
        XCTAssertEqual(PhoneCode.match(code, secret, at: now.addingTimeInterval(59), used: 0), 100)
        XCTAssertNil(PhoneCode.match(code, secret, at: now.addingTimeInterval(60), used: 0))
        XCTAssertNil(PhoneCode.match("", secret, at: now, used: 0))
    }
}
