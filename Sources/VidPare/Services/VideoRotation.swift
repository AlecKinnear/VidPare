import AVFoundation
import CoreGraphics

/// Quarter-turn display rotation, clockwise, on top of the source track matrix.
enum VideoRotation: Int, CaseIterable, Sendable {
  case none = 0
  case clockwise90 = 90
  case clockwise180 = 180
  case clockwise270 = 270

  var degrees: Int { rawValue }

  var swapsAxes: Bool {
    self == .clockwise90 || self == .clockwise270
  }

  func turned(clockwise: Bool) -> VideoRotation {
    let delta = clockwise ? 90 : 270
    return VideoRotation(rawValue: (degrees + delta) % 360) ?? .none
  }

  /// Size a player shows after the source matrix and any extra quarter turns.
  static func displaySize(
    naturalSize: CGSize,
    sourceTransform: CGAffineTransform,
    userRotation: VideoRotation
  ) -> CGSize {
    let oriented = boundingSize(naturalSize: naturalSize, transform: sourceTransform)
    guard userRotation.swapsAxes else { return oriented }
    return CGSize(width: oriented.height, height: oriented.width)
  }

  /// Track matrix for raw sample buffers: source orientation, then the user quarter turn.
  /// The result maps `naturalSize` into a rectangle whose origin is (0, 0).
  static func composedTransform(
    naturalSize: CGSize,
    sourceTransform: CGAffineTransform,
    userRotation: VideoRotation
  ) -> CGAffineTransform {
    let sourceRect = CGRect(origin: .zero, size: naturalSize).applying(sourceTransform)
    let upright = sourceTransform.concatenating(
      CGAffineTransform(translationX: -sourceRect.minX, y: -sourceRect.minY)
    )
    let oriented = CGSize(width: abs(sourceRect.width), height: abs(sourceRect.height))
    let turned = upright.concatenating(clockwiseTransform(userRotation, around: oriented))
    return normalized(turned, naturalSize: naturalSize)
  }

  static func boundingSize(naturalSize: CGSize, transform: CGAffineTransform) -> CGSize {
    let rect = CGRect(origin: .zero, size: naturalSize).applying(transform)
    return CGSize(width: abs(rect.width), height: abs(rect.height))
  }

  /// Clockwise display matrices. Core Graphics positive rotation is the other direction;
  /// these match the track matrices AVFoundation writes for 90/180/270.
  private static func clockwiseTransform(
    _ rotation: VideoRotation,
    around size: CGSize
  ) -> CGAffineTransform {
    switch rotation {
    case .none:
      return .identity
    case .clockwise90:
      return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: size.height, ty: 0)
    case .clockwise180:
      return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: size.width, ty: size.height)
    case .clockwise270:
      return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: size.width)
    }
  }

  private static func normalized(
    _ transform: CGAffineTransform,
    naturalSize: CGSize
  ) -> CGAffineTransform {
    let rect = CGRect(origin: .zero, size: naturalSize).applying(transform)
    return transform.concatenating(
      CGAffineTransform(translationX: -rect.minX, y: -rect.minY)
    )
  }
}
