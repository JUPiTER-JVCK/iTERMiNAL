// Tiles captures into one labelled picture, for review and for before/after pairs.
//   swift ui-qa/sheet.swift <out.png> <columns> <scale> <png>...
import AppKit

let args = CommandLine.arguments
guard args.count > 4, let columns = Int(args[2]), let scale = Double(args[3]) else {
    print("usage: sheet.swift <out.png> <columns> <scale> <png>..."); exit(2)
}
let gap = 16.0, title = 18.0
struct Tile { let name: String; let image: NSImage; let size: NSSize }
let tiles: [Tile] = args[4...].compactMap { path in
    guard let image = NSImage(contentsOfFile: path), let rep = image.representations.first else {
        print("unreadable: \(path)"); return nil
    }
    let url = URL(fileURLWithPath: path)
    let side = path.contains("/baseline/") ? "before  " : path.contains("/after/") ? "after  " : ""
    return Tile(name: side + url.deletingPathExtension().lastPathComponent, image: image,
                size: NSSize(width: Double(rep.pixelsWide) / 2 * scale, height: Double(rep.pixelsHigh) / 2 * scale))
}
let rows = stride(from: 0, to: tiles.count, by: columns).map { Array(tiles[$0..<min($0 + columns, tiles.count)]) }
let width = rows.map { $0.reduce(gap) { $0 + max($1.size.width, 150) + gap } }.max() ?? 0
let height = rows.reduce(gap) { $0 + ($1.map(\.size.height).max() ?? 0) + title + gap }
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high
NSColor(white: 0.55, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()
var top = height - gap
for row in rows {
    var x = gap
    for tile in row {
        tile.name.draw(at: NSPoint(x: x, y: top - title + 3),
                       withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.black])
        tile.image.draw(in: NSRect(x: x, y: top - title - tile.size.height, width: tile.size.width, height: tile.size.height))
        x += max(tile.size.width, 150) + gap
    }
    top -= (row.map(\.size.height).max() ?? 0) + title + gap
}
NSGraphicsContext.restoreGraphicsState()
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[1]))
