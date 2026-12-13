#!/usr/bin/env swift
//
// Renders nothing: it loads the generated icons and checks the geometry came out the way
// the generator intends, including the contrast of the guitar at small sizes.
//
//   swift Scripts/verify-app-icon.swift

import CoreGraphics
import Foundation
import ImageIO

struct Pixel {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
    var alpha: UInt8
}

func loadImage(_ path: String) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else {
        return nil
    }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

struct Bitmap {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init?(_ image: CGImage) {
        let pixelWidth = image.width
        let pixelHeight = image.height
        let pointer = UnsafeMutablePointer<UInt8>.allocate(capacity: pixelWidth * pixelHeight * 4)
        defer { pointer.deallocate() }

        guard let context = CGContext(
            data: pointer,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: pixelWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        width = pixelWidth
        height = pixelHeight
        bytes = Array(UnsafeBufferPointer(start: pointer, count: pixelWidth * pixelHeight * 4))
    }

    /// `yUp` matches the coordinate system the icon was drawn in.
    func pixel(x: Int, yUp: Int) -> Pixel {
        let row = height - 1 - yUp
        let offset = (row * width + x) * 4
        return Pixel(
            red: bytes[offset],
            green: bytes[offset + 1],
            blue: bytes[offset + 2],
            alpha: bytes[offset + 3]
        )
    }

    var corners: [Pixel] {
        [pixel(x: 0, yUp: 0), pixel(x: width - 1, yUp: 0),
         pixel(x: 0, yUp: height - 1), pixel(x: width - 1, yUp: height - 1)]
    }

    func points(where matches: (Pixel) -> Bool) -> [(x: Int, y: Int)] {
        var points: [(x: Int, y: Int)] = []
        for y in 0..<height {
            for x in 0..<width {
                if matches(pixel(x: x, yUp: y)) {
                    points.append((x, y))
                }
            }
        }
        return points
    }
}

var failures: [String] = []

func expect(_ condition: Bool, _ message: String) {
    if condition {
        print("✓ \(message)")
    } else {
        print("✗ \(message)")
        failures.append(message)
    }
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

func verifyMark(_ bitmap: Bitmap, name: String) {
    let points = bitmap.points { $0.alpha >= 230 && max($0.red, $0.green, $0.blue) < 175 }
    let signal = bitmap.points {
        $0.alpha >= 230 && Int($0.green) - Int($0.red) > 20 && Int($0.green) - Int($0.blue) > 8
    }
    let signalWidth = (signal.map(\.x).max() ?? 0) - (signal.map(\.x).min() ?? 0)
    let signalHeight = (signal.map(\.y).max() ?? 0) - (signal.map(\.y).min() ?? 0)
    expect(signalWidth >= bitmap.width / 4 && signalHeight >= bitmap.height / 10
           && (signal.map(\.x).min() ?? 0) >= bitmap.width / 2 - 1,
           "\(name) keeps a distinct green waveform to the right")
    let columns = Set(signal.map(\.x))
    let barCount = columns.filter { !columns.contains($0 - 1) }.count
    let expectedBars = bitmap.width <= 16 ? 3 : bitmap.width <= 32 ? 5 : 7
    expect(barCount == expectedBars, "\(name) keeps \(expectedBars) separate audio bars")
    let light = bitmap.pixel(x: bitmap.width / 4, yUp: bitmap.height * 3 / 4)
    expect(light.alpha == 255 && light.red > 235 && light.green > 235 && light.blue > 235,
           "\(name) has a white tile")
    expect(points.count > bitmap.width * bitmap.height / 45,
           "\(name) retains enough dark silhouette")
    guard let left = points.map(\.x).min(), let right = points.map(\.x).max(),
          let bottom = points.map(\.y).min(), let top = points.map(\.y).max() else { return }
    expect(right - left >= bitmap.width * 2 / 5 && top - bottom >= bitmap.height / 2,
           "\(name) keeps a legible guitar silhouette")
    let upper = points.filter { $0.y > (top + bottom) / 2 }
    let lower = points.filter { $0.y <= (top + bottom) / 2 }
    if !upper.isEmpty, !lower.isEmpty {
        let mean: ([(x: Int, y: Int)]) -> Double = { Double($0.map(\.x).reduce(0, +)) / Double($0.count) }
        expect(mean(upper) > mean(lower) + Double(bitmap.width) / 10,
               "\(name) keeps the neck angled up and right")
    }
}

for (file, size) in [("16x16", 16), ("32x32", 32), ("512x512@2x", 1024)] {
    let path = root.appendingPathComponent("Resources/AppIcon.iconset/icon_\(file).png").path
    guard let image = loadImage(path), let bitmap = Bitmap(image),
          bitmap.width == size, bitmap.height == size else {
        expect(false, "macOS icon \(file) has the requested dimensions")
        continue
    }
    expect(bitmap.corners.allSatisfy { $0.alpha < 16 }, "macOS \(size) px corners contain at most the soft shadow")
    verifyMark(bitmap, name: "macOS \(size) px")
}

let iOSPath = root.appendingPathComponent("Platforms/iOS/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png").path
guard let iOSImage = loadImage(iOSPath), let iOS = Bitmap(iOSImage),
      iOS.width == 1024, iOS.height == 1024 else {
    print("✗ could not load the 1024 px iOS icon")
    exit(1)
}
expect([CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(iOSImage.alphaInfo)
       && iOS.corners.allSatisfy { $0.alpha == 255 && $0.red > 235 },
       "iOS icon has an opaque white background with no alpha channel")
verifyMark(iOS, name: "iOS 1024 px")

// MARK: - ICNS container

let icnsURL = root.appendingPathComponent("Resources/AppIcon.icns")
guard let data = try? Data(contentsOf: icnsURL), data.count > 1024 else {
    print("✗ could not read AppIcon.icns")
    exit(1)
}
print("\nICNS container")
expect(Array(data.prefix(4)) == Array("icns".utf8), "file starts with the 'icns' magic")
let declared = data.prefix(8).suffix(4).reduce(0) { ($0 << 8) | Int($1) }
expect(declared == data.count, "declared length \(declared) matches file length \(data.count)")

var offset = 8
var chunkTypes = Set<String>()
let expectedSizes = ["icp4": 16, "icp5": 32, "icp6": 64, "ic07": 128, "ic08": 256,
                     "ic09": 512, "ic10": 1024, "ic11": 32, "ic12": 64, "ic13": 256, "ic14": 512]
while offset + 8 <= data.count {
    let type = String(decoding: data[offset..<(offset + 4)], as: UTF8.self)
    let length = data[(offset + 4)..<(offset + 8)].reduce(0) { ($0 << 8) | Int($1) }
    guard length >= 8, offset + length <= data.count else { break }
    chunkTypes.insert(type)
    let png = data.subdata(in: (offset + 8)..<(offset + length))
    let source = CGImageSourceCreateWithData(png as CFData, nil)
    let image = source.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    expect(image?.width == expectedSizes[type] && image?.height == expectedSizes[type],
           "ICNS \(type) contains the expected PNG dimensions")
    offset += length
}
expect(offset == data.count && chunkTypes == Set(expectedSizes.keys),
       "ICNS includes the complete standard and Retina icon set")

print("")
if failures.isEmpty {
    print("All icon checks passed.")
    exit(0)
}
print("\(failures.count) icon checks failed.")
exit(1)
