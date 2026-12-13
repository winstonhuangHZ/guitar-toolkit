#!/usr/bin/env swift
//
// Draws the single-cut electric guitar mark for macOS and iOS.
//   swift Scripts/make-app-icons.swift
//   swift Scripts/make-app-icons.swift --preview /path/to/output
//
// The production run writes the macOS iconset and ICNS, plus the iOS asset catalog.

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Geometry

/// Everything is drawn on a 1024 pt canvas and scaled down, so every size stays crisp.
let canvasSize: CGFloat = 1024

enum IconStyle {
    /// macOS: an 824 pt rounded "squircle" centred on a transparent canvas, with a shadow.
    case macOS
    /// iOS: full-bleed square; the system applies the mask, and icons must have no alpha.
    case iOS
}

let contentInset: CGFloat = 100
let contentRect = CGRect(
    x: contentInset,
    y: contentInset,
    width: canvasSize - contentInset * 2,
    height: canvasSize - contentInset * 2
)
let squircleRadius = contentRect.width * 0.2237

enum IconPalette: String, CaseIterable {
    case paper, ink

    var background: CGColor { gray(self == .paper ? 0.985 : 0.085) }
    var foreground: CGColor { gray(self == .paper ? 0.075 : 0.99) }
    var signal: CGColor {
        self == .paper ? CGColor(srgbRed: 0.12, green: 0.50, blue: 0.34, alpha: 1)
                       : CGColor(srgbRed: 0.37, green: 0.86, blue: 0.61, alpha: 1)
    }
}

func gray(_ value: CGFloat, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: value, green: value, blue: value, alpha: alpha)
}

func drawTile(in context: CGContext, style: IconStyle, palette: IconPalette) {
    context.setFillColor(palette.background)
    if style == .iOS {
        context.fill(CGRect(x: 0, y: 0, width: canvasSize, height: canvasSize))
    } else {
        let tile = CGPath(roundedRect: contentRect, cornerWidth: squircleRadius,
                          cornerHeight: squircleRadius, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: gray(0, alpha: 0.20))
        context.addPath(tile)
        context.fillPath()
        context.restoreGState()
        context.setStrokeColor(gray(0, alpha: 0.10))
        context.setLineWidth(2)
        context.addPath(tile)
        context.strokePath()
    }
}

// Landmarks measured from Gibson's front-on Les Paul Standard 50s product photo.
func guitarOutline() -> CGPath {
    let guitar = CGMutablePath()
    guitar.move(to: CGPoint(x: 410, y: 132))
    guitar.addLine(to: CGPoint(x: 402, y: 475))
    // Rounded bass shoulder, shallow waist and broad lower bout.
    guitar.addCurve(to: CGPoint(x: 330, y: 541),
                    control1: CGPoint(x: 359, y: 481), control2: CGPoint(x: 331, y: 509))
    guitar.addCurve(to: CGPoint(x: 353, y: 622),
                    control1: CGPoint(x: 329, y: 572), control2: CGPoint(x: 354, y: 597))
    guitar.addCurve(to: CGPoint(x: 298, y: 743),
                    control1: CGPoint(x: 352, y: 648), control2: CGPoint(x: 298, y: 679))
    guitar.addCurve(to: CGPoint(x: 437, y: 871),
                    control1: CGPoint(x: 291, y: 811), control2: CGPoint(x: 351, y: 868))
    guitar.addCurve(to: CGPoint(x: 579, y: 752),
                    control1: CGPoint(x: 518, y: 874), control2: CGPoint(x: 579, y: 827))
    guitar.addCurve(to: CGPoint(x: 514, y: 613),
                    control1: CGPoint(x: 582, y: 681), control2: CGPoint(x: 512, y: 646))
    // The cutaway runs down to the neck pickup before curving back to the neck.
    guitar.addCurve(to: CGPoint(x: 533, y: 548),
                    control1: CGPoint(x: 513, y: 586), control2: CGPoint(x: 534, y: 571))
    guitar.addCurve(to: CGPoint(x: 492, y: 551),
                    control1: CGPoint(x: 533, y: 522), control2: CGPoint(x: 510, y: 524))
    guitar.addCurve(to: CGPoint(x: 454, y: 523),
                    control1: CGPoint(x: 475, y: 557), control2: CGPoint(x: 457, y: 543))
    guitar.addLine(to: CGPoint(x: 449, y: 132))
    // Flared sides and the shallow book-shaped notch make the headstock distinct.
    guitar.addQuadCurve(to: CGPoint(x: 475, y: 21), control: CGPoint(x: 465, y: 94))
    guitar.addQuadCurve(to: CGPoint(x: 444, y: 19), control: CGPoint(x: 460, y: 4))
    guitar.addQuadCurve(to: CGPoint(x: 409, y: 20), control: CGPoint(x: 427, y: 4))
    guitar.addQuadCurve(to: CGPoint(x: 410, y: 132), control: CGPoint(x: 394, y: 96))
    guitar.closeSubpath()
    return guitar
}

func drawGuitar(in context: CGContext, palette: IconPalette, pixels: Int) {
    context.saveGState()
    context.translateBy(x: 435, y: 514)
    context.rotate(by: -.pi / 5.2)
    context.scaleBy(x: 0.85, y: -0.85)
    context.translateBy(x: -439, y: -440)
    context.setStrokeColor(palette.foreground)
    context.setFillColor(palette.foreground)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(pixels <= 32 ? 13 : 7)
    context.addPath(guitarOutline())
    context.drawPath(using: .fillStroke)

    if pixels >= 64 {
        context.setLineWidth(11)
        for y: CGFloat in [41, 66, 95] {
            context.move(to: CGPoint(x: 407, y: y))
            context.addLine(to: CGPoint(x: 388, y: y - 2))
            context.move(to: CGPoint(x: 468, y: y))
            context.addLine(to: CGPoint(x: 487, y: y + 1))
        }
        context.strokePath()
    }

    context.setStrokeColor(palette.background)
    context.setFillColor(palette.background)

    if pixels >= 32 {
        // Keep both pickups solid and distinct when the fine hardware drops away.
        for y: CGFloat in [582, 649] {
            let pickup = CGRect(x: 387, y: y, width: 86, height: pixels <= 32 ? 33 : 25)
            context.addPath(CGPath(roundedRect: pickup, cornerWidth: 4, cornerHeight: 4, transform: nil))
            context.fillPath()
        }
    }

    if pixels >= 64 {
        context.setLineWidth(9)
        context.move(to: CGPoint(x: 407, y: 710))
        context.addLine(to: CGPoint(x: 466, y: 703))
        context.move(to: CGPoint(x: 405, y: 735))
        context.addLine(to: CGPoint(x: 466, y: 735))

        // The raised pickguard follows the treble edge of both pickups.
        context.move(to: CGPoint(x: 483, y: 574))
        context.addLine(to: CGPoint(x: 513, y: 626))
        context.addLine(to: CGPoint(x: 493, y: 686))
        context.addLine(to: CGPoint(x: 481, y: 677))

        for y: CGFloat in [224, 293, 361, 425, 482] {
            context.move(to: CGPoint(x: 414, y: y))
            context.addLine(to: CGPoint(x: 439, y: y))
        }
        for centre in [CGPoint(x: 363, y: 548), CGPoint(x: 490, y: 744), CGPoint(x: 535, y: 743),
                       CGPoint(x: 477, y: 787), CGPoint(x: 521, y: 784)] {
            context.addEllipse(in: CGRect(x: centre.x - 7, y: centre.y - 7, width: 14, height: 14))
        }
        context.strokePath()
    }
    context.restoreGState()
}

func drawSignal(in context: CGContext, palette: IconPalette, pixels: Int) {
    let heights: [CGFloat]
    let thickness: CGFloat
    let xRange: ClosedRange<CGFloat>
    let centerY: CGFloat
    switch pixels {
    case ...16:
        // Align the narrow bars to physical pixel centers at Dock sizes.
        heights = [97, 186, 117]
        thickness = 58
        xRange = 544...800
        centerY = 480
    case 17...32:
        heights = [65, 111, 210, 148, 83]
        thickness = 32
        xRange = 560...816
        centerY = 464
    default:
        heights = [46, 89, 156, 214, 119, 151, 66]
        thickness = 24
        xRange = 548...826
        centerY = 449
    }

    let spacing = (xRange.upperBound - xRange.lowerBound) / CGFloat(heights.count - 1)
    context.saveGState()
    context.setStrokeColor(palette.signal)
    context.setLineWidth(thickness)
    context.setLineCap(.round)
    for (index, height) in heights.enumerated() {
        let x = xRange.lowerBound + CGFloat(index) * spacing
        let half = (height - thickness) / 2
        context.move(to: CGPoint(x: x, y: centerY - half))
        context.addLine(to: CGPoint(x: x, y: centerY + half))
    }
    context.strokePath()
    context.restoreGState()
}

func renderIcon(pixels: Int, style: IconStyle, palette: IconPalette = .paper) -> CGImage? {
    let alphaInfo: CGImageAlphaInfo = style == .iOS ? .noneSkipLast : .premultipliedLast
    guard let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alphaInfo.rawValue
    ) else { return nil }

    let scale = CGFloat(pixels) / canvasSize
    context.scaleBy(x: scale, y: scale)
    context.setAllowsAntialiasing(true)
    drawTile(in: context, style: style, palette: palette)
    drawGuitar(in: context, palette: palette, pixels: pixels)
    drawSignal(in: context, palette: palette, pixels: pixels)
    return context.makeImage()
}

func pngData(for image: CGImage) throws -> Data {
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
        data,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG encoder failed"])
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "IconGen", code: 2, userInfo: [NSLocalizedDescriptionKey: "PNG encode failed"])
    }
    return data as Data
}

func writePNG(_ image: CGImage, to url: URL) throws {
    try pngData(for: image).write(to: url, options: .atomic)
}

/// Writes an `.icns` directly: the container is a list of typed chunks — 4-byte type,
/// 4-byte big-endian length (header included), then the payload, and a PNG is a valid
/// payload. Doing it here keeps the generator free of `iconutil`, which rejects even a
/// minimal valid iconset in some environments.
func writeICNS(entries: [(type: String, image: CGImage)], to url: URL) throws {
    var chunks = Data()
    for entry in entries {
        let payload = try pngData(for: entry.image)
        var header = Data(entry.type.utf8)
        var length = UInt32(payload.count + 8).bigEndian
        withUnsafeBytes(of: &length) { header.append(contentsOf: $0) }
        chunks.append(header)
        chunks.append(payload)
    }

    var file = Data("icns".utf8)
    var total = UInt32(chunks.count + 8).bigEndian
    withUnsafeBytes(of: &total) { file.append(contentsOf: $0) }
    file.append(chunks)
    try file.write(to: url, options: .atomic)
}

// MARK: - Run

let fileManager = FileManager.default
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--preview" {
    let folder = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
    for palette in IconPalette.allCases {
        for size in [16, 32, 64, 512] {
            if let image = renderIcon(pixels: size, style: .macOS, palette: palette) {
                try writePNG(image, to: folder.appendingPathComponent("\(palette.rawValue)-\(size).png"))
            }
        }
    }
    exit(0)
}

let root = URL(fileURLWithPath: fileManager.currentDirectoryPath)
let iconsetURL = root.appendingPathComponent("Resources/AppIcon.iconset", isDirectory: true)
let icnsURL = root.appendingPathComponent("Resources/AppIcon.icns")
let iosIconSetURL = root.appendingPathComponent(
    "Platforms/iOS/Assets.xcassets/AppIcon.appiconset",
    isDirectory: true
)

for directory in [iconsetURL, iosIconSetURL] {
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
}

// Render every pixel size once and reuse it for both platforms' outputs.
let renderedSizes = [16, 32, 64, 128, 256, 512, 1024]
var rendered: [Int: CGImage] = [:]
for pixels in renderedSizes {
    guard let image = renderIcon(pixels: pixels, style: .macOS) else {
        throw NSError(
            domain: "IconGen",
            code: 3,
            userInfo: [NSLocalizedDescriptionKey: "render failed at \(pixels) px"]
        )
    }
    rendered[pixels] = image
}

/// `.iconset` is the standard interchange format (and what designers expect); it is also
/// the easiest thing to inspect at a glance.
let iconsetEntries: [(points: Int, scale: Int)] = [
    (16, 1), (16, 2),
    (32, 1), (32, 2),
    (128, 1), (128, 2),
    (256, 1), (256, 2),
    (512, 1), (512, 2),
]

for entry in iconsetEntries {
    guard let image = rendered[entry.points * entry.scale] else { continue }
    let suffix = entry.scale == 2 ? "@2x" : ""
    try writePNG(image, to: iconsetURL.appendingPathComponent("icon_\(entry.points)x\(entry.points)\(suffix).png"))
}

// Type codes are the modern PNG-based ones: icp4/5/6 are the small sizes, ic07…ic10 the
// large ones, and ic11…ic14 the @2x variants macOS also looks for.
let icnsEntries: [(type: String, pixels: Int)] = [
    ("icp4", 16), ("icp5", 32), ("icp6", 64),
    ("ic07", 128), ("ic08", 256), ("ic09", 512), ("ic10", 1024),
    ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512),
]
let icnsImages: [(type: String, image: CGImage)] = icnsEntries.compactMap { entry in
    guard let image = rendered[entry.pixels] else { return nil }
    return (entry.type, image)
}
try writeICNS(entries: icnsImages, to: icnsURL)

guard let iOSImage = renderIcon(pixels: 1024, style: .iOS) else {
    throw NSError(domain: "IconGen", code: 4, userInfo: [NSLocalizedDescriptionKey: "iOS render failed"])
}
try writePNG(iOSImage, to: iosIconSetURL.appendingPathComponent("AppIcon-1024.png"))

let contents = """
{
  "images" : [
    {
      "filename" : "AppIcon-1024.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
try contents.write(
    to: iosIconSetURL.appendingPathComponent("Contents.json"),
    atomically: true,
    encoding: .utf8
)

print("Wrote \(icnsURL.path)")
print("Wrote \(iosIconSetURL.path)")
