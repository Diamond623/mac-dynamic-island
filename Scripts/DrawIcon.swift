import AppKit

guard CommandLine.arguments.count == 2 else { exit(2) }
let canvas = CGRect(x: 0, y: 0, width: 1024, height: 1024)
let image = NSImage(size: canvas.size, flipped: false) { _ in
    let shape = NSBezierPath(roundedRect: canvas.insetBy(dx: 66, dy: 66), xRadius: 200, yRadius: 200)
    let navy = NSColor(srgbRed: 0.04, green: 0.083, blue: 0.145, alpha: 1)
    let indigo = NSColor(srgbRed: 0.13, green: 0.16, blue: 0.33, alpha: 1)
    NSGradient(starting: navy, ending: indigo)?.draw(in: shape, angle: 55)
    NSColor.white.withAlphaComponent(0.18).setStroke()
    shape.lineWidth = 5
    shape.stroke()

    let frame = NSBezierPath(roundedRect: CGRect(x: 226, y: 302, width: 572, height: 420),
                             xRadius: 93, yRadius: 93)
    NSColor(srgbRed: 0.026, green: 0.042, blue: 0.092, alpha: 1).setFill()
    frame.fill()
    NSColor(srgbRed: 0.39, green: 0.78, blue: 0.96, alpha: 0.43).setStroke()
    frame.lineWidth = 6
    frame.stroke()

    let heights: [CGFloat] = [93, 162, 255, 198, 112]
    for (index, height) in heights.enumerated() {
        let bar = NSBezierPath(roundedRect: CGRect(x: 326 + CGFloat(index) * 78,
                                                  y: 512 - height / 2, width: 47, height: height),
                               xRadius: 23.5, yRadius: 23.5)
        let mint = NSColor(srgbRed: 0.47, green: 0.98, blue: 0.81, alpha: 1)
        let blue = NSColor(srgbRed: 0.36, green: 0.61, blue: 1, alpha: 1)
        NSGradient(starting: blue, ending: mint)?.draw(in: bar, angle: 90)
    }
    return true
}
guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
