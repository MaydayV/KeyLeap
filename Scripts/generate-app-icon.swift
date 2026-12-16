#!/usr/bin/env swift

import AppKit
import Foundation

let rootURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resourcesURL = rootURL.appendingPathComponent("Resources", isDirectory: true)
let svgURL = resourcesURL.appendingPathComponent("AppIconSource.svg")
let sourceURL = resourcesURL.appendingPathComponent("AppIconSource.png")
let iconsetURL = resourcesURL.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let outputURL = resourcesURL.appendingPathComponent("AppIcon.icns")

let iconEntries: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func run(_ executable: String, arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    try process.run()
    process.waitUntilExit()

    if process.terminationStatus != 0 {
        throw NSError(
            domain: "KeyLeapIcon",
            code: Int(process.terminationStatus),
            userInfo: [NSLocalizedDescriptionKey: "\(process.executableURL!.lastPathComponent) failed"]
        )
    }
}

func rasterizePNG(from image: NSImage, pixels: Int) throws -> Data {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "KeyLeapIcon", code: 1, userInfo: [NSLocalizedDescriptionKey: "bitmap allocation failed"])
    }
    rep.size = NSSize(width: pixels, height: pixels)

    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
        NSGraphicsContext.restoreGraphicsState()
        throw NSError(domain: "KeyLeapIcon", code: 2, userInfo: [NSLocalizedDescriptionKey: "graphics context failed"])
    }
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    image.draw(
        in: NSRect(x: 0, y: 0, width: pixels, height: pixels),
        from: .zero,
        operation: .copy,
        fraction: 1.0
    )
    ctx.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "KeyLeapIcon", code: 3, userInfo: [NSLocalizedDescriptionKey: "png encoding failed"])
    }
    return data
}

let fm = FileManager.default
let forceRegenerate = CommandLine.arguments.contains("--force")
let scriptURL = URL(fileURLWithPath: #filePath)
let inputDates = [svgURL, sourceURL, scriptURL].compactMap {
    (try? fm.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date
}
if !forceRegenerate,
   let outAttr = try? fm.attributesOfItem(atPath: outputURL.path),
   let outSize = outAttr[.size] as? NSNumber, outSize.intValue > 0,
   let outDate = outAttr[.modificationDate] as? Date,
   inputDates.allSatisfy({ outDate >= $0 })
{
    print(outputURL.path)
    exit(0)
}

if fm.fileExists(atPath: iconsetURL.path) {
    try fm.removeItem(at: iconsetURL)
}
try fm.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let rsvgPath = [
    "/opt/homebrew/bin/rsvg-convert",
    "/usr/local/bin/rsvg-convert",
    "/usr/bin/rsvg-convert"
].first { fm.isExecutableFile(atPath: $0) }
let useSVG = (rsvgPath != nil) && fm.fileExists(atPath: svgURL.path)

var fallbackImage: NSImage?
if !useSVG {
    guard let loaded = NSImage(contentsOf: sourceURL) else {
        throw NSError(domain: "KeyLeapIcon", code: 4, userInfo: [NSLocalizedDescriptionKey: "missing \(sourceURL.path)"])
    }
    fallbackImage = loaded
}

var pngByPixels: [Int: Data] = [:]
for pixels in Set(iconEntries.map(\.pixels)).sorted() {
    if let rsvgPath, useSVG {
        let tempURL = iconsetURL.appendingPathComponent(".tmp_\(pixels).png")
        defer { try? fm.removeItem(at: tempURL) }
        try run(rsvgPath, arguments: ["-w", "\(pixels)", "-h", "\(pixels)", svgURL.path, "-o", tempURL.path])
        pngByPixels[pixels] = try Data(contentsOf: tempURL)
    } else if let fallbackImage {
        pngByPixels[pixels] = try rasterizePNG(from: fallbackImage, pixels: pixels)
    }
}

for entry in iconEntries {
    guard let data = pngByPixels[entry.pixels] else { continue }
    try data.write(to: iconsetURL.appendingPathComponent(entry.name), options: .atomic)
}

if fm.fileExists(atPath: outputURL.path) {
    try fm.removeItem(at: outputURL)
}
try run("/usr/bin/iconutil", arguments: ["-c", "icns", iconsetURL.path, "-o", outputURL.path])

print(outputURL.path)
