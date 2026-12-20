import CoreGraphics
import CoreText
import Foundation
import Metal
#if canImport(UIKit)
import UIKit
private typealias PlatformFont = UIFont
#else
import AppKit
private typealias PlatformFont = NSFont
#endif

enum PackClockFace {
    static func draw(_ clock: PackClock, at date: Date, device: MTLDevice) -> MTLTexture? {
        let width = clock.width, height = clock.height
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(red: 0.035, green: 0.029, blue: 0.035, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let scale = CGFloat(height) / 120
        let cell = CGFloat(width) / CGFloat(max(1, clock.zones.count))
        func line(_ text: String, _ column: Int, _ y: CGFloat, _ font: PlatformFont, _ color: CGColor) {
            let attributes = [kCTFontAttributeName: font as CTFont, kCTForegroundColorAttributeName: color] as CFDictionary
            let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes))
            var descent: CGFloat = 0
            let length = CTLineGetTypographicBounds(line, nil, &descent, nil)
            ctx.textPosition = CGPoint(x: (CGFloat(column) + 0.5) * cell - CGFloat(length) / 2, y: y + descent)
            CTLineDraw(line, ctx)
        }
        for (column, identifier) in clock.zones.enumerated() {
            guard let zone = TimeZone(identifier: identifier) else { continue }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            let city = identifier.split(separator: "/").last.map(String.init)?.replacingOccurrences(of: "_", with: " ") ?? ""
            line(city.uppercased(), column, 76 * scale, .systemFont(ofSize: 29 * scale, weight: .medium),
                 CGColor(srgbRed: 0.87, green: 0.86, blue: 0.85, alpha: 1))
            line(String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0), column, 0,
                 .monospacedDigitSystemFont(ofSize: 64 * scale, weight: .medium), CGColor(srgbRed: 1, green: 0.18, blue: 0.09, alpha: 1))
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: width, height: height,
                                                                  mipmapped: false)
        guard let data = ctx.data, let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
        return texture
    }
}
