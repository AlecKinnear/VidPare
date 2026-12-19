import AppKit
import CoreGraphics
import Foundation
import ImageIO

// Draws site/public/favicon.svg inside the solid icon body of Finder and DxO PhotoLab 9.
// Ignoring the soft fringe, both are 206px of artwork in a 256px icon: 100px of margin on a 1024 canvas.
let outputPath = CommandLine.arguments.count > 1
  ? CommandLine.arguments[1]
  : "/tmp/VidPare-icon-1024.png"
let size = 1024
let margin = 100

guard
  let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
  )
else {
  fputs("Could not create an icon bitmap.\n", stderr)
  exit(1)
}

context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: 1, y: -1)
let body = CGFloat(size - margin * 2)
let scale = body / 108
context.translateBy(x: CGFloat(margin), y: CGFloat(margin))
context.scaleBy(x: scale, y: scale)
context.translateBy(x: -10, y: -10)

let tile = CGPath(
  roundedRect: CGRect(x: 10, y: 10, width: 108, height: 108),
  cornerWidth: 26,
  cornerHeight: 26,
  transform: nil
)
context.addPath(tile)
context.clip()

let start = CGColor(red: 79.0 / 255, green: 162.0 / 255, blue: 1, alpha: 1)
let end = CGColor(red: 0, green: 69.0 / 255, blue: 199.0 / 255, alpha: 1)
guard
  let gradient = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [start, end] as CFArray,
    locations: [0, 1]
  )
else {
  fputs("Could not create the icon gradient.\n", stderr)
  exit(1)
}
context.drawLinearGradient(
  gradient,
  start: CGPoint(x: 16, y: 10),
  end: CGPoint(x: 112, y: 118),
  options: []
)

let mark = CGMutablePath()
mark.move(to: CGPoint(x: 38, y: 40))
mark.addLine(to: CGPoint(x: 53, y: 40))
mark.addLine(to: CGPoint(x: 64, y: 67))
mark.addLine(to: CGPoint(x: 75, y: 40))
mark.addLine(to: CGPoint(x: 90, y: 40))
mark.addLine(to: CGPoint(x: 70, y: 89))
mark.addLine(to: CGPoint(x: 58, y: 89))
mark.closeSubpath()
context.addPath(mark)
context.setFillColor(CGColor(gray: 1, alpha: 1))
context.fillPath()

guard let image = context.makeImage() else {
  fputs("Could not read the icon bitmap.\n", stderr)
  exit(1)
}
let url = URL(fileURLWithPath: outputPath)
guard
  let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
else {
  fputs("Could not create \(outputPath).\n", stderr)
  exit(1)
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else {
  fputs("Could not write \(outputPath).\n", stderr)
  exit(1)
}
