import AppKit

struct Snow {
    var point: CGPoint
    var velocity: CGVector
    let depth: Int
    let scale: CGFloat
    let crystal: Bool
    let phase: CGFloat
}

struct Item {
    var p: CGPoint
    var v: CGVector = .zero
    var emoji = ""
    var stack = 1
    var support: UInt32?
    var wall: UInt32?
    var wallSide = 0
    var radius: CGFloat { emoji.isEmpty ? 13 : 15 }
}

final class Scene: NSView {
    static let pets = ["🐶", "🐧", "🦌", "🍪", "🐻‍❄️", "🧝"]
    let geometry: DesktopGeometry = MacGeometry()
    let screen: CGRect
    let floor = UInt32.max
    var ledges: [Ledge] = []
    private var bottomDock: Ledge?
    var banks: [UInt32: [Int: CGFloat]] = [:]
    var snow: [Snow] = []
    var items: [Item] = []
    var flashes: [(CGPoint, Double)] = []
    var strength = 300.0
    var flakeSize = 3.0
    var wind = 0.0
    var thickness = 24.0
    var petCounts = [1, 1, 1, 1, 1, 1]
    var palette = 0
    var truckPaint = 0
    var truckSpeed = 160.0
    var interval = 0.0
    var truck: CGFloat?
    var truckLedge: UInt32?
    var truckDrop = 0.0
    var truckTop = 0.0
    var lastTruck = 0.0
    var lights = true
    var trees = true
    var sleigh = true
    var gifts = 0
    var endOfSleigh = 0
    var lastGift = -1
    var chime: (() -> Void)?
    var time = 0.0
    var frameCount = 0
    var emission = 0.0
    var oldPointer: CGPoint?
    var pressed = false
    var held: Int?
    var release = CGVector.zero
    var rolled = 0.0
    var lastFrame = ProcessInfo.processInfo.systemUptime

    init(display: NSScreen, primaryHeight: CGFloat) {
        screen = CGRect(x: display.frame.minX, y: primaryHeight - display.frame.maxY,
                        width: display.frame.width, height: display.frame.height)
        super.init(frame: CGRect(origin: .zero, size: display.frame.size))
    }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func burst(_ p: CGPoint, _ count: Int, push: CGFloat = 0) {
        for _ in 0..<min(count, max(0, 4800 - snow.count)) {
            snow.append(Snow(point: p, velocity: CGVector(dx: push + .random(in: -150...150),
                                                          dy: .random(in: -175...20)),
                             depth: 3, scale: .random(in: 0.45...1), crystal: false, phase: 0))
        }
    }

    func refreshLedges() {
        let next = geometry.ledges(in: screen)
        let previousDock = bottomDock
        bottomDock = next.filter {
            $0.dock && $0.rect.width > $0.rect.height && $0.rect.midY > bounds.height / 2
                && $0.rect.maxY >= bounds.height - 32 && $0.rect.minY < bounds.height - 4
        }.min { $0.rect.minY < $1.rect.minY }
        if let previousDock, previousDock.id != bottomDock?.id {
            for (bin, height) in banks.removeValue(forKey: previousDock.id) ?? [:] {
                let center = min(previousDock.rect.maxX, previousDock.rect.minX + CGFloat(bin) * 8 + 4)
                guard center >= 0, center < bounds.width else { continue }
                let target: UInt32
                let column: Int
                if let dock = bottomDock, center >= dock.rect.minX, center < dock.rect.maxX {
                    target = dock.id
                    column = Int((center - dock.rect.minX) / 8)
                } else {
                    target = floor
                    column = Int(center / 8)
                }
                banks[target, default: [:]][column] = min(thickness, (banks[target]?[column] ?? 0) + height)
            }
        }
        for old in ledges where old.id != floor {
            let replacement = next.first { $0.id == old.id }
            let dx = (replacement?.rect.minX ?? old.rect.minX) - old.rect.minX
            let dy = (replacement?.rect.minY ?? old.rect.minY) - old.rect.minY
            let shake = replacement == nil || hypot(dx, dy) > 26
            if shake {
                for (bin, height) in banks.removeValue(forKey: old.id) ?? [:] {
                    burst(CGPoint(x: old.rect.minX + CGFloat(bin) * 8, y: old.rect.minY - height),
                          min(8, Int(height)), push: dx * 7)
                }
            }
            for i in items.indices where items[i].support == old.id {
                if shake {
                    items[i].support = nil
                    items[i].v = CGVector(dx: dx * 8, dy: -100)
                } else {
                    items[i].p.x += dx
                    items[i].p.y += dy
                }
            }
        }

        if let dock = bottomDock, let ground = banks[floor] {
            for (bin, height) in ground {
                let center = CGFloat(bin) * 8 + 4
                guard center >= dock.rect.minX, center < dock.rect.maxX else { continue }
                let dockBin = Int((center - dock.rect.minX) / 8)
                banks[dock.id, default: [:]][dockBin] = min(thickness, (banks[dock.id]?[dockBin] ?? 0) + height)
                banks[floor]?.removeValue(forKey: bin)
            }
        }

        ledges = next + [Ledge(id: floor, rect: CGRect(x: 0, y: bounds.height - 1,
                                                       width: bounds.width, height: 1))]
    }

    func top(_ ledge: Ledge, _ x: CGFloat) -> CGFloat {
        guard ledge.dock else { return ledge.rect.minY }
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        let radius = min(ledge.rect.height / 2, major >= 26 ? 22.0 : 11.0)
        let edge = min(x - ledge.rect.minX, ledge.rect.maxX - x)
        let offset = max(0, radius - edge)
        return ledge.rect.minY + radius - sqrt(max(0, radius * radius - offset * offset))
    }

    func landing(x: CGFloat, from: CGFloat, to: CGFloat) -> (Ledge, Int, CGFloat)? {
        var hit: (Ledge, Int, CGFloat)?
        for ledge in ledges where x >= ledge.rect.minX && x <= ledge.rect.maxX {
            let bin = Int((x - ledge.rect.minX) / 8)
            let y = top(ledge, x) - min(thickness, banks[ledge.id]?[bin] ?? 0)
            if from <= y + 0.8, to >= y, y < (hit?.2 ?? .infinity) { hit = (ledge, bin, y) }
        }
        return hit
    }

    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.05, now - lastFrame)
        lastFrame = now
        time += dt
        frameCount += 1
        if frameCount % 6 == 1 { refreshLedges() }
        emission += strength * 0.50 * dt
        while emission >= 1 && snow.count < 4800 {
            emission -= 1
            let layer = Int.random(in: 0...2)
            snow.append(Snow(point: CGPoint(x: .random(in: 0...bounds.width), y: -10),
                             velocity: CGVector(dx: .random(in: -12...12),
                                                dy: .random(in: 29...55) + CGFloat(layer) * 32),
                             depth: layer, scale: .random(in: 0.65...1.30) * (0.5 + CGFloat(layer) * 0.3),
                             crystal: Int.random(in: 0...3) == 0, phase: .random(in: 0...6.28)))
        }
        emission = min(emission, 1)
        var alive: [Snow] = []
        for var flake in snow {
            let previous = flake.point.y
            if flake.depth == 3 { flake.velocity.dy += 480 * dt }
            flake.point.x += (flake.velocity.dx + wind + sin(time + flake.phase) * 13) * dt
            flake.point.y += flake.velocity.dy * dt
            if flake.point.x < -12 { flake.point.x = bounds.width + 11 }
            if flake.point.x > bounds.width + 12 { flake.point.x = -11 }
            if flake.velocity.dy >= 0,
               let (ledge, bin, y) = landing(x: flake.point.x, from: previous, to: flake.point.y) {
                var surface = ledge
                var column = bin
                var flashY = y
                if ledge.id == floor, let dock = bottomDock,
                   flake.point.x >= dock.rect.minX, flake.point.x < dock.rect.maxX {
                    surface = dock
                    column = Int((flake.point.x - dock.rect.minX) / 8)
                    flashY = top(dock, flake.point.x) - min(thickness, banks[dock.id]?[column] ?? 0)
                }
                let old = banks[surface.id]?[column] ?? 0
                banks[surface.id, default: [:]][column] = min(thickness, old + flakeSize * flake.scale * 0.23)
                if flashes.count < 180 && Int.random(in: 0...4) == 0 {
                    flashes.append((CGPoint(x: flake.point.x, y: flashY), time))
                }
            } else if flake.point.y < bounds.height + 25 { alive.append(flake) }
        }
        snow = alive
        flashes.removeAll { time - $0.1 > 0.7 }
        handlePointer(dt)
        moveItems(dt)
        moveDecor(dt)
        needsDisplay = true
    }

    func handlePointer(_ dt: Double) {
        guard let global = CGEvent(source: nil)?.location else { return }
        let p = CGPoint(x: global.x - screen.minX, y: global.y - screen.minY)
        let old = oldPointer ?? p
        let dx = p.x - old.x
        let dy = p.y - old.y
        let down = NSEvent.pressedMouseButtons & 1 == 1
        if down && !pressed {
            held = items.indices.reversed().first {
                let item = items[$0]
                let height = CGFloat(item.stack - 1) * 17
                return abs(item.p.x - p.x) < 22 && p.y >= item.p.y - height - 18 && p.y <= item.p.y + 18
            }
            release = .zero
        }
        if let i = held {
            if down {
                items[i].p.x += (p.x - items[i].p.x) * 0.68
                items[i].p.y += (p.y - items[i].p.y) * 0.68
                items[i].support = nil
                items[i].wall = nil
                release.dx = release.dx * 0.45 + 0.55 * max(-1300, min(1300, dx / max(0.008, dt)))
                release.dy = release.dy * 0.45 + 0.55 * max(-1300, min(1300, dy / max(0.008, dt)))
            } else {
                items[i].v = release
                held = nil
            }
        } else if abs(dx) > 2 && abs(dx) < 100 && abs(dy) < 20,
                  let (ledge, bin, y) = landing(x: p.x, from: p.y - 12, to: p.y + 15),
                  let height = banks[ledge.id]?[bin], height > 2 {
            let amount = min(height, abs(dx) * 0.4)
            banks[ledge.id]?[bin] = height - amount
            rolled += amount
            if rolled >= 30 {
                items.append(Item(p: CGPoint(x: p.x, y: y - 14), v: CGVector(dx: dx * 3, dy: -45)))
                rolled = 0
            }
        }
        oldPointer = p
        pressed = down
    }

    func moveItems(_ dt: Double) {
        var remove = Set<Int>()
        for (pet, count) in zip(Self.pets, petCounts) {
            let matches = items.indices.filter { items[$0].emoji == pet }
            if held == nil { remove.formUnion(matches.dropFirst(count)) }
            if matches.count < count {
                items.append(Item(p: CGPoint(x: .random(in: 20...max(21, bounds.width - 20)), y: 40),
                                  v: CGVector(dx: Bool.random() ? 40 : -40, dy: 0), emoji: pet))
            }
        }
        for i in items.indices where i != held && !remove.contains(i) {
            var item = items[i]
            let pet = Self.pets.contains(item.emoji)
            let from = item.p.y + item.radius
            if let wall = item.wall,
               let ledge = ledges.first(where: { $0.id == wall }),
               item.p.y > ledge.rect.minY + 5 && item.p.y < ledge.rect.maxY + 15 {
                let edge = item.wallSide < 0 ? ledge.rect.minX : ledge.rect.maxX
                item.p.x = edge + CGFloat(item.wallSide) * item.radius
                item.p.y -= 85 * dt
                items[i] = item
                continue
            } else if item.wall != nil {
                item.wall = nil
                item.p.y -= item.radius + 4
                item.v = CGVector(dx: CGFloat(-item.wallSide) * 70, dy: -38)
            }
            let previousX = item.p.x
            if item.support != nil {
                if pet && abs(item.v.dx) < 14 { item.v.dx = Bool.random() ? 42 : -42 }
                if !pet { item.v.dx *= max(0, 1 - dt * 1.8) }
            } else {
                item.v.dy += 540 * dt
                if pet { item.v.dy = min(165, item.v.dy) }
            }
            item.p.x += item.v.dx * dt
            if item.p.x < 12 || item.p.x > bounds.width - 12 {
                item.p.x = min(bounds.width - 12, max(12, item.p.x))
                item.v.dx *= -0.75
            }
            item.p.y += item.v.dy * dt
            if pet && item.support == nil, let wall = ledges.first(where: { ledge in
                guard !ledge.dock && ledge.id != floor,
                      item.p.y > ledge.rect.minY + 18, item.p.y < ledge.rect.maxY else { return false }
                let left = ledge.rect.minX - item.radius
                let right = ledge.rect.maxX + item.radius
                return (previousX <= left && item.p.x > left) || (previousX >= right && item.p.x < right)
            }) {
                item.wall = wall.id
                item.wallSide = previousX < wall.rect.midX ? -1 : 1
                item.v = .zero
                items[i] = item
                continue
            }
            if item.v.dy >= 0 {
                let to = item.p.y + item.radius
                if item.emoji.isEmpty, let target = items.indices.first(where: { j in
                    let other = items[j]
                    let height = other.p.y - other.radius - CGFloat(other.stack - 1) * 17
                    return j != i && j != held && !remove.contains(j) && other.emoji.isEmpty
                        && other.support != nil && other.stack + item.stack <= 3
                        && abs(item.p.x - other.p.x) < 14 && from <= height && to >= height
                }) {
                    items[target].stack += item.stack
                    remove.insert(i)
                    continue
                }
                if let (ledge, _, y) = landing(x: item.p.x, from: from - 2, to: to + 2) {
                    if item.emoji.isEmpty && ((ledge.id == floor && item.v.dy > 190) || (ledge.dock && item.v.dy > 420)) {
                        burst(CGPoint(x: item.p.x, y: y), item.stack * 38)
                        remove.insert(i)
                        continue
                    }
                    if item.emoji == "🎁" && trees {
                        gifts += 1
                        remove.insert(i)
                        continue
                    }
                    item.p.y = y - item.radius
                    item.v.dy = 0
                    item.support = ledge.id
                } else { item.support = nil }
            }
            if item.p.y > bounds.height + 40 { remove.insert(i) }
            items[i] = item
        }
        for i in remove.sorted(by: >) {
            items.remove(at: i)
            if let active = held, active > i { held = active - 1 }
        }
    }

    func startTruck() {
        guard truck == nil, !ledges.isEmpty else { return }
        let route = ledges.max { left, right in
            let a = banks[left.id]?.values.reduce(0, +) ?? 0
            let b = banks[right.id]?.values.reduce(0, +) ?? 0
            return a < b
        }
        guard let route else { return }
        let hasSnow = !(banks[route.id]?.isEmpty ?? true)
        let selected = hasSnow ? route : ledges[ledges.count - 1]
        truckLedge = selected.id
        truckTop = selected.rect.minY
        truckDrop = 0
        truck = max(-45, selected.rect.minX - 24)
    }

    func moveDecor(_ dt: Double) {
        let full = ledges.contains { ledge in
            let width = ledge.rect.intersection(CGRect(x: 0, y: 0, width: bounds.width,
                                                       height: bounds.height)).width
            let total = banks[ledge.id]?.values.reduce(0, +) ?? 0
            return total > thickness * max(1, width / 8) * 0.8
        }
        if truck == nil && ((interval > 0 && time - lastTruck >= interval) || full) { startTruck() }
        if let x = truck {
            let next = x + truckSpeed * dt
            let route = ledges.first { $0.id == truckLedge }
            if truckDrop == 0, let route, next - 18 <= min(bounds.width, route.rect.maxX) {
                truckTop = top(route, min(route.rect.maxX, max(route.rect.minX, next)))
                let start = Int((x + 22 - route.rect.minX) / 8)
                let end = Int((next + 22 - route.rect.minX) / 8)
                for bin in start...end {
                    if let removed = banks[route.id]?.removeValue(forKey: bin) {
                        let p = CGPoint(x: route.rect.minX + CGFloat(bin) * 8, y: truckTop - removed)
                        burst(p, Int(removed), push: 120)
                    }
                }
            } else {
                if truckDrop == 0 { burst(CGPoint(x: x, y: truckTop - 5), 75, push: 70) }
                truckDrop += dt
                truckTop += (95 + 600 * truckDrop) * dt
            }
            truck = next
            if truckTop > bounds.height + 55 || next > bounds.width + 95 {
                truck = nil
                lastTruck = time
            }
        }
        let run = Int(time / 50)
        let phase = time.truncatingRemainder(dividingBy: 50)
        let x = (phase - 9) * 210 - 130
        if sleigh && phase >= 9 && x < bounds.width + 170 {
            if endOfSleigh != run + 1 { chime?(); endOfSleigh = run + 1; lastGift = -1 }
            let slot = Int(x / 150)
            if x > 0 && x < bounds.width && slot != lastGift {
                lastGift = slot
                items.append(Item(p: CGPoint(x: x, y: 85), v: CGVector(dx: 42, dy: 0), emoji: "🎁"))
            }
        }
        if gifts >= 9 {
            gifts = 0
            for x in treePositions() {
                for _ in 0..<7 {
                    items.append(Item(p: CGPoint(x: x, y: bounds.height - 48),
                                      v: CGVector(dx: .random(in: -105...105), dy: .random(in: -220...(-80))),
                                      emoji: "🎀"))
                }
            }
        }
        if frameCount % 180 == 0 && held == nil { items.removeAll { $0.emoji == "🎀" && $0.support != nil } }
    }

    func treePositions() -> [CGFloat] {
        let dock = ledges.first { $0.dock && $0.rect.width > $0.rect.height }
        return [max(35, (dock?.rect.minX ?? 81) - 43),
                min(bounds.width - 35, (dock?.rect.maxX ?? bounds.width - 81) + 43)]
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)).fill()
    }

    func icon(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        let label = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size)])
        label.draw(at: CGPoint(x: x - label.size().width / 2, y: y - label.size().height / 2))
    }

    func lightString(_ rect: CGRect) {
        let colors: [[NSColor]] = [[.systemRed, .systemGreen, .systemYellow],
                                  [.cyan, .systemBlue, .white],
                                  [.systemPink, .systemPurple, .systemOrange],
                                  [.white, .systemYellow, .systemOrange]]
        let start = max(0, rect.minX)
        let end = min(bounds.width, rect.maxX)
        guard start < end else { return }
        for (i, x) in stride(from: start + 8, to: end, by: 24).enumerated() {
            let y = rect.minY + 4 + sin(CGFloat(i) * 0.5) * 3
            let alpha = 0.54 + 0.35 * sin(time * 2.6 + CGFloat(i) * 0.55)
            let color = colors[palette][i % 3]
            dot(x, y, 7, color.withAlphaComponent(alpha * 0.24))
            dot(x, y, 2.9, color.withAlphaComponent(alpha))
        }
    }

    override func draw(_ dirtyRect: CGRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using: .copy)
        for flake in snow {
            let p = flake.point
            let radius = flakeSize * flake.scale * (0.67 + 0.44 * max(0, min(1, p.y / bounds.height)))
            let alpha = [0.38, 0.64, 0.89, 0.82][flake.depth]
            let color = NSColor(calibratedRed: 1, green: 0.95, blue: 0.84, alpha: alpha)
            if flake.crystal && radius > 1.8 {
                let path = NSBezierPath()
                path.lineWidth = 0.75
                for ray in 0..<6 {
                    let angle = CGFloat(ray) * .pi / 3 + flake.phase + time * 0.3
                    let x = cos(angle) * radius
                    let y = sin(angle) * radius
                    path.move(to: p)
                    path.line(to: CGPoint(x: p.x + x * 1.55, y: p.y + y * 1.55))
                    for side in [-1.0, 1.0] {
                        path.move(to: CGPoint(x: p.x + x, y: p.y + y))
                        path.line(to: CGPoint(x: p.x + 0.52 * (x - y * side), y: p.y + 0.52 * (y + x * side)))
                    }
                }
                color.setStroke()
                path.stroke()
            } else {
                dot(p.x, p.y, radius * 1.6, color.withAlphaComponent(alpha * 0.13))
                dot(p.x, p.y, radius, color)
            }
        }
        for ledge in ledges {
            for (bin, value) in banks[ledge.id] ?? [:] {
                let height = min(value, thickness)
                let start = ledge.rect.minX + CGFloat(bin) * 8
                var left = start
                var right = min(start + 9, ledge.rect.maxX)
                if ledge.id == floor, let dock = bottomDock {
                    if start + 4 < dock.rect.minX { right = min(right, dock.rect.minX) }
                    else { left = max(left, dock.rect.maxX) }
                }
                guard right > left else { continue }
                let y = top(ledge, (left + right) / 2)
                NSColor(calibratedRed: 1, green: 0.97, blue: 0.91, alpha: 0.95).setFill()
                NSBezierPath(roundedRect: CGRect(x: left, y: y - height, width: right - left,
                                                 height: height + 1), xRadius: 4, yRadius: 4).fill()
            }
            if lights && !ledge.dock && ledge.id != floor { lightString(ledge.rect) }
        }
        if lights { lightString(CGRect(x: 0, y: 28, width: bounds.width, height: 1)) }
        for (point, start) in flashes {
            let alpha = max(0, 1 - (time - start) / 0.7)
            dot(point.x, point.y, 6, NSColor.systemYellow.withAlphaComponent(alpha * 0.18))
            dot(point.x, point.y, 1.6, NSColor.systemYellow.withAlphaComponent(alpha))
        }
        for item in items {
            let p = item.p
            if item.emoji.isEmpty {
                for layer in 0..<item.stack { dot(p.x, p.y - CGFloat(layer) * 17, 13 - CGFloat(layer) * 2, .white) }
                if item.stack == 3 {
                    dot(p.x - 3, p.y - 36, 1.1, .black)
                    dot(p.x + 3, p.y - 36, 1.1, .black)
                    NSColor.systemOrange.setFill()
                    let carrot = NSBezierPath()
                    carrot.move(to: CGPoint(x: p.x, y: p.y - 34))
                    carrot.line(to: CGPoint(x: p.x + 12, y: p.y - 31))
                    carrot.line(to: CGPoint(x: p.x, y: p.y - 30))
                    carrot.fill()
                    NSColor.systemRed.setFill()
                    CGRect(x: p.x - 9, y: p.y - 26, width: 18, height: 4).fill()
                    CGRect(x: p.x + 5, y: p.y - 24, width: 4, height: 10).fill()
                }
            } else {
                if item.wall != nil, let context = NSGraphicsContext.current?.cgContext {
                    let ladderX = p.x - CGFloat(item.wallSide) * 12
                    NSColor.systemRed.withAlphaComponent(0.75).setFill()
                    for rung in 0..<5 {
                        CGRect(x: ladderX - 5, y: p.y + CGFloat(rung) * 8,
                               width: 10, height: 2).fill()
                    }
                    icon("🎀", ladderX, p.y - 15, 14)
                    context.saveGState()
                    context.translateBy(x: p.x, y: p.y)
                    context.rotate(by: CGFloat(item.wallSide) * .pi / 2)
                    icon(item.emoji, 0, 0, 28)
                    context.restoreGState()
                } else {
                    icon(item.emoji, p.x, p.y, item.emoji == "✨" ? 13 : 28)
                }
                if Self.pets.contains(item.emoji) && item.wall == nil && item.support == nil && abs(item.v.dy) >= 150 {
                    icon("🪂", p.x, p.y - 25, 22)
                }
            }
        }
        if trees {
            let size = CGFloat(43 + gifts * 3)
            for x in treePositions() {
                icon("🎄", x, bounds.height - size * 0.61, size)
                for i in 0..<gifts {
                    icon("🎁", x + CGFloat(i % 3 - 1) * 11, bounds.height - 11 - CGFloat(i / 3) * 9, 11)
                }
            }
        }
        if let x = truck {
            let y = truckTop - 14
            func covered(_ y: CGFloat) -> Bool {
                ledges.contains { $0.dock && $0.id != truckLedge && $0.rect.contains(CGPoint(x: x, y: y)) }
            }
            let behind = covered(y - 5)
            let color: [NSColor] = [.systemYellow, .systemRed, .systemBrown, .systemTeal]
            color[truckPaint].withAlphaComponent(behind ? 0.37 : 1).setFill()
            NSBezierPath(roundedRect: CGRect(x: x - 22, y: y - 9, width: 40, height: 16),
                         xRadius: 4, yRadius: 4).fill()
            NSColor.white.withAlphaComponent(behind ? 0.21 : 0.85).setFill()
            CGRect(x: x - 2, y: y - 8, width: 12, height: 6).fill()
            NSColor.gray.withAlphaComponent(behind ? 0.43 : 1).setFill()
            CGRect(x: x + 17, y: y, width: 11, height: 10).fill()
            let wheel = NSColor.darkGray.withAlphaComponent(covered(y + 10) ? 0.4 : 1)
            dot(x - 12, y + 10, 5, wheel)
            dot(x + 10, y + 10, 5, wheel)
        }
        let phase = time.truncatingRemainder(dividingBy: 50)
        if sleigh && phase >= 9 {
            let x = (phase - 9) * 210 - 130
            if x < bounds.width + 170 {
                icon("🎅🛷", x, 66, 26)
                for i in 1...4 { icon("🦌", x + CGFloat(i) * 27 + 12, 64, 19) }
            }
        }
    }
}
