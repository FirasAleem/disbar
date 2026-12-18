// Draws the DMG window background: an arrow from Disbar to Applications.
//   swift scripts/dmg_background.swift <out.png> <scale>
import AppKit

let args = CommandLine.arguments
let out = URL(fileURLWithPath: args[1])
let scale = CGFloat(Double(args.count > 2 ? args[2] : "1") ?? 1)
let size = NSSize(width: 540, height: 320)

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

NSColor(white: 0.97, alpha: 1).setFill()
NSRect(origin: .zero, size: size).fill()

// Icons sit at x 140 and 400, y 150 from the top (Finder coordinates); the arrow runs between them.
let y = size.height - 150
// One path, so the stem runs right into the tip and the head's join covers the seam.
let (start, tip, headLength) = (CGFloat(244), CGFloat(296), CGFloat(12))
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: start, y: y))
arrow.line(to: NSPoint(x: tip, y: y))
arrow.move(to: NSPoint(x: tip - headLength, y: y + headLength))
arrow.line(to: NSPoint(x: tip, y: y))
arrow.line(to: NSPoint(x: tip - headLength, y: y - headLength))
arrow.lineWidth = 5
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
NSColor(white: 0.62, alpha: 1).setStroke()
arrow.stroke()

let text = "Drag Disbar to Applications"
let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .medium),
                                            .foregroundColor: NSColor(white: 0.45, alpha: 1)]
let textSize = text.size(withAttributes: attrs)
text.draw(at: NSPoint(x: (size.width - textSize.width) / 2, y: 52), withAttributes: attrs)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: out)
