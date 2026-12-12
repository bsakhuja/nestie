import Foundation
import Testing
@testable import NestieCore

@Suite("SyncFieldAccess")
struct SyncFieldAccessTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func optionalConstruction() {
        let none: String? = nil
        #expect(SyncValue(none) == .null)
        #expect(SyncValue("a" as String?) == .string("a"))
        #expect(SyncValue(3 as Int?) == .int(3))
        #expect(SyncValue(1.5 as Double?) == .double(1.5))
        #expect(SyncValue(date as Date?) == .date(date))
        #expect(SyncValue(true as Bool?) == .bool(true))
        #expect(SyncValue(nil as Date?) == .null)
    }

    @Test func typedReads() {
        let fields: SyncFields = [
            "s": .string("x"), "i": .int(2), "d": .double(2.5),
            "t": .date(date), "b": .bool(false), "n": .null,
        ]
        #expect(fields.string("s") == "x")
        #expect(fields.int("i") == 2)
        #expect(fields.double("d") == 2.5)
        #expect(fields.date("t") == date)
        #expect(fields.bool("b") == false)
        #expect(fields.string("n") == nil)
    }

    @Test func wrongTypeReadsAsNil() {
        let fields: SyncFields = ["s": .string("x")]
        #expect(fields.int("s") == nil)
        #expect(fields.date("s") == nil)
    }

    @Test func doubleAcceptsInteger() {
        #expect(SyncFields(dictionaryLiteral: ("d", .int(4))).double("d") == 4.0)
    }

    @Test func hasDistinguishesNullFromAbsent() {
        let fields: SyncFields = ["n": .null]
        #expect(fields.has("n"))
        #expect(!fields.has("missing"))
    }
}
