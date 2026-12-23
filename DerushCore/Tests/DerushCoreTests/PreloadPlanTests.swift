import Testing

@testable import DerushCore

@Test func currentPhotoComesFirst() {
    let requests = PreloadPlan.requests(current: 10, count: 50, direction: 1)
    #expect(requests.prefix(2) == [.init(index: 10, level: .screen), .init(index: 10, level: .full)])
}

@Test func preloadFollowsNavigationDirection() {
    let requests = PreloadPlan.requests(current: 10, count: 50, direction: -1)
    #expect(requests[2] == .init(index: 9, level: .screen))
    #expect(requests.map(\.index).min() == 4)
    #expect(requests.map(\.index).max() == 12)
}

@Test func preloadStaysInBounds() {
    let requests = PreloadPlan.requests(current: 0, count: 2, direction: 1)
    #expect(requests.allSatisfy { (0..<2).contains($0.index) })
    #expect(PreloadPlan.requests(current: 0, count: 0, direction: 1).isEmpty)
}

@Test func filesAreReadFarAhead() {
    let reads = PreloadPlan.reads(current: 10, count: 100, direction: 1)
    #expect(reads.prefix(3) == [10, 11, 9])
    #expect(reads.max() == 40)
    #expect(reads.min() == 4)
    // Tout ce qui sera décodé doit d'abord être lu.
    let decoded = PreloadPlan.requests(current: 10, count: 100, direction: 1).map(\.index)
    #expect(Set(decoded).isSubset(of: reads))
}
