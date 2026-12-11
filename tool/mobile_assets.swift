// Regenerate mobile icons and Android TV launcher artwork: swift tool/mobile_assets.swift
import AppKit
let source = NSImage(contentsOfFile: "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png")!
func render(_ path: String, _ width: Int, _ height: Int, _ draw: () -> Void) throws {
  let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
  NSColor(srgbRed: 0.063, green: 0.075, blue: 0.082, alpha: 1).setFill()
  NSRect(x: 0, y: 0, width: width, height: height).fill()
  draw()
  NSGraphicsContext.restoreGraphicsState()
  let bitmap = NSBitmapImageRep(cgImage: cg.makeImage()!)
  try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
for (density, size) in [("mdpi",48),("hdpi",72),("xhdpi",96),("xxhdpi",144),("xxxhdpi",192)] {
  try render("android/app/src/main/res/mipmap-\(density)/ic_launcher.png", size, size) {
    source.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
  }
}
let icons = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
let json = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "\(icons)/Contents.json"))) as! [String: Any]
for icon in json["images"] as! [[String: String]] {
  guard let file = icon["filename"], let sizeText = icon["size"], let scaleText = icon["scale"] else { continue }
  let size = Int(Double(sizeText.components(separatedBy: "x")[0])! * Double(scaleText.replacingOccurrences(of: "x", with: ""))!)
  try render("\(icons)/\(file)", size, size) { source.draw(in: NSRect(x: 0, y: 0, width: size, height: size)) }
}
try render("android/app/src/main/res/drawable/tv_banner.png", 320, 180) {
  source.draw(in: NSRect(x: 16, y: 38, width: 104, height: 104))
  ("IPCam" as NSString).draw(at: NSPoint(x: 134, y: 85), withAttributes: [
    .font: NSFont.systemFont(ofSize: 33, weight: .semibold), .foregroundColor: NSColor.white])
  ("LOCAL CAMERA VIEWER" as NSString).draw(at: NSPoint(x: 135, y: 65), withAttributes: [
    .font: NSFont.systemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.lightGray])
}
