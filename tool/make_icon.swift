// Regenerate the macOS icon: swift tool/make_icon.swift
import AppKit

let directory = "macos/Runner/Assets.xcassets/AppIcon.appiconset"
for dimension in [16, 32, 64, 128, 256, 512, 1024] {
  let size = CGFloat(dimension)
  let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: dimension, pixelsHigh: dimension,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  let context = NSGraphicsContext.current!.cgContext
  context.scaleBy(x: size / 1024, y: size / 1024)
  let background = NSBezierPath(roundedRect: NSRect(x: 64, y: 64, width: 896, height: 896), xRadius: 202, yRadius: 202)
  NSColor(srgbRed: 0.065, green: 0.078, blue: 0.082, alpha: 1).setFill()
  background.fill()
  NSColor(srgbRed: 0.78, green: 0.95, blue: 0.62, alpha: 1).setFill()
  NSBezierPath(roundedRect: NSRect(x: 220, y: 302, width: 584, height: 420), xRadius: 110, yRadius: 110).fill()
  NSColor(srgbRed: 0.10, green: 0.14, blue: 0.11, alpha: 1).setFill()
  NSBezierPath(ovalIn: NSRect(x: 370, y: 370, width: 284, height: 284)).fill()
  NSColor(srgbRed: 0.78, green: 0.95, blue: 0.62, alpha: 1).setStroke()
  let lens = NSBezierPath(ovalIn: NSRect(x: 408, y: 408, width: 208, height: 208))
  lens.lineWidth = 5
  lens.stroke()
  NSColor(srgbRed: 0.78, green: 0.95, blue: 0.62, alpha: 1).setFill()
  NSBezierPath(ovalIn: NSRect(x: 478, y: 478, width: 68, height: 68)).fill()
  NSColor(srgbRed: 0.10, green: 0.14, blue: 0.11, alpha: 1).setFill()
  NSBezierPath(ovalIn: NSRect(x: 720, y: 630, width: 20, height: 20)).fill()
  NSGraphicsContext.restoreGraphicsState()
  try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(directory)/app_icon_\(dimension).png"))
}
