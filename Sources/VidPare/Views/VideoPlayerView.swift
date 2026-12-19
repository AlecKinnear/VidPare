import AVFoundation
import AVKit
import SwiftUI

struct RotatedVideoPlayer: View {
    let player: AVPlayer
    let sourceSize: CGSize
    let rotation: VideoRotation

    var body: some View {
        GeometryReader { geo in
            let frames = Self.frames(sourceSize: sourceSize, rotation: rotation, container: geo.size)
            VideoPlayerView(player: player)
                .frame(width: frames.inner.width, height: frames.inner.height)
                .rotationEffect(.degrees(Double(rotation.degrees)))
                .frame(width: frames.outer.width, height: frames.outer.height)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }

    /// `outer` is the letterboxed size after rotation. `inner` is the player size before the clockwise turn.
    static func frames(
        sourceSize: CGSize,
        rotation: VideoRotation,
        container: CGSize
    ) -> (outer: CGSize, inner: CGSize) {
        let displayed = rotation.swapsAxes
            ? CGSize(width: sourceSize.height, height: sourceSize.width)
            : sourceSize
        let outer = fitted(displayed, in: container)
        let inner = rotation.swapsAxes
            ? CGSize(width: outer.height, height: outer.width)
            : outer
        return (outer, inner)
    }

    private static func fitted(_ aspect: CGSize, in container: CGSize) -> CGSize {
        guard aspect.width > 0, aspect.height > 0, container.width > 0, container.height > 0 else {
            return container
        }
        let scale = min(container.width / aspect.width, container.height / aspect.height)
        return CGSize(width: aspect.width * scale, height: aspect.height * scale)
    }
}

struct VideoPlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = PlayerNSView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let playerView = nsView as? PlayerNSView else { return }
        playerView.playerLayer.player = player
    }
}

private class PlayerNSView: NSView {
    let playerLayer = AVPlayerLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(playerLayer)
        playerLayer.backgroundColor = NSColor.black.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}
