#!/usr/bin/env swift
// Tequila 앱 아이콘을 코드로 그려 .icns로 만든다 (AppKit/CoreGraphics + macOS iconutil만 사용).
//
//   swift scripts/make-icon.swift assets/AppIcon.icns                          # .icns만
//   swift scripts/make-icon.swift assets/AppIcon.icns assets/AppIcon-1024.png  # 1024 PNG 미리보기도
//
// 디자인: Big Sur 이후 macOS 아이콘 격자(1024 캔버스, 사방 100 여백, 824 연속 곡률 모서리 사각형,
// 모서리 반경 22.37%) 위에 호박색→노을 주황 그라데이션 배경, 금빛 테킬라가 담긴 샷 잔과 라임 휠.
// 크기마다 벡터로 다시 그리므로(축소 리샘플링 없음) 16px에서도 윤곽이 무르지 않다.
import AppKit
import CoreGraphics
import Foundation

// MARK: - 색·도형 도우미

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
               colors: stops.map(\.1) as CFArray,
               locations: stops.map(\.0))!
}

/// Apple 아이콘 모양(연속 곡률 모서리 사각형). 원호 대신 3개 베지어로 곡률이 매끄럽게 이어진다.
/// 계수는 UIBezierPath(roundedRect:cornerRadius:)가 쓰는 연속 모서리 경로와 같다.
func squircle(_ rect: CGRect, radius r: CGFloat) -> CGPath {
    let path = CGMutablePath()
    // 모서리 꼭짓점, 들어오는 변 방향, 나가는 변 방향 (시계 반대 방향, y 위쪽 좌표계)
    let corners: [(CGPoint, CGVector, CGVector)] = [
        (CGPoint(x: rect.maxX, y: rect.minY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)),
        (CGPoint(x: rect.maxX, y: rect.maxY), CGVector(dx: 0, dy: 1), CGVector(dx: -1, dy: 0)),
        (CGPoint(x: rect.minX, y: rect.maxY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1)),
        (CGPoint(x: rect.minX, y: rect.minY), CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0)),
    ]
    for (i, (c, din, dout)) in corners.enumerated() {
        // u: 들어오는 변을 따라 꼭짓점에서 거슬러 간 거리, v: 나가는 변을 따라 간 거리 (r 단위)
        func p(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            CGPoint(x: c.x - u * r * din.dx + v * r * dout.dx,
                    y: c.y - u * r * din.dy + v * r * dout.dy)
        }
        if i == 0 { path.move(to: p(1.52866483, 0)) } else { path.addLine(to: p(1.52866483, 0)) }
        path.addCurve(to: p(0.66993427, 0.06549600), control1: p(1.08849323, 0), control2: p(0.86840689, 0))
        path.addLine(to: p(0.63149399, 0.07491176))
        path.addCurve(to: p(0.07491176, 0.63149399), control1: p(0.37282392, 0.16906013), control2: p(0.16906013, 0.37282392))
        path.addLine(to: p(0.06549600, 0.66993427))
        path.addCurve(to: p(0, 1.52866483), control1: p(0, 0.86840689), control2: p(0, 1.08849323))
    }
    path.closeSubpath()
    return path
}

/// 아래가 좁은 사다리꼴 (샷 잔 윤곽). 아래 두 모서리만 살짝 둥글린다.
func trapezoid(bottomY: CGFloat, topY: CGFloat, centerX: CGFloat,
               bottomWidth: CGFloat, topWidth: CGFloat, bottomRadius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let bl = CGPoint(x: centerX - bottomWidth / 2, y: bottomY)
    let br = CGPoint(x: centerX + bottomWidth / 2, y: bottomY)
    let tr = CGPoint(x: centerX + topWidth / 2, y: topY)
    let tl = CGPoint(x: centerX - topWidth / 2, y: topY)
    path.move(to: tl)
    path.addArc(tangent1End: bl, tangent2End: br, radius: bottomRadius)
    path.addArc(tangent1End: br, tangent2End: tr, radius: bottomRadius)
    path.addLine(to: tr)
    path.closeSubpath()
    return path
}

// MARK: - 그리기 (좌표는 1024 캔버스 기준, y는 위쪽)

func draw(in ctx: CGContext, scale s: CGFloat) {
    ctx.scaleBy(x: s, y: s)
    // 그림자 오프셋·흐림은 CTM의 영향을 받지 않으므로 직접 축척한다.
    func shadow(_ dy: CGFloat, _ blur: CGFloat, _ color: CGColor) {
        ctx.setShadow(offset: CGSize(width: 0, height: dy * s), blur: blur * s, color: color)
    }

    // 1) 바탕: 연속 곡률 사각형 + 그라데이션
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = squircle(tile, radius: 824 * 0.2237)

    ctx.saveGState()
    shadow(-10, 20, rgb(0x000000, 0.28))
    ctx.addPath(tilePath)
    ctx.setFillColor(rgb(0xF26A2E))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    // 위 금빛 → 아래 노을 주황
    ctx.drawLinearGradient(gradient([(0, rgb(0xFFD866)), (0.45, rgb(0xFFA330)), (1, rgb(0xEE5A2C))]),
                           start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // 잔 뒤의 부드러운 빛
    ctx.drawRadialGradient(gradient([(0, rgb(0xFFF4C8, 0.55)), (1, rgb(0xFFF4C8, 0))]),
                           startCenter: CGPoint(x: 500, y: 560), startRadius: 0,
                           endCenter: CGPoint(x: 500, y: 560), endRadius: 400, options: [])
    // 아래쪽에 노을의 붉은 기운
    ctx.drawLinearGradient(gradient([(0, rgb(0xD9402A, 0.35)), (1, rgb(0xD9402A, 0))]),
                           start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 340), options: [])
    ctx.restoreGState()

    // 2) 잔과 라임: 한 덩어리로 바닥 그림자를 드리운다
    let cx: CGFloat = 482
    let glassBottom: CGFloat = 190, glassTop: CGFloat = 680
    let bottomW: CGFloat = 300, topW: CGFloat = 420
    let wall: CGFloat = 30, base: CGFloat = 88
    let outer = trapezoid(bottomY: glassBottom, topY: glassTop, centerX: cx,
                          bottomWidth: bottomW, topWidth: topW, bottomRadius: 40)
    // 안쪽 공간: 벽 두께만큼 들이고 바닥은 두껍게
    let slope = (topW - bottomW) / 2 / (glassTop - glassBottom)  // 높이당 반폭 증가
    let innerBottom = glassBottom + base
    let innerBottomW = bottomW + 2 * slope * base - 2 * wall
    let innerTopW = topW - 2 * wall
    let innerTop = glassTop + 1
    let inner = trapezoid(bottomY: innerBottom, topY: innerTop, centerX: cx,
                          bottomWidth: innerBottomW, topWidth: innerTopW, bottomRadius: 26)
    let innerSlope = (innerTopW - innerBottomW) / 2 / (innerTop - innerBottom)
    func innerHalfWidth(at y: CGFloat) -> CGFloat { innerBottomW / 2 + innerSlope * (y - innerBottom) }

    ctx.saveGState()
    shadow(-16, 34, rgb(0x7A2A10, 0.35))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)

    // 2-a) 라임 휠: 잔 오른쪽 가장자리에 꽂혀 있다 (잔보다 먼저 그려 안쪽은 유리 뒤로 비친다)
    let limeC = CGPoint(x: cx + topW / 2 - 14, y: glassTop + 20)
    let limeR: CGFloat = 148
    ctx.saveGState()
    ctx.translateBy(x: limeC.x, y: limeC.y)
    ctx.rotate(by: -0.35)
    ctx.addEllipse(in: CGRect(x: -limeR, y: -limeR, width: 2 * limeR, height: 2 * limeR))
    ctx.setFillColor(rgb(0x3C8C1E))
    ctx.fillPath()
    let pithR = limeR * 0.88
    ctx.addEllipse(in: CGRect(x: -pithR, y: -pithR, width: 2 * pithR, height: 2 * pithR))
    ctx.setFillColor(rgb(0xF3F8D6))
    ctx.fillPath()
    let fleshR = limeR * 0.80
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: -fleshR, y: -fleshR, width: 2 * fleshR, height: 2 * fleshR))
    ctx.clip()
    ctx.drawRadialGradient(gradient([(0, rgb(0xE2F59A)), (1, rgb(0x9CD33A))]),
                           startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: fleshR, options: [])
    // 과육 칸막이
    ctx.setStrokeColor(rgb(0xF3F8D6))
    ctx.setLineWidth(11)
    ctx.setLineCap(.round)
    for k in 0..<8 {
        let a = CGFloat(k) * .pi / 4 + .pi / 8
        ctx.move(to: CGPoint(x: cos(a) * 16, y: sin(a) * 16))
        ctx.addLine(to: CGPoint(x: cos(a) * fleshR, y: sin(a) * fleshR))
    }
    ctx.strokePath()
    ctx.restoreGState()
    ctx.addEllipse(in: CGRect(x: -18, y: -18, width: 36, height: 36))
    ctx.setFillColor(rgb(0xF3F8D6))
    ctx.fillPath()
    ctx.restoreGState()

    // 2-b) 유리 벽과 두꺼운 바닥 (안쪽 공간을 뺀 부분)
    ctx.saveGState()
    let walls = CGMutablePath()
    walls.addPath(outer)
    walls.addPath(inner)
    ctx.addPath(walls)
    ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(gradient([(0, rgb(0xFFFFFF, 0.97)), (1, rgb(0xFFF0DC, 0.97))]),
                           start: CGPoint(x: cx, y: glassTop), end: CGPoint(x: cx, y: glassBottom), options: [])
    ctx.restoreGState()

    // 2-c) 안쪽 공간: 비어 있는 윗부분은 반투명 유리
    ctx.saveGState()
    ctx.addPath(inner)
    ctx.clip()
    ctx.setFillColor(rgb(0xFFFFFF, 0.42))
    ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))

    // 2-d) 테킬라: 아래 호박색 → 위 금빛, 수면은 밝은 띠
    let liquidTop = innerBottom + (innerTop - innerBottom) * 0.70
    ctx.saveGState()
    ctx.clip(to: CGRect(x: 0, y: 0, width: 1024, height: liquidTop))
    ctx.drawLinearGradient(gradient([(0, rgb(0xF29A12)), (1, rgb(0xFFCB45))]),
                           start: CGPoint(x: cx, y: innerBottom), end: CGPoint(x: cx, y: liquidTop), options: [])
    ctx.restoreGState()
    let hw = innerHalfWidth(at: liquidTop)
    ctx.addEllipse(in: CGRect(x: cx - hw, y: liquidTop - 16, width: 2 * hw, height: 32))
    ctx.setFillColor(rgb(0xFFE79A))
    ctx.fillPath()
    ctx.restoreGState()

    // 2-e) 유리 광택: 안쪽 왼편에 위로 갈수록 옅어지는 반투명 띠
    ctx.saveGState()
    ctx.addPath(inner)
    ctx.clip()
    let hlBottom = innerBottom, hlTop = innerTop
    let band = CGMutablePath()
    band.move(to: CGPoint(x: cx - innerHalfWidth(at: hlBottom), y: hlBottom))
    band.addLine(to: CGPoint(x: cx - innerHalfWidth(at: hlBottom) + 46, y: hlBottom))
    band.addLine(to: CGPoint(x: cx - innerHalfWidth(at: hlTop) + 46, y: hlTop))
    band.addLine(to: CGPoint(x: cx - innerHalfWidth(at: hlTop), y: hlTop))
    band.closeSubpath()
    ctx.addPath(band)
    ctx.clip()
    ctx.drawLinearGradient(gradient([(0, rgb(0xFFFFFF, 0.45)), (1, rgb(0xFFFFFF, 0.15))]),
                           start: CGPoint(x: cx, y: hlBottom), end: CGPoint(x: cx, y: hlTop), options: [])
    ctx.restoreGState()

    // 2-f) 잔 입구: 얇은 타원 테두리로 입체감
    ctx.addEllipse(in: CGRect(x: cx - topW / 2 + 4, y: glassTop - 20, width: topW - 8, height: 40))
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.95))
    ctx.setLineWidth(12)
    ctx.strokePath()

    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // 3) 바탕 위쪽의 은은한 광택 (위에서 빛이 드는 느낌)
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    ctx.drawLinearGradient(gradient([(0, rgb(0xFFFFFF, 0.18)), (1, rgb(0xFFFFFF, 0))]),
                           start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 700), options: [])
    ctx.restoreGState()
}

func renderPNG(pixels: Int) -> Data {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    draw(in: ctx, scale: CGFloat(pixels) / 1024)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

// MARK: - 실행

let args = CommandLine.arguments.dropFirst()
guard let outArg = args.first, outArg.hasSuffix(".icns") else {
    FileHandle.standardError.write("사용법: swift scripts/make-icon.swift <out.icns> [미리보기.png]\n".data(using: .utf8)!)
    exit(2)
}
let fm = FileManager.default
let outURL = URL(fileURLWithPath: outArg)
try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let iconset = fm.temporaryDirectory.appendingPathComponent("tequila-\(UUID().uuidString).iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: iconset) }

var cache: [Int: Data] = [:]
for base in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let px = base * factor
        let data = cache[px] ?? renderPNG(pixels: px)
        cache[px] = data
        let name = factor == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try data.write(to: iconset.appendingPathComponent(name))
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", outURL.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else {
    FileHandle.standardError.write("iconutil 실패 (종료 코드 \(iconutil.terminationStatus))\n".data(using: .utf8)!)
    exit(1)
}
print("아이콘: \(outURL.path)")

if let previewArg = args.dropFirst().first {
    let previewURL = URL(fileURLWithPath: previewArg)
    try fm.createDirectory(at: previewURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try (cache[1024] ?? renderPNG(pixels: 1024)).write(to: previewURL)
    print("미리보기: \(previewURL.path)")
}
