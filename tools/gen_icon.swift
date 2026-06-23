import AppKit

// 绘制一张 size×size 的图标 PNG（遵循 macOS 规范：内容约占画布 80%，四周留边距+投影）
func drawIcon(size: CGFloat) -> Data {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext

    // 内容方块：占画布 ~80%，居中，四周透明边距
    let inset = size * 0.10
    let S = size - inset * 2                 // 内容边长
    let ox = inset, oy = inset               // 内容左下角
    let contentRect = CGRect(x: ox, y: oy, width: S, height: S)
    let corner = S * 0.2237                  // 近似 Apple squircle 圆角

    // 投影（在圆角方块下方）
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size*0.01),
                  blur: size*0.025, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    let solid = NSBezierPath(roundedRect: contentRect, xRadius: corner, yRadius: corner)
    NSColor(srgbRed: 0.15, green: 0.55, blue: 0.9, alpha: 1).setFill()
    solid.fill()
    ctx.restoreGState()

    // 圆角底：蓝→青 渐变（裁剪到内容方块）
    ctx.saveGState()
    NSBezierPath(roundedRect: contentRect, xRadius: corner, yRadius: corner).addClip()
    let colors = [NSColor(srgbRed: 0.20, green: 0.45, blue: 0.95, alpha: 1).cgColor,
                  NSColor(srgbRed: 0.10, green: 0.70, blue: 0.78, alpha: 1).cgColor] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                          locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: ox, y: oy + S),
                           end: CGPoint(x: ox + S, y: oy), options: [])
    ctx.restoreGState()

    // 文档（白色圆角矩形，带轻微阴影），尺寸相对内容方块
    let docW = S * 0.46, docH = S * 0.56
    let docX = ox + (S - docW) / 2, docY = oy + (S - docH) / 2
    let docRect = CGRect(x: docX, y: docY, width: docW, height: docH)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -S*0.012),
                  blur: S*0.04, color: NSColor.black.withAlphaComponent(0.22).cgColor)
    let docPath = NSBezierPath(roundedRect: docRect, xRadius: S*0.04, yRadius: S*0.04)
    NSColor.white.setFill()
    docPath.fill()
    ctx.restoreGState()

    // 文档上的文字行（浅灰线条）
    NSColor(white: 0.82, alpha: 1).setFill()
    let lineH = S*0.018
    let lineX = docX + docW*0.16
    let lineW = docW*0.68
    for i in 0..<3 {
        let y = docY + docH*0.72 - CGFloat(i)*S*0.05
        let w = i == 2 ? lineW*0.6 : lineW
        NSBezierPath(roundedRect: CGRect(x: lineX, y: y, width: w, height: lineH),
                     xRadius: lineH/2, yRadius: lineH/2).fill()
    }

    // “A → 文” 翻译标识
    func draw(_ s: String, color: NSColor, fontSize: CGFloat, center: CGPoint) {
        let style = NSMutableParagraphStyle(); style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: color,
            .paragraphStyle: style,
        ]
        let str = NSAttributedString(string: s, attributes: attrs)
        let bound = str.size()
        str.draw(at: CGPoint(x: center.x - bound.width/2, y: center.y - bound.height/2))
    }
    let midY = docY + docH*0.30
    draw("A", color: NSColor(srgbRed: 0.20, green: 0.45, blue: 0.95, alpha: 1),
         fontSize: S*0.14, center: CGPoint(x: docX + docW*0.28, y: midY))
    draw("文", color: NSColor(srgbRed: 0.10, green: 0.66, blue: 0.74, alpha: 1),
         fontSize: S*0.14, center: CGPoint(x: docX + docW*0.72, y: midY))
    // 箭头
    NSColor(white: 0.55, alpha: 1).setStroke()
    let arrow = NSBezierPath()
    arrow.lineWidth = S*0.012
    arrow.lineCapStyle = .round
    arrow.move(to: CGPoint(x: docX + docW*0.45, y: midY))
    arrow.line(to: CGPoint(x: docX + docW*0.55, y: midY))
    arrow.stroke()

    img.unlockFocus()

    let tiff = img.tiffRepresentation!
    let rep = NSBitmapImageRep(data: tiff)!
    return rep.representation(using: .png, properties: [:])!
}

// 生成 iconset 所需的各尺寸
let outDir = CommandLine.arguments[1]
let sizes: [(Int, Int)] = [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)]
for (base, scale) in sizes {
    let px = CGFloat(base * scale)
    let data = drawIcon(size: px)
    let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try! data.write(to: url)
}
print("icons written to \(outDir)")
