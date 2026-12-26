import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let cellWidth = 192, cellHeight = 256
let c = CGContext(data: nil, width: 8 * cellWidth, height: 3 * cellHeight, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
c.translateBy(x: 0, y: CGFloat(c.height))
c.scaleBy(x: 1, y: -1)

func rgb(_ n: Int) -> CGColor {
    CGColor(red: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
}

func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Int) {
    c.setFillColor(rgb(color))
    c.fill(CGRect(x: x, y: y, width: w, height: h))
}

func disc(_ x: Double, _ y: Double, _ r: Double, _ color: Int) {
    c.setFillColor(rgb(color))
    c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

func polygon(_ points: [Double], _ color: Int) {
    c.setFillColor(rgb(color))
    c.beginPath()
    for i in stride(from: 0, to: points.count, by: 2) {
        let p = CGPoint(x: points[i], y: points[i + 1])
        if i == 0 { c.move(to: p) } else { c.addLine(to: p) }
    }
    c.closePath()
    c.fillPath()
}

func text(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ width: Double, _ color: Int, _ font: String = "HiraginoSans-W8") {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(font as CFString, size, nil),
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): rgb(color)]))
    let w = CTLineGetTypographicBounds(line, nil, nil, nil)
    c.saveGState()
    c.translateBy(x: x, y: y)
    c.scaleBy(x: min(1, width / w), y: -1)
    c.textMatrix = .identity
    c.textPosition = CGPoint(x: -w / 2, y: 0)
    CTLineDraw(line, c)
    c.restoreGState()
}

func turn(_ x: Double, _ y: Double, _ angle: Double, draw: () -> Void) {
    c.saveGState()
    c.translateBy(x: x, y: y)
    c.rotate(by: angle)
    draw()
    c.restoreGState()
}

let papers = [
    [0x143652, 0x1b8998, 0xa6e9df, 0xff6541, 0xfff8e6], [0x261e42, 0x703f96, 0xf988af, 0xffcb58, 0xfff2e7],
    [0x1c2730, 0x16636b, 0xf4e3ba, 0xe33332, 0xfffbef], [0x24325b, 0x457edf, 0xa1ebff, 0xf25171, 0xfffef5],
    [0x171835, 0x5624ae, 0x82fff0, 0xfd45bd, 0xf8f1fd], [0x321f2e, 0xb52a54, 0xf6aac7, 0xff6651, 0xfff5e7],
    [0x1f2246, 0x315eaa, 0xffb19c, 0xfdecac, 0xfef9ef], [0x132f46, 0x227a6e, 0xffbe5d, 0xe84330, 0xffffe9]
]
let titles = [
    ["遠い海の音", "夜明けの街", "各駅停車", "夏の航跡", "電子遊泳", "花日和", "流星群", "創作ノート"],
    ["波のあいだ", "東の空", "東京散歩", "雲の旅", "極彩音楽", "桜色の手紙", "星の標本", "一日一画"],
    ["海辺の休日", "日暮れの頃", "旅の途中", "青空飛行", "周波数", "春の庭", "月を見た日", "短編漫画集"]
]
let series = ["TIDAL", "CITY LIGHTS", "LOCAL TRAIN", "AIR MAIL", "STEREO", "BLOSSOM", "ORBIT", "SKETCH"]

func printCell(_ i: Int, _ j: Int) {
    c.saveGState()
    defer { c.restoreGState() }
    c.translateBy(x: CGFloat(i * cellWidth), y: CGFloat(j * cellHeight))
    c.clip(to: CGRect(x: 0, y: 0, width: cellWidth, height: cellHeight))
    let palette = papers[(i + j * 3) % 8]
    let ink = palette[0], shade = palette[1], pale = palette[2], pop = palette[3], paper = palette[4]
    let v = Double(j), number = String(format: "%02d", j * 8 + i + 1)
    func rand(_ k: Int) -> Double {
        let value = sin(Double(k * 17 + i * 87 + j * 353)) * 3513
        return value - floor(value)
    }
    rect(0, 0, 192, 256, pale)
    switch i {
    case 0:
        disc(129 - v * 34, 87, 41, pop)
        for k in 0..<8 {
            let x = rand(k) * 158, y = 42 + rand(k + 9) * 58
            rect(x, y, 17 + rand(k + 17) * 39, 3, paper)
        }
        polygon([-20, 140, 68, 76, 109, 112, 148, 98, 210, 143], shade)
        polygon([40, 96, 68, 76, 92, 97, 68, 87, 61, 94, 57, 90], paper)
        rect(0, 128, 192, 69, ink)
        for k in 0..<56 {
            rect(rand(k) * 192, 130 + rand(k + 65) * 64, 3 + rand(k + 91) * 37, 1.5, k % 4 == 0 ? pale : shade)
        }
        polygon([95, 150, 95, 95, 65, 150], paper)
        polygon([99, 150, 99, 103, 117, 150], pop)
        polygon([58, 154, 124, 154, 115, 162, 68, 162], paper)
    case 1:
        rect(0, 0, 192, 192, shade)
        disc(92 + 25 * v, 98, 62, pop)
        for i in 0..<2 {
            let step = i == 0 ? 12.0 : 21.0
            for b in 0..<18 {
                let x = Double(b) * step - 7, y = 61 + Double(i) * 39 + rand(30 * i + b) * 64
                rect(x, y, step - 1, 160, i == 0 ? pale : ink)
                if b % 3 == 0 { rect(x + 6, y - 19, 1, 19, ink) }
                for k in 0..<8 where rand(b * 21 + k) < 0.7 {
                    rect(x + 4, y + 4 + Double(k) * 11, step - 9, 3, i == 1 ? pop : shade)
                }
            }
        }
        polygon([36, 192, 78, 68, 113, 192, 105, 192, 78, 121, 45, 192], paper)
        rect(76, 25, 4, 77, paper)
        rect(64, 86, 28, 10, paper)
        rect(54, 136, 48, 7, paper)
    case 2:
        for k in 0..<9 {
            let x = Double(k) * 27 - 9, y = 61 + rand(k) * 42
            rect(x, y, 22, 92, shade)
            for row in 0..<7 { rect(x + 4, y + 5 + Double(row * 8), 13, 4, paper) }
        }
        for x in [14.0, 173.0] { rect(x, 30, 4, 156, ink) }
        for y in [42.0, 58.0] { rect(0, y, 192, 2, ink) }
        polygon([0, 170, 192, 170, 192, 200, 0, 200], ink)
        polygon([41, 174, 41, 76, 50, 68, 142, 68, 151, 76, 151, 174], paper)
        rect(46, 76, 100, 63, ink)
        rect(41, 143, 110, 21, pop)
        for x in [51.0, 111.0] {
            rect(x, 91, 30, 37, shade)
            rect(x, 146, 30, 9, paper)
        }
        rect(86, 91, 20, 47, pale)
        rect(89, 96, 14, 28, shade)
        text("東京", 96, 87, 10, 34, paper)
        for x in [51.0, 121.0] { rect(x, 174, 20, 9, ink) }
    case 3:
        rect(0, 0, 192, 205, shade)
        for k in 0..<22 { disc(rand(k) * 213, 174 + rand(k + 27) * 29, 19 + rand(k + 31) * 29, pale) }
        for k in 0..<15 { disc(rand(k) * 210, 188 + rand(k + 41) * 30, 18 + rand(k + 59) * 25, paper) }
        disc(134 - v * 37, 69, 27, pop)
        turn(92, 114, -0.28 - v * 0.1) {
            polygon([-79, -50, 89, 0, -76, 60, -36, 3], paper)
            polygon([-76, 60, 89, 0, -36, 3], pale)
            polygon([-36, 3, 89, 0, -29, 17, -19, 40], ink)
        }
    case 4:
        rect(0, 0, 192, 202, ink)
        for k in 0..<24 {
            let h = rand(k) * 119 + 9
            rect(Double(k * 9), 114 - h / 2, 5, h, k % 2 == 0 ? shade : pop)
        }
        disc(96, 113, 71, paper)
        disc(96, 113, 68, ink)
        for k in 0..<10 {
            let r = Double(65 - k * 3)
            disc(96, 113, r, shade)
            disc(96, 113, r - 1, ink)
        }
        disc(96, 113, 33, pale)
        disc(96, 113, 6, ink)
        turn(96, 112, -0.21) {
            rect(-88, -18, 176, 36, pop)
            text("SOUND", 0, 12, 36, 163, ink, "HelveticaNeue-CondensedBlack")
        }
    case 5:
        disc(112, 106, 70, paper)
        for k in 0..<18 {
            let r = 6 + rand(k + 5) * 19
            turn(34 + rand(k) * 138, 36 + rand(k + 100) * 148, rand(k + 79) * 6) {
                let color = [paper, pop, shade][k % 3]
                for n in 0..<5 {
                    let a = Double(n) * .pi * 0.4
                    disc(cos(a) * r * 0.65, sin(a) * r * 0.65, r * 0.48, color)
                }
                disc(0, 0, r * 0.19, ink)
            }
        }
        rect(23, 48, 40, 126, paper)
        text("春", 43, 89, 34, 37, ink, "HiraMinProN-W6")
        text("の", 43, 122, 23, 37, shade)
        text("号", 43, 161, 34, 37, ink, "HiraMinProN-W6")
    case 6:
        rect(0, 0, 192, 202, ink)
        for k in 0..<110 {
            disc(rand(k) * 192, 10 + rand(k + 129) * 177, 0.4 + rand(k + 21) * 1.15, paper)
        }
        disc(100, 108, 54, pop)
        disc(89, 102, 45, pale)
        for k in 0..<6 { disc(81 + rand(k) * 40, 70 + rand(k + 9) * 63, 1 + rand(k + 5) * 7, pop) }
        turn(100, 108, -0.44) {
            rect(-110, 4, 231, 9, shade)
            rect(-90, 14, 202, 3, paper)
            disc(72, -34, 12, pop)
            disc(-75, -7, 17, paper)
        }
    default:
        rect(12, 34, 168, 152, ink)
        for k in 0..<4 {
            let x = 16.0 + Double(k % 2) * 82, y = 38.0 + Double(k / 2) * 74
            rect(x, y, 78, 70, k == 2 ? pop : paper)
            if k == 1 {
                for m in 0..<6 { rect(x + 7, y + 6 + Double(m) * 10, 60 - Double(m * 3), 3, shade) }
            } else {
                for n in 0..<14 {
                    let a = Double(n) * .pi / 7
                    let cx = x + 39, cy = y + 35
                    polygon([cx, cy, cx + 35 * cos(a), cy + 33 * sin(a), cx + 34 * cos(a + 0.16), cy + 32 * sin(a + 0.16)], ink)
                }
                disc(x + 39, y + 35, 23, k == 2 ? paper : pale)
                text(["!", "", "?", "✦"][k], x + 39, y + 48, 34, 32, ink)
            }
        }
    }
    rect(0, 0, 192, 25, ink)
    text(series[i], 76, 18, 16, 130, paper, "HelveticaNeue-CondensedBlack")
    rect(152, 0, 40, 25, pop)
    text(number, 172, 18, 16, 33, pop == 0xfdecac || pop == 0xffcb58 ? ink : paper)
    rect(0, 191, 192, 65, paper)
    text(titles[j][i], 96, 229, 30, 172, ink)
    rect(10, 238, 172, 2, pop)
    text("ORIGINAL WORKS     •     VOL. " + number, 96, 250, 8, 171, shade)
}

for j in 0...2 { for i in 0...7 { printCell(i, j) } }
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, c.makeImage()!, nil)
precondition(CGImageDestinationFinalize(out))
