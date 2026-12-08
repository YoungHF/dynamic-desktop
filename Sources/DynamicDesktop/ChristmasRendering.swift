import AppKit

private struct ChristmasStyle {
    let customHue: CGFloat?
    let glow: CGFloat

    func color(_ hue: CGFloat, shift: CGFloat = 0, saturation: CGFloat = 0.72,
               lightness: CGFloat = 0.79, alpha: CGFloat = 1) -> CGColor {
        let degrees = customHue.map { $0 + shift } ?? hue
        return NSColor(hueDegrees: degrees, saturation: saturation, lightness: lightness, alpha: alpha).cgColor
    }

    func halo(_ color: CGColor, radius: CGFloat, in context: CGContext) {
        guard glow > 0 else { return }
        context.setShadow(offset: .zero, blur: radius * glow, color: color.copy(alpha: 0.72 * glow))
    }

    func stroke(_ path: CGPath, color: CGColor, width: CGFloat = 1, glow radius: CGFloat = 0,
                in context: CGContext) {
        context.saveGState()
        if radius > 0 { halo(color, radius: radius, in: context) }
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addPath(path)
        context.strokePath()
        context.restoreGState()
    }

    func dot(_ point: CGPoint, radius: CGFloat, color: CGColor, glow haloRadius: CGFloat = 0,
             in context: CGContext) {
        context.saveGState()
        if haloRadius > 0 { halo(color, radius: haloRadius, in: context) }
        context.setFillColor(color)
        context.fillEllipse(in: CGRect(x: point.x - radius, y: point.y - radius,
                                       width: 2 * radius, height: 2 * radius))
        context.restoreGState()
    }
}

private let christmasPetSymbols: [String: String] = [
    "🐶": "dog", "🐧": "bird", "🍪": "figure.stand",
    "🐻‍❄️": "pawprint", "🧝": "figure.walk", "✨": "sparkle", "🎁": "gift", "🎀": "ribbon"
]

extension Scene {
    func render(in context: CGContext) {
        let style = ChristmasStyle(customHue: hue, glow: glow)
        drawSnow(style, in: context)
        drawBanks(style, in: context)
        for (point, start) in flashes {
            let alpha = max(0, 1 - (time - start) / 0.7)
            let spark = style.color(41, shift: 15, alpha: alpha * 0.75)
            style.dot(point, radius: 1.35, color: spark, glow: 8, in: context)
        }
        for item in items { drawItem(item, style: style, in: context) }
        if trees {
            for x in treePositions() { drawTree(at: x, style: style, in: context) }
        }
        drawTruck(style, in: context)
        drawSleigh(style, in: context)
    }

    private func drawSnow(_ style: ChristmasStyle, in context: CGContext) {
        let tones = [
            style.color(218, shift: -16, lightness: 0.84, alpha: 0.45),
            style.color(205, lightness: 0.86, alpha: 0.70),
            style.color(195, shift: 12, lightness: 0.87, alpha: 0.88),
            style.color(208, shift: -7, lightness: 0.85, alpha: 0.85)
        ]
        let warm = style.color(38, shift: 23, lightness: 0.8, alpha: 0.82)

        for flake in snow where bounds.insetBy(dx: -10, dy: -10).contains(flake.point) {
            let point = flake.point
            let radius = flakeSize * flake.scale * 0.82
            let color = flake.depth > 0 && flake.phase > 5.5 ? warm : tones[flake.depth]
            if flake.crystal && radius > 1.35 {
                let crystal = CGMutablePath()
                for ray in 0..<6 {
                    let angle = CGFloat(ray) * .pi / 3 + flake.phase + time * 0.24
                    let dx = cos(angle) * radius * 1.65
                    let dy = sin(angle) * radius * 1.65
                    crystal.move(to: point)
                    crystal.addLine(to: CGPoint(x: point.x + dx, y: point.y + dy))
                    for side in [-1.0, 1.0] {
                        crystal.move(to: CGPoint(x: point.x + dx * 0.62, y: point.y + dy * 0.62))
                        crystal.addLine(to: CGPoint(x: point.x + dx * 0.40 + dy * 0.20 * side,
                                                    y: point.y + dy * 0.40 - dx * 0.20 * side))
                    }
                }
                style.stroke(crystal, color: color, width: 0.75, glow: 10, in: context)
            } else {
                style.dot(point, radius: radius, color: color, glow: flake.depth == 0 ? 0 : 11, in: context)
            }
        }
    }

    private func drawBanks(_ style: ChristmasStyle, in context: CGContext) {
        let body = CGMutablePath()
        let rim = CGMutablePath()
        for ledge in ledges {
            for (bin, value) in banks[ledge.id] ?? [:] {
                let height = min(value, thickness)
                let start = ledge.rect.minX + CGFloat(bin) * 8
                var left = start
                var right = min(start + 8.5, ledge.rect.maxX)
                if ledge.id == floor, let dock = bottomDock {
                    if start + 4 < dock.rect.minX { right = min(right, dock.rect.minX) }
                    else { left = max(left, dock.rect.maxX) }
                }
                guard right > left else { continue }
                let y = top(ledge, (left + right) / 2)
                let width = right - left
                body.addRoundedRect(in: CGRect(x: left, y: y - height, width: width, height: height + 1),
                                    cornerWidth: min(2, width / 2), cornerHeight: min(2, height / 2))
                if height > 1 {
                    rim.move(to: CGPoint(x: left + width * 0.14, y: y - height + 0.45))
                    rim.addLine(to: CGPoint(x: right - width * 0.14, y: y - height + 0.45))
                }
            }
            if lights && !ledge.dock && ledge.id != floor { lightString(ledge.rect, style: style, in: context) }
        }
        context.setFillColor(style.color(206, lightness: 0.68, alpha: 0.25))
        context.addPath(body)
        context.fillPath()
        style.stroke(rim, color: style.color(194, shift: 5, alpha: 0.6), width: 0.85, glow: 6, in: context)
        if lights { lightString(CGRect(x: 0, y: 27, width: bounds.width, height: 1), style: style, in: context) }
    }

    private func lightString(_ rect: CGRect, style: ChristmasStyle, in context: CGContext) {
        let palettes: [[CGFloat]] = [[41, 164, 352], [195, 222, 205], [327, 270, 30], [38, 48, 25]]
        let tones = palettes[palette]
        let start = max(0, rect.minX)
        let end = min(bounds.width, rect.maxX)
        guard end - start >= 26 else { return }
        for (index, x) in stride(from: start + 13, to: end, by: 36).enumerated() {
            let offset = CGFloat(index)
            let y = rect.minY + 4 + sin(offset * 0.42) * 2
            let pulse = 0.51 + 0.25 * sin(time * 1.85 + offset * 0.61)
            let index = index % tones.count
            let bulb = style.color(tones[index], shift: CGFloat(index - 1) * 17, alpha: pulse)
            style.dot(CGPoint(x: x, y: y), radius: 1.55, color: bulb, glow: 11, in: context)
        }
    }

    private func drawItem(_ item: Item, style: ChristmasStyle, in context: CGContext) {
        let p = item.p
        let ice = style.color(198, lightness: 0.84, alpha: 0.82)
        let gold = style.color(41, shift: 18, alpha: 0.86)
        if item.emoji.isEmpty {
            for layer in 0..<item.stack {
                let center = CGPoint(x: p.x, y: p.y - CGFloat(layer) * 17)
                let radius = 13 - CGFloat(layer) * 2
                let circle = CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                                       width: 2 * radius, height: 2 * radius), transform: nil)
                style.dot(center, radius: radius, color: ice.copy(alpha: 0.22) ?? ice, in: context)
                style.stroke(circle, color: ice, glow: 9, in: context)
            }
            if item.stack == 3 {
                for dx in [-3.0, 3.0] { style.dot(CGPoint(x: p.x + dx, y: p.y - 36), radius: 1, color: gold, in: context) }
                let scarf = CGMutablePath()
                scarf.move(to: CGPoint(x: p.x - 7, y: p.y - 25))
                scarf.addLines(between: [CGPoint(x: p.x + 6, y: p.y - 24), CGPoint(x: p.x + 7, y: p.y - 18)])
                style.stroke(scarf, color: gold, width: 1.4, glow: 6, in: context)
            }
            return
        }
        let name = christmasPetSymbols[item.emoji] ?? "sparkle"
        let pet = Self.pets.contains(item.emoji)
        let size: CGFloat = pet ? 20 : 12
        let color = pet ? ice : gold
        if item.wall != nil {
            let ladder = CGMutablePath()
            let x = p.x - CGFloat(item.wallSide) * 12
            for rung in 0..<5 {
                let y = p.y + CGFloat(rung) * 7
                ladder.move(to: CGPoint(x: x - 4, y: y))
                ladder.addLine(to: CGPoint(x: x + 4, y: y))
            }
            style.stroke(ladder, color: gold, width: 0.9, in: context)
        }
        if item.emoji == "🦌" {
            drawDeer(at: p, color: color, style: style, in: context)
        } else {
            drawSymbol(name, at: p, size: size, color: color, style: style, in: context)
        }
        if pet && item.wall == nil && item.support == nil && abs(item.v.dy) >= 150 {
            drawSymbol("parachute", at: CGPoint(x: p.x, y: p.y - 20), size: 16, color: gold, style: style, in: context)
        }
    }

    private func drawTree(at x: CGFloat, style: ChristmasStyle, in context: CGContext) {
        let y = bounds.height - 16
        let height = CGFloat(35 + gifts * 2)
        let path = CGMutablePath()
        for branch in 0..<3 {
            let index = CGFloat(branch)
            let center = y - height + index * height * 0.21
            let span = 7 + index * 4
            path.move(to: CGPoint(x: x - span, y: center + height * 0.37))
            path.addLine(to: CGPoint(x: x, y: center))
            path.addLine(to: CGPoint(x: x + span, y: center + height * 0.37))
        }
        path.move(to: CGPoint(x: x, y: y - height * 0.2))
        path.addLine(to: CGPoint(x: x, y: y + 1))
        style.stroke(path, color: style.color(164, shift: -13, alpha: 0.79), width: 1.35, glow: 11, in: context)
        let gold = style.color(42, shift: 19)
        drawSymbol("sparkle", at: CGPoint(x: x, y: y - height - 5), size: 9, color: gold, style: style, in: context)
        for gift in 0..<gifts {
            let offset = CGFloat(gift % 3 - 1) * 12
            let point = CGPoint(x: x + offset, y: y + 9 - CGFloat(gift / 3) * 8)
            drawSymbol("gift", at: point, size: 8, color: gold, style: style, in: context)
        }
    }

    private func drawTruck(_ style: ChristmasStyle, in context: CGContext) {
        guard let x = truck else { return }
        let y = truckTop - 14
        let covered = ledges.contains { $0.dock && $0.id != truckLedge && $0.rect.contains(CGPoint(x: x, y: y - 5)) }
        let paints: [CGFloat] = [41, 353, 20, 197]
        let tint = style.color(paints[truckPaint], shift: CGFloat(truckPaint) * 9 - 9, alpha: covered ? 0.32 : 0.88)
        let frame = CGMutablePath()
        frame.addRoundedRect(in: CGRect(x: x - 18, y: y - 8, width: 33, height: 12), cornerWidth: 3, cornerHeight: 3)
        frame.move(to: CGPoint(x: x + 15, y: y + 3))
        frame.addLines(between: [CGPoint(x: x + 21, y: y + 3), CGPoint(x: x + 21, y: y + 8),
                                 CGPoint(x: x + 26, y: y + 8)])
        style.stroke(frame, color: tint, width: 1.2, glow: 9, in: context)
        for dx in [-11.0, 8.0] { style.dot(CGPoint(x: x + dx, y: y + 8), radius: 2.7, color: tint, in: context) }
    }

    private func drawSleigh(_ style: ChristmasStyle, in context: CGContext) {
        let phase = time.truncatingRemainder(dividingBy: 50)
        let x = (phase - 9) * 210 - 130
        guard sleigh, phase >= 9, x < bounds.width + 170 else { return }
        let y: CGFloat = 66
        let gold = style.color(40, shift: 16, alpha: 0.86)
        let ice = style.color(203, shift: -15, alpha: 0.65)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x - 16, y: y + 6))
        path.addQuadCurve(to: CGPoint(x: x + 17, y: y + 2), control: CGPoint(x: x + 13, y: y + 11))
        path.move(to: CGPoint(x: x - 11, y: y - 7))
        path.addQuadCurve(to: CGPoint(x: x + 15, y: y - 4), control: CGPoint(x: x - 7, y: y + 5))
        path.move(to: CGPoint(x: x + 15, y: y - 4))
        path.addQuadCurve(to: CGPoint(x: x + 106, y: y - 7), control: CGPoint(x: x + 62, y: y + 2))
        style.stroke(path, color: gold, width: 1.2, glow: 11, in: context)
        drawSymbol("gift", at: CGPoint(x: x - 4, y: y - 7), size: 12, color: gold, style: style, in: context)
        for index in 1...4 {
            let p = CGPoint(x: x + 10 + CGFloat(index) * 24, y: y - 7)
            drawDeer(at: p, color: ice, style: style, in: context)
        }
    }

    private func drawDeer(at point: CGPoint, color: CGColor, style: ChristmasStyle, in context: CGContext) {
        let lines: [[CGPoint]] = [
            [CGPoint(x: -9, y: 0), CGPoint(x: -5, y: 2), CGPoint(x: 2, y: 1),
             CGPoint(x: 4, y: -5), CGPoint(x: 8, y: -4), CGPoint(x: 9, y: -2), CGPoint(x: 5, y: -2)],
            [CGPoint(x: -5, y: 2), CGPoint(x: -7, y: 6), CGPoint(x: -5, y: 7)],
            [CGPoint(x: 2, y: 1), CGPoint(x: 3, y: 6), CGPoint(x: 6, y: 5)],
            [CGPoint(x: 5, y: -5), CGPoint(x: 2, y: -9), CGPoint(x: 1, y: -9)],
            [CGPoint(x: 5, y: -5), CGPoint(x: 6, y: -9), CGPoint(x: 8, y: -10)]
        ]
        let path = CGMutablePath()
        for line in lines {
            path.addLines(between: line.map { CGPoint(x: point.x + $0.x, y: point.y + $0.y) })
        }
        style.stroke(path, color: color, width: 1.15, glow: 8, in: context)
    }

    private func drawSymbol(_ name: String, at point: CGPoint, size: CGFloat, color: CGColor,
                            style: ChristmasStyle, in context: CGContext) {
        guard point.x > -size, point.x < bounds.width + size, point.y > -size, point.y < bounds.height + size,
              let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
                ?? NSImage(systemSymbolName: "sparkle", accessibilityDescription: nil) else { return }
        let extent = size * 1.4
        let rect = CGRect(x: point.x - extent / 2, y: point.y - size / 2, width: extent, height: size)
        context.saveGState()
        style.halo(color, radius: 9, in: context)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        context.setBlendMode(.sourceIn)
        context.setFillColor(color)
        context.fill(rect)
        context.endTransparencyLayer()
        context.restoreGState()
    }
}
