import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let n = size * scale
    let img = NSImage(size: NSSize(width: n, height: n))
    img.lockFocus()
    let transform = NSAffineTransform()
    transform.scale(by: CGFloat(n) / 1024)
    transform.concat()
    let base = NSBezierPath(
      roundedRect: NSRect(x: 65, y: 65, width: 894, height: 894), xRadius: 211, yRadius: 211)
    NSGradient(
      starting: NSColor(red: 0.04, green: 0.1, blue: 0.22, alpha: 1),
      ending: NSColor(red: 0.08, green: 0.35, blue: 0.50, alpha: 1))!.draw(in: base, angle: 80)
    for (x, y, color) in [(325, 690, NSColor.systemCyan), (699, 690, NSColor.white)] {
      let line = NSBezierPath()
      line.move(to: NSPoint(x: x, y: y))
      line.line(to: NSPoint(x: 1024 - x, y: 319))
      line.lineWidth = 118
      line.lineCapStyle = .round
      color.setStroke()
      line.stroke()
    }
    NSColor.systemMint.setFill()
    NSBezierPath(
      roundedRect: NSRect(x: 411, y: 162, width: 202, height: 40), xRadius: 20, yRadius: 20
    ).fill()
    img.unlockFocus()
    let suffix = scale == 2 ? "@2x" : ""
    let path = folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
    try NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(
      using: .png, properties: [:])!.write(to: path)
  }
}
