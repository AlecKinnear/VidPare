import AVFoundation
import CoreGraphics
@testable import VidPare
import XCTest

final class VideoRotationTests: XCTestCase {
    private let landscape = CGSize(width: 1920, height: 1080)
    /// iPhone portrait matrix: landscape sensor buffers displayed upright.
    private let portraitTransform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0)

    func testDisplaySizeForQuarterTurns() {
        assertSize(
            VideoRotation.displaySize(naturalSize: landscape, sourceTransform: .identity, userRotation: .none),
            width: 1920,
            height: 1080
        )
        assertSize(
            VideoRotation.displaySize(naturalSize: landscape, sourceTransform: .identity, userRotation: .clockwise90),
            width: 1080,
            height: 1920
        )
        assertSize(
            VideoRotation.displaySize(naturalSize: landscape, sourceTransform: .identity, userRotation: .clockwise180),
            width: 1920,
            height: 1080
        )
        assertSize(
            VideoRotation.displaySize(naturalSize: landscape, sourceTransform: .identity, userRotation: .clockwise270),
            width: 1080,
            height: 1920
        )
    }

    func testClockwise90Transform() {
        let transform = VideoRotation.composedTransform(
            naturalSize: landscape,
            sourceTransform: .identity,
            userRotation: .clockwise90
        )
        assertTransform(transform, a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0)
        assertMappedBox(transform, naturalSize: landscape, width: 1080, height: 1920)
    }

    func testClockwise180And270StayInPositiveQuadrant() {
        let half = VideoRotation.composedTransform(
            naturalSize: landscape,
            sourceTransform: .identity,
            userRotation: .clockwise180
        )
        assertMappedBox(half, naturalSize: landscape, width: 1920, height: 1080)

        let three = VideoRotation.composedTransform(
            naturalSize: landscape,
            sourceTransform: .identity,
            userRotation: .clockwise270
        )
        assertMappedBox(three, naturalSize: landscape, width: 1080, height: 1920)
    }

    func testPortraitSourcePlusQuarterTurn() {
        assertSize(
            VideoRotation.displaySize(
                naturalSize: landscape,
                sourceTransform: portraitTransform,
                userRotation: .none
            ),
            width: 1080,
            height: 1920
        )

        let transform = VideoRotation.composedTransform(
            naturalSize: landscape,
            sourceTransform: portraitTransform,
            userRotation: .clockwise90
        )
        assertMappedBox(transform, naturalSize: landscape, width: 1920, height: 1080)
        assertSize(
            VideoRotation.displaySize(
                naturalSize: landscape,
                sourceTransform: portraitTransform,
                userRotation: .clockwise90
            ),
            width: 1920,
            height: 1080
        )
    }

    func testIdentityRotationIsIdentity() {
        let transform = VideoRotation.composedTransform(
            naturalSize: landscape,
            sourceTransform: .identity,
            userRotation: .none
        )
        assertTransform(transform, a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)
    }

    func testTrimStateRotationCyclesAndResets() {
        let state = TrimState()
        state.rotateClockwise()
        XCTAssertEqual(state.rotation, .clockwise90)
        state.rotateClockwise()
        XCTAssertEqual(state.rotation, .clockwise180)
        state.rotateClockwise()
        XCTAssertEqual(state.rotation, .clockwise270)
        state.rotateClockwise()
        XCTAssertEqual(state.rotation, .none)

        state.rotateCounterclockwise()
        XCTAssertEqual(state.rotation, .clockwise270)
        state.reset(for: CMTime(seconds: 10, preferredTimescale: 600))
        XCTAssertEqual(state.rotation, .none)
        XCTAssertEqual(CMTimeGetSeconds(state.endTime), 10, accuracy: 0.001)
    }

    func testPreviewFramesSwapAtQuarterTurn() {
        let container = CGSize(width: 800, height: 600)
        let upright = RotatedVideoPlayer.frames(
            sourceSize: landscape,
            rotation: .none,
            container: container
        )
        XCTAssertEqual(upright.outer, upright.inner)
        XCTAssertEqual(upright.outer.width / upright.outer.height, 1920.0 / 1080.0, accuracy: 0.001)

        let turned = RotatedVideoPlayer.frames(
            sourceSize: landscape,
            rotation: .clockwise90,
            container: container
        )
        XCTAssertEqual(turned.outer.width, turned.inner.height, accuracy: 0.5)
        XCTAssertEqual(turned.outer.height, turned.inner.width, accuracy: 0.5)
        XCTAssertLessThanOrEqual(turned.outer.width, container.width + 0.5)
        XCTAssertLessThanOrEqual(turned.outer.height, container.height + 0.5)
        XCTAssertEqual(turned.outer.height, container.height, accuracy: 0.5)
    }

    private func assertSize(
        _ size: CGSize,
        width: CGFloat,
        height: CGFloat,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(size.width, width, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(size.height, height, accuracy: 0.5, file: file, line: line)
    }

    private func assertTransform(
        _ transform: CGAffineTransform,
        a: CGFloat,
        b: CGFloat,
        c: CGFloat,
        d: CGFloat,
        tx: CGFloat,
        ty: CGFloat,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(transform.a, a, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(transform.b, b, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(transform.c, c, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(transform.d, d, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(transform.tx, tx, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(transform.ty, ty, accuracy: 0.5, file: file, line: line)
    }

    private func assertMappedBox(
        _ transform: CGAffineTransform,
        naturalSize: CGSize,
        width: CGFloat,
        height: CGFloat,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let rect = CGRect(origin: .zero, size: naturalSize).applying(transform)
        XCTAssertEqual(rect.minX, 0, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(rect.minY, 0, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(rect.width, width, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(rect.height, height, accuracy: 0.5, file: file, line: line)
    }
}

final class VideoRotationExportTests: XCTestCase {
    @MainActor
    func testPassthroughExportAppliesQuarterTurn() async throws {
        guard let fixtureURL = Bundle.module.url(forResource: "sample", withExtension: "mp4") else {
            throw XCTSkip("Missing fixture: sample.mp4")
        }

        let asset = AVURLAsset(url: fixtureURL)
        guard let sourceTrack = try await asset.loadTracks(withMediaType: .video).first else {
            XCTFail("Fixture has no video track")
            return
        }
        let naturalSize = try await sourceTrack.load(.naturalSize)
        let sourceTransform = try await sourceTrack.load(.preferredTransform)
        let unrotated = VideoRotation.displaySize(
            naturalSize: naturalSize,
            sourceTransform: sourceTransform,
            userRotation: .none
        )
        let expected = VideoRotation.displaySize(
            naturalSize: naturalSize,
            sourceTransform: sourceTransform,
            userRotation: .clockwise90
        )
        try XCTSkipIf(
            abs(unrotated.width - unrotated.height) < 2,
            "Fixture is square, so a quarter turn would not change the display size."
        )

        let duration = try await asset.load(.duration)
        let trimSeconds = min(1.0, CMTimeGetSeconds(duration))
        let trimRange = CMTimeRange(
            start: .zero,
            end: CMTime(seconds: trimSeconds, preferredTimescale: 600)
        )
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VideoRotationTests_\(UUID().uuidString)")
            .appendingPathExtension("mp4")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let engine = VideoEngine()
        _ = try await engine.export(
            asset: asset,
            trimRange: trimRange,
            format: .mp4H264,
            quality: .passthrough,
            outputURL: outputURL,
            rotation: .clockwise90
        )

        let exported = AVURLAsset(url: outputURL)
        guard let exportedTrack = try await exported.loadTracks(withMediaType: .video).first else {
            XCTFail("Export has no video track")
            return
        }
        let exportedNatural = try await exportedTrack.load(.naturalSize)
        let exportedTransform = try await exportedTrack.load(.preferredTransform)
        let actual = VideoRotation.displaySize(
            naturalSize: exportedNatural,
            sourceTransform: exportedTransform,
            userRotation: .none
        )

        XCTAssertEqual(actual.width, expected.width, accuracy: 1)
        XCTAssertEqual(actual.height, expected.height, accuracy: 1)
        XCTAssertNotEqual(actual.width, unrotated.width, accuracy: 1)
    }
}
