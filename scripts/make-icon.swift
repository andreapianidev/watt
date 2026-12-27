// Disegna l'icona dell'app: swift scripts/make-icon.swift <cartella.iconset>
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 1024)
    scale.concat()

    let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                             xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(red: 0.16, green: 0.18, blue: 0.24, alpha: 1),
               ending: NSColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1))!.draw(in: plate, angle: -90)

    func arc(from: CGFloat, to: CGFloat, _ color: NSColor) {
        let path = NSBezierPath()
        path.appendArc(withCenter: NSPoint(x: 512, y: 490), radius: 290,
                       startAngle: from, endAngle: to, clockwise: true)
        path.lineWidth = 58
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }
    arc(from: 220, to: -40, NSColor(white: 1, alpha: 0.14))
    arc(from: 220, to: 50, NSColor(red: 1, green: 0.62, blue: 0.10, alpha: 1))

    let bolt = NSBezierPath()
    bolt.move(to: NSPoint(x: 560, y: 690))
    for (x, y) in [(400, 465), (500, 465), (464, 290), (624, 515), (524, 515)] {
        bolt.line(to: NSPoint(x: x, y: y))
    }
    bolt.close()
    bolt.lineJoinStyle = .round
    bolt.lineWidth = 18
    NSColor.white.setFill(); NSColor.white.setStroke()
    bolt.fill(); bolt.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: folder.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: folder.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
