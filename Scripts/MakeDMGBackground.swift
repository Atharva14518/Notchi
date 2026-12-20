import AppKit
let size = NSSize(width: 640, height: 520)
let image = NSImage(size: size)
image.lockFocus()
NSColor(calibratedRed: 244/255, green: 242/255, blue: 1, alpha: 1).setFill()
NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
NSColor(calibratedRed: 11/255, green: 11/255, blue: 15/255, alpha: 1).setStroke()
let arrow = NSBezierPath(); arrow.lineWidth = 5; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 282, y: 350)); arrow.line(to: NSPoint(x: 358, y: 350))
arrow.move(to: NSPoint(x: 343, y: 365)); arrow.line(to: NSPoint(x: 358, y: 350)); arrow.line(to: NSPoint(x: 343, y: 335)); arrow.stroke()
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
