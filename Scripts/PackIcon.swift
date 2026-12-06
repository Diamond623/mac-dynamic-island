import Foundation

guard CommandLine.arguments.count == 3 else { exit(2) }
let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
let entries = [
    ("icp4", "icon_16x16.png"), ("icp5", "icon_32x32.png"),
    ("icp6", "icon_32x32@2x.png"), ("ic07", "icon_128x128.png"),
    ("ic08", "icon_256x256.png"), ("ic09", "icon_512x512.png"),
    ("ic10", "icon_512x512@2x.png"),
]
func length(_ number: Int) -> Data {
    var bigEndian = UInt32(number).bigEndian
    return withUnsafeBytes(of: &bigEndian) { Data($0) }
}
var payload = Data()
for (tag, filename) in entries {
    let png = try Data(contentsOf: source.appendingPathComponent(filename))
    payload.append(Data(tag.utf8))
    payload.append(length(8 + png.count))
    payload.append(png)
}
var icon = Data("icns".utf8)
icon.append(length(8 + payload.count))
icon.append(payload)
try icon.write(to: destination)
