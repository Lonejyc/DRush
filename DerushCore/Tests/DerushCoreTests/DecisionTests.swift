import Foundation
import Testing

@testable import DerushCore

@Test func decisionSurvivesEncoding() throws {
    let data = try JSONEncoder().encode(Decision.keepJPGAndRAF)
    #expect(try JSONDecoder().decode(Decision.self, from: data) == .keepJPGAndRAF)
}
