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

func guitarOutline() -> CGPath {
    let guitar = CGMutablePath()
    guitar.move(to: CGPoint(x: -21, y: 226))
    // Broad upper shoulder, inward waist and rounded lower bout.
    guitar.addCurve(to: CGPoint(x: -97, y: 190),
                    control1: CGPoint(x: -64, y: 250), control2: CGPoint(x: -99, y: 222))
    guitar.addCurve(to: CGPoint(x: -81, y: 137),
                    control1: CGPoint(x: -96, y: 170), control2: CGPoint(x: -72, y: 154))
    guitar.addCurve(to: CGPoint(x: -110, y: 42),
                    control1: CGPoint(x: -93, y: 114), control2: CGPoint(x: -128, y: 91))
    guitar.addCurve(to: CGPoint(x: 6, y: -18),
                    control1: CGPoint(x: -98, y: 0), control2: CGPoint(x: -50, y: -18))
    guitar.addCurve(to: CGPoint(x: 118, y: 57),
                    control1: CGPoint(x: 64, y: -18), control2: CGPoint(x: 110, y: 8))
    guitar.addCurve(to: CGPoint(x: 75, y: 144),
                    control1: CGPoint(x: 126, y: 105), control2: CGPoint(x: 99, y: 128))
    // One cutaway on the treble side, then the neck and three-per-side headstock.
    guitar.addCurve(to: CGPoint(x: 67, y: 192),
                    control1: CGPoint(x: 57, y: 156), control2: CGPoint(x: 55, y: 174))
    guitar.addCurve(to: CGPoint(x: 63, y: 229),
                    control1: CGPoint(x: 79, y: 209), control2: CGPoint(x: 78, y: 224))
    guitar.addCurve(to: CGPoint(x: 21, y: 210),
                    control1: CGPoint(x: 46, y: 236), control2: CGPoint(x: 47, y: 204))
    guitar.addLine(to: CGPoint(x: 18, y: 368))
    guitar.addQuadCurve(to: CGPoint(x: 34, y: 431), control: CGPoint(x: 31, y: 392))
    guitar.addQuadCurve(to: CGPoint(x: 0, y: 450), control: CGPoint(x: 16, y: 456))
    guitar.addQuadCurve(to: CGPoint(x: -34, y: 431), control: CGPoint(x: -16, y: 456))
    guitar.addQuadCurve(to: CGPoint(x: -18, y: 368), control: CGPoint(x: -31, y: 392))
    guitar.closeSubpath()
    return guitar
}

func drawGuitar(in context: CGContext, palette: IconPalette, pixels: Int) {
    context.saveGState()
    context.translateBy(x: 541, y: 534)
    context.rotate(by: -.pi / 5.1)
    context.scaleBy(x: 1.55, y: 1.55)
    context.translateBy(x: 0, y: -222)
    context.setStrokeColor(palette.foreground)
    context.setFillColor(palette.foreground)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(pixels <= 32 ? 21 : 16)
    context.addPath(guitarOutline())
    context.strokePath()

    // Pickups and bridge provide the main interior landmarks at Dock sizes.
    if pixels >= 32 {
        context.setLineWidth(pixels == 32 ? 12 : 8)
        for y: CGFloat in [140, 178] {
            let pickup = CGRect(x: -35, y: y - 9, width: 70, height: 18)
            context.addPath(CGPath(roundedRect: pickup, cornerWidth: 4, cornerHeight: 4, transform: nil))
            context.strokePath()
        }
        context.move(to: CGPoint(x: -27, y: 103))
        context.addLine(to: CGPoint(x: 27, y: 103))
        context.strokePath()
    }

    if pixels >= 64 {
        context.setLineWidth(7)
        context.move(to: CGPoint(x: -23, y: 80))
        context.addLine(to: CGPoint(x: 23, y: 80))
        for y: CGFloat in [255, 287, 321, 352] {
            context.move(to: CGPoint(x: -13, y: y))
            context.addLine(to: CGPoint(x: 13, y: y))
        }
        for side: CGFloat in [-1, 1] {
            for y: CGFloat in [389, 407, 425] {
                context.move(to: CGPoint(x: side * 28, y: y))
                context.addLine(to: CGPoint(x: side * 42, y: y))
            }
        }
        context.strokePath()
        for centre in [CGPoint(x: 66, y: 76), CGPoint(x: 56, y: 50)] {
            context.fillEllipse(in: CGRect(x: centre.x - 5, y: centre.y - 5, width: 10, height: 10))
        }
    }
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
