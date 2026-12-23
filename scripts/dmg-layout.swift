// Lays out the disk image scripts/package.sh makes: Pesto on the left, Applications on the right, an arrow between them.
//   swift scripts/dmg-layout.swift /Volumes/Pesto
// Finder keeps a window's look in the folder's .DS_Store. This writes that file itself, because asking Finder to do it
// needs a permission prompt and a screen, which a build machine may not have.
import AppKit

let volume = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let size = NSSize(width: 640, height: 400), icon = 128, row = 190, columns = (app: 170, folder: 470)

// MARK: The background, in both densities

func bitmap(_ scale: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor(white: 0.96, alpha: 1).setFill()
    NSRect(origin: .zero, size: size).fill()
    let y = size.height - CGFloat(row), middle = CGFloat(columns.app + columns.folder) / 2
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: middle - 26, y: y))
    arrow.line(to: NSPoint(x: middle + 26, y: y))
    arrow.move(to: NSPoint(x: middle + 12, y: y + 14))
    arrow.line(to: NSPoint(x: middle + 26, y: y))
    arrow.line(to: NSPoint(x: middle + 12, y: y - 14))
    arrow.lineWidth = 4
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(white: 0.62, alpha: 1).setStroke()
    arrow.stroke()
    return rep
}
let picture = volume.appendingPathComponent(".background.tiff")
try NSBitmapImageRep.representationOfImageReps(in: [bitmap(1), bitmap(2)], using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
    .write(to: picture)

// MARK: The .DS_Store: a B-tree of records in a buddy-allocated file, small enough here for one leaf

func be(_ numbers: Int...) -> Data { Data(numbers.flatMap { n in withUnsafeBytes(of: UInt32(n).bigEndian) { [UInt8]($0) } }) }
func plist(_ d: [String: Any]) throws -> Data { try PropertyListSerialization.data(fromPropertyList: d, format: .binary, options: 0) }
func record(_ file: String, _ key: String, blob: Data) -> Data {
    be(file.utf16.count) + file.data(using: .utf16BigEndian)! + Data("\(key)blob".utf8) + be(blob.count) + blob
}
func place(_ file: String, x: Int) -> Data { record(file, "Iloc", blob: be(x, row, 0xFFFF_FFFF, 0xFFFF_0000)) }

let window: [String: Any] = ["WindowBounds": "{{240, 240}, {\(Int(size.width)), \(Int(size.height) + 28)}}", "ShowSidebar": false, "ContainerShowSidebar": false,
                             "ShowToolbar": false, "ShowStatusBar": false, "ShowPathbar": false, "ShowTabView": false, "PreviewPaneVisibility": false]
let view: [String: Any] = ["viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": Double(icon), "textSize": 13.0, "labelOnBottom": true,
                           "showIconPreview": false, "showItemInfo": false, "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0,
                           "backgroundType": 2, "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0]
// Sorted by file name, then key, as Finder looks them up.
let records = try [record(".", "bwsp", blob: plist(window)), record(".", "icvp", blob: plist(view)),
                   record(".", "pBBk", blob: picture.bookmarkData()),
                   be(1) + ".".data(using: .utf16BigEndian)! + Data("vSrnlong".utf8) + be(1),
                   place("Applications", x: columns.folder), place("Pesto.app", x: columns.app)]

// Blocks by number: 0 the index, 1 the tree's header, 2 its one leaf. An address is the offset with the size's power of two in it.
let index = (at: 0x800, power: 11), header = (at: 0x20, power: 5), leaf = (at: 0x2000, power: 13)
let leafData = be(0, records.count) + records.reduce(Data(), +)
precondition(leafData.count <= 1 << leaf.power, "the window's settings need more than one leaf")
var indexData = be(3, 0, index.at | index.power, header.at | header.power, leaf.at | leaf.power) + Data(count: 253 * 4)
indexData += be(1) + Data([4]) + Data("DSDB".utf8) + be(1)
// What is free, by power of two: the rest of the first 16 KB, then one block of each size up to the format's 2 GB.
for power in 0..<32 {
    let free = (6...10).contains(power) || power == 12 || (14...30).contains(power)
    indexData += free ? be(1, 1 << power) : be(0)
}
var file = Data(count: 4 + leaf.at + (1 << leaf.power))
func put(_ data: Data, at offset: Int) { file.replaceSubrange(offset..<offset + data.count, with: data) }
put(be(1) + Data("Bud1".utf8) + be(index.at, 1 << index.power, index.at, 0x100C, 0x87, 0x200B, 0), at: 0)
put(be(2, 0, records.count, 1, 0x1000), at: 4 + header.at)
put(indexData, at: 4 + index.at)
put(leafData, at: 4 + leaf.at)
try file.write(to: volume.appendingPathComponent(".DS_Store"))
