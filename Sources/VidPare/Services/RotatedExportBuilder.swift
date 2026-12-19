import AVFoundation
import CoreGraphics

enum RotatedExportBuilder {
  struct Product {
    let asset: AVMutableComposition
    let timeRange: CMTimeRange
    let videoComposition: AVVideoComposition?
  }

  static func make(
    asset: AVURLAsset,
    trimRange: CMTimeRange,
    rotation: VideoRotation,
    passthrough: Bool
  ) async throws -> Product {
    guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first else {
      throw ExportError.exportFailed("The file does not contain a video track.")
    }

    let naturalSize = try await sourceVideo.load(.naturalSize)
    let sourceTransform = try await sourceVideo.load(.preferredTransform)
    let transform = VideoRotation.composedTransform(
      naturalSize: naturalSize,
      sourceTransform: sourceTransform,
      userRotation: rotation
    )

    let composition = AVMutableComposition()
    guard
      let videoTrack = composition.addMutableTrack(
        withMediaType: .video,
        preferredTrackID: kCMPersistentTrackID_Invalid
      )
    else {
      throw ExportError.exportFailed("Could not add a video track.")
    }
    try videoTrack.insertTimeRange(trimRange, of: sourceVideo, at: .zero)
    try await insertAudioTrack(from: asset, trimRange: trimRange, into: composition)

    let compositionDuration = composition.duration
    let timeRange = CMTimeRange(start: .zero, duration: compositionDuration)

    if passthrough {
      // QA1744: passthrough ignores a video composition. The track matrix is the rotation.
      videoTrack.preferredTransform = transform
      return Product(asset: composition, timeRange: timeRange, videoComposition: nil)
    }

    let videoComposition = try await reencodeComposition(
      sourceVideo: sourceVideo,
      compositionTrack: videoTrack,
      transform: transform,
      naturalSize: naturalSize,
      duration: compositionDuration
    )
    return Product(asset: composition, timeRange: timeRange, videoComposition: videoComposition)
  }

  private static func insertAudioTrack(
    from asset: AVURLAsset,
    trimRange: CMTimeRange,
    into composition: AVMutableComposition
  ) async throws {
    guard let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first else {
      return
    }
    guard
      let audioTrack = composition.addMutableTrack(
        withMediaType: .audio,
        preferredTrackID: kCMPersistentTrackID_Invalid
      )
    else {
      throw ExportError.exportFailed("Could not add an audio track.")
    }
    try audioTrack.insertTimeRange(trimRange, of: sourceAudio, at: .zero)
  }

  private static func reencodeComposition(
    sourceVideo: AVAssetTrack,
    compositionTrack: AVMutableCompositionTrack,
    transform: CGAffineTransform,
    naturalSize: CGSize,
    duration: CMTime
  ) async throws -> AVMutableVideoComposition {
    let display = VideoRotation.boundingSize(naturalSize: naturalSize, transform: transform)
    let renderSize = CGSize(width: evenPixel(display.width), height: evenPixel(display.height))
    guard renderSize.width > 0, renderSize.height > 0 else {
      throw ExportError.exportFailed("The rotated video has no visible frame.")
    }

    let frameRate = try await sourceVideo.load(.nominalFrameRate)
    let timescale = CMTimeScale(max(1, Int32(frameRate.rounded())))
    let videoComposition = AVMutableVideoComposition()
    videoComposition.renderSize = renderSize
    videoComposition.frameDuration = CMTime(value: 1, timescale: timescale)

    let instruction = AVMutableVideoCompositionInstruction()
    instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
    let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compositionTrack)
    layerInstruction.setTransform(transform, at: .zero)
    instruction.layerInstructions = [layerInstruction]
    videoComposition.instructions = [instruction]
    return videoComposition
  }

  private static func evenPixel(_ value: CGFloat) -> CGFloat {
    let rounded = value.rounded()
    return rounded.truncatingRemainder(dividingBy: 2) == 0 ? rounded : rounded + 1
  }
}
