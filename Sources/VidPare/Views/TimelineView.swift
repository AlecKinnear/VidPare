import AVFoundation
import SwiftUI

struct TimelineView: View {
    let thumbnails: [NSImage]
    let duration: CMTime
    let currentTime: CMTime
    @Bindable var trimState: TrimState
    var onSeek: (CMTime) -> Void
    /// Shows a frame while a handle is dragged, without moving the playhead.
    var onPreview: (CMTime) -> Void = { _ in }
    /// Returns the picture to the playhead when the handle is released.
    var onPreviewEnd: () -> Void = {}

    private static let timelineCoordinateSpace = "timeline"
    private static let handleWidth: CGFloat = 12
    private static let playheadHitWidth: CGFloat = 12
    /// How close the dragged edge must be to the playhead, in points, before it snaps.
    static let playheadSnapDistance: CGFloat = 10

    @State private var dragAnchor: DragAnchor?
    @State private var hoverCursor: HoverCursor?

    private var totalSeconds: Double {
        let durationSeconds = CMTimeGetSeconds(duration)
        return durationSeconds.isFinite && durationSeconds > 0 ? durationSeconds : 1
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height: CGFloat = 56

            ZStack(alignment: .leading) {
                // Thumbnail strip
                thumbnailStrip(width: width, height: height)

                // Dimmed regions outside trim
                dimmedOverlay(width: width, height: height)

                // Playhead
                playhead(width: width, height: height)

                // Trim handles are drawn only. The drag lives on the timeline, because a
                // gesture attached before .offset keeps its hit target at the leading edge.
                // The out-point handle is added second, so it stole that hit target.
                trimHandle(isStart: true, width: width, height: height)
                trimHandle(isStart: false, width: width, height: height)
            }
            .frame(height: height)
            .contentShape(Rectangle())
            .gesture(trimDragGesture(width: width))
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    updateResizeCursor(at: location.x, width: width)
                case .ended:
                    hideResizeCursor()
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityID.timeline)
        }
        .frame(height: 56)
        .coordinateSpace(name: Self.timelineCoordinateSpace)
        .onDisappear { hideResizeCursor() }
    }

    @ViewBuilder
    private func thumbnailStrip(width: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 0) {
            if thumbnails.isEmpty {
                Rectangle()
                    .fill(.quaternary)
                    .frame(width: width, height: height)
            } else {
                ForEach(Array(thumbnails.enumerated()), id: \.offset) { _, image in
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: width / CGFloat(thumbnails.count), height: height)
                        .clipped()
                }
            }
        }
        .cornerRadius(6)
    }

    @ViewBuilder
    private func dimmedOverlay(width: CGFloat, height: CGFloat) -> some View {
        let startX = xPosition(for: trimState.startTime, in: width)
        let endX = xPosition(for: trimState.endTime, in: width)

        // Left dim
        Rectangle()
            .fill(Color.black.opacity(0.5))
            .frame(width: max(0, startX), height: height)
            .allowsHitTesting(false)

        // Right dim
        Rectangle()
            .fill(Color.black.opacity(0.5))
            .frame(width: max(0, width - endX), height: height)
            .offset(x: endX)
            .allowsHitTesting(false)

        // Trim border
        Rectangle()
            .strokeBorder(Color.accentColor, lineWidth: 2)
            .frame(width: max(0, endX - startX), height: height)
            .offset(x: startX)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func playhead(width: CGFloat, height: CGFloat) -> some View {
        let x = xPosition(for: currentTime, in: width)
        Rectangle()
            .fill(Color.white)
            .frame(width: 2, height: height + 8)
            .shadow(color: .black.opacity(0.5), radius: 1)
            .offset(x: x - 1)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func trimHandle(isStart: Bool, width: CGFloat, height: CGFloat) -> some View {
        let time = isStart ? trimState.startTime : trimState.endTime
        let x = xPosition(for: time, in: width)

        RoundedRectangle(cornerRadius: 3)
            .fill(Color.accentColor)
            .frame(width: 12, height: height)
            .overlay(
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.white)
                    .frame(width: 2, height: 20)
            )
            .offset(x: Self.trimHandleOffset(isStart: isStart, x: x, width: width))
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isStart ? "Start trim handle" : "End trim handle")
            .accessibilityIdentifier(isStart ? AccessibilityID.startHandle : AccessibilityID.endHandle)
    }

    private func trimDragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.timelineCoordinateSpace))
            .onChanged { value in
                let anchor = dragAnchor ?? beginDrag(at: value.startLocation.x, width: width)
                guard let edge = anchor.edge else { return }
                let proposed = Self.time(forX: value.location.x, totalSeconds: totalSeconds, width: width)
                switch edge {
                case .playhead:
                    onSeek(proposed)
                case .inPoint:
                    let resolved = Self.draggedInPoint(
                        proposed: proposed,
                        proposedX: value.location.x,
                        end: trimState.endTime,
                        playhead: anchor.playhead,
                        playheadX: anchor.playheadX,
                        livePlayhead: currentTime,
                        playheadStartedBeforeInPoint: anchor.playheadStartedOutside
                    )
                    trimState.startTime = resolved.time
                    if let playhead = resolved.playhead, CMTimeCompare(playhead, currentTime) != 0 {
                        onSeek(playhead)
                    }
                    onPreview(resolved.time)
                case .outPoint:
                    let resolved = Self.draggedOutPoint(
                        proposed: proposed,
                        proposedX: value.location.x,
                        start: trimState.startTime,
                        duration: duration,
                        playhead: anchor.playhead,
                        playheadX: anchor.playheadX,
                        livePlayhead: currentTime,
                        playheadStartedAfterOutPoint: anchor.playheadStartedOutside
                    )
                    trimState.endTime = resolved.time
                    if let playhead = resolved.playhead, CMTimeCompare(playhead, currentTime) != 0 {
                        onSeek(playhead)
                    }
                    onPreview(resolved.time)
                }
            }
            .onEnded { value in
                let target = dragAnchor?.edge
                let moved = hypot(value.translation.width, value.translation.height)
                if target == nil, moved < 4 {
                    onSeek(Self.time(forX: value.location.x, totalSeconds: totalSeconds, width: width))
                }
                if target == .inPoint || target == .outPoint {
                    onPreviewEnd()
                }
                dragAnchor = nil
            }
    }

    private func beginDrag(at x: CGFloat, width: CGFloat) -> DragAnchor {
        let inX = xPosition(for: trimState.startTime, in: width)
        let outX = xPosition(for: trimState.endTime, in: width)
        let playheadX = xPosition(for: currentTime, in: width)
        let edge = Self.dragTarget(
            at: x,
            inPointX: inX,
            outPointX: outX,
            playheadX: playheadX,
            width: width
        )
        let startedOutside: Bool
        switch edge {
        case .inPoint:
            startedOutside = CMTimeCompare(currentTime, trimState.startTime) < 0
        case .outPoint:
            startedOutside = CMTimeCompare(currentTime, trimState.endTime) > 0
        case .playhead, nil:
            startedOutside = false
        }
        let anchor = DragAnchor(
            edge: edge,
            playhead: currentTime,
            playheadX: playheadX,
            playheadStartedOutside: startedOutside
        )
        dragAnchor = anchor
        return anchor
    }

    private func updateResizeCursor(at x: CGFloat, width: CGFloat) {
        let inX = xPosition(for: trimState.startTime, in: width)
        let outX = xPosition(for: trimState.endTime, in: width)
        let playheadX = xPosition(for: currentTime, in: width)
        let next: HoverCursor?
        switch Self.dragTarget(
            at: x,
            inPointX: inX,
            outPointX: outX,
            playheadX: playheadX,
            width: width
        ) {
        case .inPoint, .outPoint:
            next = .resize
        case .playhead:
            next = .hand
        case nil:
            next = nil
        }
        guard next != hoverCursor else { return }
        if hoverCursor != nil {
            NSCursor.pop()
        }
        switch next {
        case .resize:
            NSCursor.resizeLeftRight.push()
        case .hand:
            NSCursor.openHand.push()
        case nil:
            break
        }
        hoverCursor = next
    }

    private func hideResizeCursor() {
        if hoverCursor != nil {
            NSCursor.pop()
            hoverCursor = nil
        }
    }

    private func xPosition(for time: CMTime, in width: CGFloat) -> CGFloat {
        Self.xPosition(for: time, totalSeconds: totalSeconds, in: width)
    }

    static func xPosition(for time: CMTime, totalSeconds: Double, in width: CGFloat) -> CGFloat {
        let seconds = CMTimeGetSeconds(time)
        guard seconds.isFinite, totalSeconds > 0 else { return 0 }
        let clamped = min(max(seconds, 0), totalSeconds)
        return CGFloat(clamped / totalSeconds) * width
    }

    static func trimHandleOffset(isStart: Bool, x: CGFloat, width: CGFloat) -> CGFloat {
        isStart ? max(0, x - handleWidth) : min(width - handleWidth, x)
    }

    static func edge(at x: CGFloat, inPointX: CGFloat, outPointX: CGFloat, width: CGFloat) -> TrimEdge? {
        let inOrigin = trimHandleOffset(isStart: true, x: inPointX, width: width)
        let outOrigin = trimHandleOffset(isStart: false, x: outPointX, width: width)
        let onIn = x >= inOrigin && x <= inOrigin + handleWidth
        let onOut = x >= outOrigin && x <= outOrigin + handleWidth
        if onIn && onOut {
            let inMid = inOrigin + handleWidth / 2
            let outMid = outOrigin + handleWidth / 2
            return abs(x - inMid) <= abs(x - outMid) ? .inPoint : .outPoint
        }
        if onIn { return .inPoint }
        if onOut { return .outPoint }
        return nil
    }

    /// Handles win when they overlap the playhead. The playhead line is only 2 points wide,
    /// so the grab target is wider than the mark.
    static func dragTarget(
        at x: CGFloat,
        inPointX: CGFloat,
        outPointX: CGFloat,
        playheadX: CGFloat,
        width: CGFloat
    ) -> TrimEdge? {
        if let edge = edge(at: x, inPointX: inPointX, outPointX: outPointX, width: width) {
            return edge
        }
        if abs(x - playheadX) <= playheadHitWidth / 2 {
            return .playhead
        }
        return nil
    }

    static func time(forX x: CGFloat, totalSeconds: Double, width: CGFloat) -> CMTime {
        guard width > 0, totalSeconds > 0 else { return .zero }
        let fraction = min(max(x / width, 0), 1)
        return CMTime(seconds: fraction * totalSeconds, preferredTimescale: 600)
    }

    static func clampedInPoint(_ proposed: CMTime, end: CMTime) -> CMTime {
        let gap = CMTime(seconds: 0.1, preferredTimescale: 600)
        var start = proposed
        if CMTimeCompare(start, .zero) < 0 {
            start = .zero
        }
        let latest = CMTimeSubtract(end, gap)
        if CMTimeCompare(latest, .zero) <= 0 {
            return .zero
        }
        if CMTimeCompare(start, latest) > 0 {
            start = latest
        }
        return start
    }

    static func clampedOutPoint(_ proposed: CMTime, start: CMTime, duration: CMTime) -> CMTime {
        let gap = CMTime(seconds: 0.1, preferredTimescale: 600)
        var end = proposed
        let earliest = CMTimeAdd(start, gap)
        if CMTimeCompare(end, earliest) < 0 {
            end = earliest
        }
        if duration.isValid, CMTimeCompare(end, duration) > 0 {
            end = duration
        }
        return end
    }

    /// In-point drag. The playhead moves only when the handle is dragged in past it.
    /// Dragging the handle back leaves the playhead where it is, including outside the trim.
    /// A playhead already parked before the in-point stays put, so the handle can snap to it.
    static func draggedInPoint(
        proposed: CMTime,
        proposedX: CGFloat,
        end: CMTime,
        playhead: CMTime,
        playheadX: CGFloat,
        livePlayhead: CMTime,
        playheadStartedBeforeInPoint: Bool
    ) -> (time: CMTime, playhead: CMTime?) {
        let clamped = clampedInPoint(proposed, end: end)
        let time = timeSnappedToPlayhead(
            clamped,
            proposedX: proposedX,
            playhead: playhead,
            playheadX: playheadX,
            playheadIsLegal: CMTimeCompare(clampedInPoint(playhead, end: end), playhead) == 0
        )
        guard !playheadStartedBeforeInPoint else { return (time, nil) }
        if CMTimeCompare(time, livePlayhead) > 0 {
            return (time, time)
        }
        return (time, nil)
    }

    /// Out-point drag. The playhead moves only when the handle is dragged in past it.
    static func draggedOutPoint(
        proposed: CMTime,
        proposedX: CGFloat,
        start: CMTime,
        duration: CMTime,
        playhead: CMTime,
        playheadX: CGFloat,
        livePlayhead: CMTime,
        playheadStartedAfterOutPoint: Bool
    ) -> (time: CMTime, playhead: CMTime?) {
        let clamped = clampedOutPoint(proposed, start: start, duration: duration)
        let time = timeSnappedToPlayhead(
            clamped,
            proposedX: proposedX,
            playhead: playhead,
            playheadX: playheadX,
            playheadIsLegal: CMTimeCompare(
                clampedOutPoint(playhead, start: start, duration: duration),
                playhead
            ) == 0
        )
        guard !playheadStartedAfterOutPoint else { return (time, nil) }
        if CMTimeCompare(time, livePlayhead) < 0 {
            return (time, time)
        }
        return (time, nil)
    }

    static func timeSnappedToPlayhead(
        _ proposed: CMTime,
        proposedX: CGFloat,
        playhead: CMTime,
        playheadX: CGFloat,
        playheadIsLegal: Bool
    ) -> CMTime {
        guard playheadIsLegal, abs(proposedX - playheadX) <= playheadSnapDistance else {
            return proposed
        }
        return playhead
    }
}

private struct DragAnchor {
    var edge: TrimEdge?
    var playhead: CMTime
    var playheadX: CGFloat
    var playheadStartedOutside: Bool
}

enum TrimEdge {
    case inPoint
    case outPoint
    case playhead
}

private enum HoverCursor {
    case resize
    case hand
}
