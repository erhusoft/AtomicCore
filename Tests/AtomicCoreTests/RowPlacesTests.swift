import Testing
@testable import AtomicCore

@Suite struct RowPlacesTests {
    @Test func rowsOfSeveralLengthsAreFoundWhereTheyBegin() {
        var places = RowPlaces()
        places.append(3, length: 10, gap: 2)
        places.append(1, length: 30, gap: 5)
        places.append(2, length: 10, gap: 2)
        #expect(places.count == 6 && places.end == 95 && places.lastGap == 2)
        #expect((0..<6).map(places.start) == [0, 12, 24, 36, 71, 83])
        #expect((0..<6).map(places.length) == [10, 10, 10, 30, 10, 10])
        for row in 0..<6 { #expect(Int(places.position(at: places.start(of: row))) == row) }
        #expect(places.position(at: -5) == 0 && places.position(at: 6) == 0.5 && places.position(at: 53.5) == 3.5)
        #expect(places.position(at: 95) == 6 && places.position(at: 1000) == 6)
    }

    @Test func thereMayBeNoRowsOrNoRoom() {
        #expect(RowPlaces().end == 0 && RowPlaces().position(at: 10) == 0 && RowPlaces().start(of: 0) == 0)
        let flat = RowPlaces(count: 4, length: 0, gap: 0)
        #expect(flat.count == 4 && flat.end == 0 && flat.position(at: 0) == 0)
    }

    @Test func aRowIsAsLongAsItWasOnlyInTheSameBreadth() {
        let row = RowLength(breadth: 200, length: 30, gap: 8)
        #expect(row.isKnown(for: 200) && !row.isKnown(for: 210) && !row.isKnown(for: nil))
        #expect(!RowLength.unknown.isKnown(for: 200))
    }
}
