import CoreGraphics
import Testing

@testable import DerushCore

private let frame = CGSize(width: 300, height: 200)

private func close(_ a: CGRect, _ b: CGRect) -> Bool {
    [a.minX - b.minX, a.minY - b.minY, a.width - b.width, a.height - b.height].allSatisfy { abs($0) < 1e-9 }
}

@Test func ratioFollowsTheFrameOrientation() {
    #expect(Framing.Ratio.threeTwo.value(for: frame, pivoted: false) == 1.5)
    #expect(Framing.Ratio.threeTwo.value(for: frame, pivoted: true) == 1 / 1.5)
    #expect(Framing.Ratio.fourFive.value(for: CGSize(width: 200, height: 300), pivoted: false) == 0.8)
    #expect(Framing.Ratio.free.value(for: frame, pivoted: false) == nil)
    #expect(close(Framing.centered(ratio: 1, in: frame), CGRect(x: 1.0 / 6, y: 0, width: 2.0 / 3, height: 1)))
}

@Test func draggingStaysInsideAndKeepsTheRatio() {
    let moved = Framing.drag(
        CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.5), .move, by: CGSize(width: 1, height: -1),
        ratio: nil, in: frame)
    #expect(close(moved, CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)))

    let corner = Framing.drag(
        Framing.full, .topLeft, by: CGSize(width: 0.5, height: 0.25), ratio: nil, in: frame)
    #expect(close(corner, CGRect(x: 0.5, y: 0.25, width: 0.5, height: 0.75)))

    let square = Framing.drag(
        CGRect(x: 0, y: 0, width: 0.2, height: 0.3), .bottomRight, by: CGSize(width: 2, height: 2),
        ratio: 1, in: frame)
    #expect(close(square, CGRect(x: 0, y: 0, width: 2.0 / 3, height: 1)))
}

@Test func rotatingACropFourTimesGivesItBack() {
    let rect = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
    var turned = rect
    for _ in 0..<4 { turned = Framing.rotatedClockwise(turned) }
    #expect(close(turned, rect))
    #expect(close(Framing.rotatedClockwise(rect), CGRect(x: 0.4, y: 0.1, width: 0.4, height: 0.3)))
}
