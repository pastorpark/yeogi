#!/usr/bin/env swift
//
// Draws the 여기 (Yeogi) app icon and menu-bar glyph as vectors.
// Design reference: Design/AppIcon/Source/yeogi-reference.png (two stacked rounded cards; the front one is a
// "Q"/magnifier ring with a square window and a diagonal handle slot).
//
// Usage (from the repository root):
//   DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift Design/AppIcon/make_icon.swift

import Accelerate
import AppKit
import CoreGraphics
import Foundation

// MARK: - Tunables

let tileColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
let backColor = CGColor(srgbRed: 0xB1 / 255, green: 0xE6 / 255, blue: 0x41 / 255, alpha: 1)   // light green card #B1E641
let frontColor = CGColor(srgbRed: 0x75 / 255, green: 0xBC / 255, blue: 0x01 / 255, alpha: 1)  // green "Q" card #75BC01
/// Glyph width as a fraction of the 1024 canvas (Apple macOS grid tile is 824 wide).
let glyphWidth: CGFloat = 540

// MARK: - Geometry (reference-image coordinates, 1254 px canvas, y grows downward)

/// Glyph bounding box in reference coordinates, used to place the glyph.
let refBox = CGRect(x: 240, y: 264, width: 728, height: 726)
let backCard = CGRect(x: 240, y: 264, width: 552, height: 572)
let frontOuter = CGRect(x: 346, y: 366, width: 622, height: 624)
let window = CGRect(x: 504, y: 548, width: 274, height: 276)   // the square "lens"
let gap: CGFloat = 18                                          // white gap between the cards
/// Diagonal handle slot between the lines x - y = slotLow ... slotHigh (45°).
let slotLow: CGFloat = -106, slotHigh: CGFloat = 8
let tipRounding: CGFloat = 26                                  // softens slot ends and corners

func roundedRect(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Outer silhouette of the front card: big rounded left corners, a 45° chamfer at the top right.
func frontOuterPath() -> CGPath {
    let r = frontOuter, big: CGFloat = 160, small: CGFloat = 40
    let chamfer: CGFloat = 168   // length of the cut along each edge
    let p = CGMutablePath()
    p.move(to: CGPoint(x: r.minX, y: r.minY + big))
    p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + big, y: r.minY), radius: big)
    p.addArc(tangent1End: CGPoint(x: r.maxX - chamfer, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + chamfer), radius: small)
    p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY + chamfer), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: small)
    p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: 60)
    p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: big)
    p.closeSubpath()
    return p
}

func slotPath() -> CGPath {
    // Band between x - y = slotLow and x - y = slotHigh, from inside the window to beyond the corner.
    let t0: CGFloat = 640, t1: CGFloat = 1100   // positions along the 45° direction (x + y)/2
    func point(_ d: CGFloat, _ t: CGFloat) -> CGPoint { CGPoint(x: t + d / 2, y: t - d / 2) }
    let p = CGMutablePath()
    p.addLines(between: [point(slotLow, t0), point(slotHigh, t0), point(slotHigh, t1), point(slotLow, t1)])
    p.closeSubpath()
    return p
}

// MARK: - Front card mask (blur + threshold rounds the slot ends like the reference)

/// Returns an alpha mask (white = front card) at `size`×`size` covering the 1254 reference canvas.
func frontMask(size: Int) -> CGImage {
    let width = size, height = size
    var pixels = [UInt8](repeating: 0, count: width * height)
    let ctx = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    let s = CGFloat(size) / 1254
    ctx.translateBy(x: 0, y: CGFloat(height)); ctx.scaleBy(x: s, y: -s)   // reference coords, y down
    ctx.setFillColor(gray: 1, alpha: 1); ctx.addPath(frontOuterPath()); ctx.fillPath()
    ctx.setFillColor(gray: 0, alpha: 1)
    ctx.addPath(roundedRect(window, 74)); ctx.fillPath()
    ctx.addPath(slotPath()); ctx.fillPath()

    // Box blur ×3 ≈ Gaussian, then a soft threshold: rounds every corner by ~tipRounding.
    let kernel = Int(tipRounding * s * 2) | 1
    var tmpPixels = [UInt8](repeating: 0, count: width * height)
    pixels.withUnsafeMutableBytes { srcRaw in
        tmpPixels.withUnsafeMutableBytes { tmpRaw in
            var src = vImage_Buffer(data: srcRaw.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width)
            var tmp = vImage_Buffer(data: tmpRaw.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width)
            for _ in 0..<3 {
                vImageBoxConvolve_Planar8(&src, &tmp, nil, 0, 0, UInt32(kernel), UInt32(kernel), 0, vImage_Flags(kvImageEdgeExtend))
                vImageCopyBuffer(&tmp, &src, 1, vImage_Flags(kvImageNoFlags))
            }
        }
    }
    // Tight threshold at 50 % (smoothstep over ±4 grey levels ≈ 1–2 px at this size) keeps edges crisp.
    for i in pixels.indices {
        let t = max(0, min(1, (Double(pixels[i]) - 123.5) / 8))
        pixels[i] = UInt8((t * t * (3 - 2 * t) * 255).rounded())
    }
    let provider = CGDataProvider(data: Data(pixels) as CFData)!
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                   space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
}

let maskImage = frontMask(size: 2508)

// MARK: - Rendering

enum Style { case appIcon, template }

func render(pixelSize: Int, style: Style) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixelSize, pixelsHigh: pixelSize, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    ctx.interpolationQuality = .high
    let unit = CGFloat(pixelSize) / 1024
    ctx.scaleBy(x: unit, y: unit)

    // Map reference coordinates (y down) into the 1024 canvas (y up), glyph centred.
    let glyph: CGFloat = style == .appIcon ? glyphWidth : 1000
    let k = glyph / refBox.width
    let refToCanvas = CGAffineTransform(translationX: 512, y: 512)
        .scaledBy(x: k, y: -k)
        .translatedBy(x: -refBox.midX, y: -refBox.midY)

    if style == .appIcon {
        let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
        ctx.saveGState()
        if pixelSize >= 128 { ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 20, color: CGColor(gray: 0, alpha: 0.12)) }
        ctx.addPath(roundedRect(tile, 185)); ctx.setFillColor(tileColor); ctx.fillPath()
        ctx.restoreGState()
    }

    let back = style == .appIcon ? backColor : CGColor(gray: 0, alpha: 0.42)
    let front = style == .appIcon ? frontColor : CGColor(gray: 0, alpha: 1)

    ctx.saveGState()
    ctx.concatenate(refToCanvas)
    // Back card.
    ctx.addPath(roundedRect(backCard, 150)); ctx.setFillColor(back); ctx.fillPath()
    // Gap around the front card: tile colour on the icon, transparent on the template glyph.
    if style == .template { ctx.setBlendMode(.clear) }
    ctx.addPath(frontOuterPath()); ctx.setLineWidth(gap * 2); ctx.setLineJoin(.round)
    ctx.setStrokeColor(tileColor); ctx.setFillColor(tileColor); ctx.drawPath(using: .fillStroke)
    ctx.setBlendMode(.normal)
    // Front card through the rounded mask.
    ctx.saveGState()
    // The mask's first row is the reference top; flip so it lands at reference y = 0.
    ctx.translateBy(x: 0, y: 1254); ctx.scaleBy(x: 1, y: -1)
    ctx.clip(to: CGRect(x: 0, y: 0, width: 1254, height: 1254), mask: maskImage)
    ctx.setFillColor(front); ctx.fill(CGRect(x: 0, y: 0, width: 1254, height: 1254))
    ctx.restoreGState()
    ctx.restoreGState()
    return rep
}

func write(_ rep: NSBitmapImageRep, to url: URL) {
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let appIconSet = root.appendingPathComponent("QuickFiles/Assets.xcassets/AppIcon.appiconset")
let menuBarSet = root.appendingPathComponent("QuickFiles/Assets.xcassets/MenuBarIcon.imageset")
let previewDir = root.appendingPathComponent("Design/AppIcon")

let slots: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32), ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256), ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("quickfiles.png", 1024)
]
for (file, px) in slots { write(render(pixelSize: px, style: .appIcon), to: appIconSet.appendingPathComponent(file)) }
write(render(pixelSize: 18, style: .template), to: menuBarSet.appendingPathComponent("menubar.png"))
write(render(pixelSize: 36, style: .template), to: menuBarSet.appendingPathComponent("menubar@2x.png"))
write(render(pixelSize: 1024, style: .appIcon), to: previewDir.appendingPathComponent("Yeogi-AppIcon-1024.png"))
write(render(pixelSize: 512, style: .template), to: previewDir.appendingPathComponent("Yeogi-MenuBar-512.png"))
print("Wrote \(slots.count) app icon slots, menu-bar glyph and previews.")
