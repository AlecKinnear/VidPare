import AVFoundation
@testable import VidPare
import XCTest

final class TimelineViewTests: XCTestCase {
  private let width: CGFloat = 900

  // MARK: - xPosition

  func testXPosition_atZero() {
    let pos = TimelineView.xPosition(for: .zero, totalSeconds: 30, in: width)
    XCTAssertEqual(pos, 0)
  }

  func testXPosition_atEnd() {
    let time = CMTime(seconds: 30, preferredTimescale: 600)
    let pos = TimelineView.xPosition(for: time, totalSeconds: 30, in: width)
    XCTAssertEqual(pos, width)
  }

  func testXPosition_atMidpoint() {
    let time = CMTime(seconds: 15, preferredTimescale: 600)
    let pos = TimelineView.xPosition(for: time, totalSeconds: 30, in: width)
    XCTAssertEqual(pos, 450, accuracy: 0.01)
  }

  func testXPosition_clampsNegative() {
    let time = CMTime(seconds: -5, preferredTimescale: 600)
    let pos = TimelineView.xPosition(for: time, totalSeconds: 30, in: width)
    XCTAssertEqual(pos, 0)
  }

  func testXPosition_clampsBeyondDuration() {
    let time = CMTime(seconds: 60, preferredTimescale: 600)
    let pos = TimelineView.xPosition(for: time, totalSeconds: 30, in: width)
    XCTAssertEqual(pos, width)
  }

  func testXPosition_invalidTime() {
    let pos = TimelineView.xPosition(for: .invalid, totalSeconds: 30, in: width)
    XCTAssertEqual(pos, 0)
  }

  func testXPosition_zeroTotalDuration() {
    let zero = TimelineView.xPosition(for: .zero, totalSeconds: 0, in: width)
    XCTAssertEqual(zero, 0)

    let nonZero = TimelineView.xPosition(
      for: CMTime(seconds: 5, preferredTimescale: 600), totalSeconds: 0, in: width
    )
    XCTAssertEqual(nonZero, 0)

    let invalid = TimelineView.xPosition(for: .invalid, totalSeconds: 0, in: width)
    XCTAssertEqual(invalid, 0)
  }

  // MARK: - trimHandleOffset

  func testStartHandleOffset_atLeftEdge_staysInBounds() {
    let offset = TimelineView.trimHandleOffset(isStart: true, x: 0, width: width)
    XCTAssertEqual(offset, 0, "Start handle at x=0 must stay within timeline bounds")
    XCTAssertGreaterThanOrEqual(offset, 0, "Handle must not go off-screen left")
  }

  func testStartHandleOffset_awayFromEdge_bracketsLeft() {
    let offset = TimelineView.trimHandleOffset(isStart: true, x: 150, width: width)
    XCTAssertEqual(offset, 138, "Start handle should bracket left of position")
  }

  func testEndHandleOffset_atRightEdge_staysInBounds() {
    let offset = TimelineView.trimHandleOffset(isStart: false, x: width, width: width)
    XCTAssertEqual(offset, width - 12, "End handle at x=width must stay within timeline bounds")
    XCTAssertLessThanOrEqual(offset + 12, width, "Handle must not go off-screen right")
  }

  func testEndHandleOffset_awayFromEdge_bracketsRight() {
    let offset = TimelineView.trimHandleOffset(isStart: false, x: 700, width: width)
    XCTAssertEqual(offset, 700, "End handle should bracket right of position")
  }

  func testBothHandles_alwaysWithinBounds() {
    let positions: [CGFloat] = [0, 1, 6, 12, 100, 450, 888, 899, 900]
    for x in positions {
      let startOffset = TimelineView.trimHandleOffset(isStart: true, x: x, width: width)
      XCTAssertGreaterThanOrEqual(startOffset, 0, "Start handle off-screen at x=\(x)")
      XCTAssertLessThanOrEqual(startOffset + 12, width, "Start handle beyond right edge at x=\(x)")

      let endOffset = TimelineView.trimHandleOffset(isStart: false, x: x, width: width)
      XCTAssertGreaterThanOrEqual(endOffset, 0, "End handle off-screen at x=\(x)")
      XCTAssertLessThanOrEqual(endOffset + 12, width, "End handle beyond right edge at x=\(x)")
    }
  }

  func testEdge_leftHandleIsInPoint() {
    let edge = TimelineView.edge(at: 6, inPointX: 0, outPointX: width, width: width)
    XCTAssertEqual(edge, .inPoint)
  }

  func testEdge_rightHandleIsOutPoint() {
    let edge = TimelineView.edge(at: width - 6, inPointX: 0, outPointX: width, width: width)
    XCTAssertEqual(edge, .outPoint)
  }

  func testEdge_middleOfTimelineIsEmpty() {
    let edge = TimelineView.edge(at: 450, inPointX: 0, outPointX: width, width: width)
    XCTAssertNil(edge)
  }

  func testClampedInPoint_movesRightAndStopsShortOfOutPoint() {
    let end = CMTime(seconds: 10, preferredTimescale: 600)
    let moved = TimelineView.clampedInPoint(CMTime(seconds: 4, preferredTimescale: 600), end: end)
    XCTAssertEqual(CMTimeGetSeconds(moved), 4, accuracy: 0.001)

    let tooFar = TimelineView.clampedInPoint(CMTime(seconds: 12, preferredTimescale: 600), end: end)
    XCTAssertEqual(CMTimeGetSeconds(tooFar), 9.9, accuracy: 0.001)
  }

  func testClampedOutPoint_movesLeftAndStaysInsideDuration() {
    let start = CMTime(seconds: 2, preferredTimescale: 600)
    let duration = CMTime(seconds: 10, preferredTimescale: 600)
    let moved = TimelineView.clampedOutPoint(
      CMTime(seconds: 6, preferredTimescale: 600),
      start: start,
      duration: duration
    )
    XCTAssertEqual(CMTimeGetSeconds(moved), 6, accuracy: 0.001)

    let pastEnd = TimelineView.clampedOutPoint(
      CMTime(seconds: 20, preferredTimescale: 600),
      start: start,
      duration: duration
    )
    XCTAssertEqual(CMTimeGetSeconds(pastEnd), 10, accuracy: 0.001)
  }

  func testDraggedInPoint_playheadFollowsWhenHandlePassesIt() {
    let playhead = CMTime(seconds: 10, preferredTimescale: 600)
    let end = CMTime(seconds: 40, preferredTimescale: 600)
    let resolved = TimelineView.draggedInPoint(
      proposed: CMTime(seconds: 30, preferredTimescale: 600),
      proposedX: 600,
      end: end,
      playhead: playhead,
      playheadX: 200,
      livePlayhead: playhead,
      playheadStartedBeforeInPoint: false
    )
    XCTAssertEqual(CMTimeGetSeconds(resolved.time), 30, accuracy: 0.001)
    XCTAssertEqual(CMTimeGetSeconds(resolved.playhead ?? .invalid), 30, accuracy: 0.001)
  }

  func testDraggedInPoint_dragBackLeavesPlayheadWhereTheInwardDragPutIt() {
    let parked = CMTime(seconds: 30, preferredTimescale: 600)
    let resolved = TimelineView.draggedInPoint(
      proposed: CMTime(seconds: 12, preferredTimescale: 600),
      proposedX: 240,
      end: CMTime(seconds: 40, preferredTimescale: 600),
      playhead: CMTime(seconds: 10, preferredTimescale: 600),
      playheadX: 200,
      livePlayhead: parked,
      playheadStartedBeforeInPoint: false
    )
    XCTAssertEqual(CMTimeGetSeconds(resolved.time), 12, accuracy: 0.001)
    XCTAssertNil(resolved.playhead)
  }

  func testDraggedInPoint_parkedPlayheadStaysWhileHandleMovesTowardIt() {
    let playhead = CMTime(seconds: 10, preferredTimescale: 600)
    let end = CMTime(seconds: 40, preferredTimescale: 600)
    let resolved = TimelineView.draggedInPoint(
      proposed: CMTime(seconds: 20, preferredTimescale: 600),
      proposedX: 400,
      end: end,
      playhead: playhead,
      playheadX: 200,
      livePlayhead: playhead,
      playheadStartedBeforeInPoint: true
    )
    XCTAssertEqual(CMTimeGetSeconds(resolved.time), 20, accuracy: 0.001)
    XCTAssertNil(resolved.playhead)
  }

  func testDraggedInPoint_snapsToParkedPlayheadWhenClose() {
    let playhead = CMTime(seconds: 10, preferredTimescale: 600)
    let end = CMTime(seconds: 40, preferredTimescale: 600)
    let resolved = TimelineView.draggedInPoint(
      proposed: CMTime(seconds: 10.2, preferredTimescale: 600),
      proposedX: 205,
      end: end,
      playhead: playhead,
      playheadX: 200,
      livePlayhead: playhead,
      playheadStartedBeforeInPoint: true
    )
    XCTAssertEqual(CMTimeGetSeconds(resolved.time), 10, accuracy: 0.001)
    XCTAssertNil(resolved.playhead)
  }

  func testDraggedInPoint_doesNotSnapFromFarAway() {
    let playhead = CMTime(seconds: 10, preferredTimescale: 600)
    let resolved = TimelineView.draggedInPoint(
      proposed: CMTime(seconds: 4, preferredTimescale: 600),
      proposedX: 80,
      end: CMTime(seconds: 40, preferredTimescale: 600),
      playhead: playhead,
      playheadX: 200,
      livePlayhead: playhead,
      playheadStartedBeforeInPoint: false
    )
    XCTAssertEqual(CMTimeGetSeconds(resolved.time), 4, accuracy: 0.001)
    XCTAssertNil(resolved.playhead)
  }

  func testDragTarget_playheadInTheMiddle() {
    let target = TimelineView.dragTarget(
      at: 450,
      inPointX: 0,
      outPointX: width,
      playheadX: 450,
      width: width
    )
    XCTAssertEqual(target, .playhead)
  }

  func testDragTarget_emptyTimelineIsNotThePlayhead() {
    let target = TimelineView.dragTarget(
      at: 200,
      inPointX: 0,
      outPointX: width,
      playheadX: 450,
      width: width
    )
    XCTAssertNil(target)
  }

  func testDragTarget_handleWinsWhenItOverlapsThePlayhead() {
    let target = TimelineView.dragTarget(
      at: 6,
      inPointX: 0,
      outPointX: width,
      playheadX: 6,
      width: width
    )
    XCTAssertEqual(target, .inPoint)
  }

  func testDraggedOutPoint_playheadFollowsWhenHandlePassesIt() {
    let playhead = CMTime(seconds: 15, preferredTimescale: 600)
    let resolved = TimelineView.draggedOutPoint(
      proposed: CMTime(seconds: 8, preferredTimescale: 600),
      proposedX: 160,
      start: .zero,
      duration: CMTime(seconds: 40, preferredTimescale: 600),
      playhead: playhead,
      playheadX: 300,
      livePlayhead: playhead,
      playheadStartedAfterOutPoint: false
    )
    XCTAssertEqual(CMTimeGetSeconds(resolved.time), 8, accuracy: 0.001)
    XCTAssertEqual(CMTimeGetSeconds(resolved.playhead ?? .invalid), 8, accuracy: 0.001)
  }
}
