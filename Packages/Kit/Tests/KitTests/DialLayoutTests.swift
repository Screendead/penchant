import CoreGraphics
import Testing

@testable import Kit

@Suite struct DialLayoutTests {
    private func near(_ p: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool { abs(p.x - x) < 0.001 && abs(p.y - y) < 0.001 }
    private func gap(_ a: BeadPosition, _ b: BeadPosition) -> CGFloat {
        hypot(a.center.x - b.center.x, a.center.y - b.center.y)
    }
    private let clearance = 2 * DialLayout.beadRadius + DialLayout.beadGap

    @Test func emptyDayHasNoBeads() {
        #expect(DialLayout.positions([]).isEmpty)
    }

    @Test func minutesSetTheAngle() {
        let out = DialLayout.positions([
            DialBead(id: "a", minute: 0, slot: 0),
            DialBead(id: "b", minute: 360, slot: 0),
            DialBead(id: "c", minute: 720, slot: 0),
            DialBead(id: "d", minute: 1080, slot: 0),
        ])
        let r = DialGeometry.beadTrack
        #expect(near(out[0].center, 0, -r))
        #expect(near(out[1].center, r, 0))
        #expect(near(out[2].center, 0, r))
        #expect(near(out[3].center, -r, 0))
        #expect(out.allSatisfy { $0.track == 0 })
    }

    @Test func aCollisionStepsOutThenIn() {
        let out = DialLayout.positions((0..<4).map { DialBead(id: "e\($0)", minute: 552, slot: $0) })
        #expect(out.map(\.track) == [0, 1, 2, 3])
        let radii = out.map { hypot($0.center.x, $0.center.y) }
        for (radius, track) in zip(radii, DialGeometry.stackTracks) { #expect(abs(radius - track) < 0.001) }
    }

    @Test func midnightNeighboursCollide() {
        let out = DialLayout.positions([
            DialBead(id: "late", minute: 1439, slot: 0),
            DialBead(id: "early", minute: 0, slot: 1),
        ])
        #expect(out[1].track == 0)
        #expect(out[0].track == 1)
    }

    @Test func aCrowdKeepsEveryBead() {
        let beads = (0..<9).map { DialBead(id: "b\($0)", minute: 600, slot: 0) }
        let out = DialLayout.positions(beads)
        #expect(out.map(\.id) == beads.map(\.id))
    }

    @Test func outputFollowsInputOrderAndIgnoresIt() {
        let beads = [
            DialBead(id: "x", minute: 433, slot: 0), DialBead(id: "y", minute: 435, slot: 1),
            DialBead(id: "z", minute: 434, slot: 2), DialBead(id: "w", minute: 900, slot: 0),
        ]
        let forward = DialLayout.positions(beads)
        let backward = DialLayout.positions(beads.reversed())
        #expect(forward.map(\.id) == beads.map(\.id))
        #expect(Dictionary(uniqueKeysWithValues: forward.map { ($0.id, $0) })
            == Dictionary(uniqueKeysWithValues: backward.map { ($0.id, $0) }))
    }

    @Test func placedBeadsNeverTouchWhileATrackIsFree() {
        let beads = [430, 432, 455, 516, 534, 545, 548, 551].enumerated().map {
            DialBead(id: "m\($0.offset)", minute: $0.element, slot: $0.offset % 3)
        }
        let out = DialLayout.positions(beads)
        for i in out.indices { for j in out.indices where i < j { #expect(gap(out[i], out[j]) >= clearance - 0.001) } }
    }
}
