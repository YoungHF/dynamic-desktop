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

final class Scene {
    static let pets = ["🐶", "🐧", "🦌", "🍪", "🐻‍❄️", "🧝"]
    let geometry: DesktopGeometry = MacGeometry()
    let screen: CGRect
    var bounds: CGRect
    var density = 65.0
    private var appliedFlakeCount = 0
    var glow = 0.75
    var hue: CGFloat?
    let floor = UInt32.max
    var ledges: [Ledge] = []
    private(set) var bottomDock: Ledge?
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
    var oldPointer: CGPoint?
    var pressed = false
    var held: Int?
    var release = CGVector.zero
    var rolled = 0.0

    init(display: NSScreen, primaryHeight: CGFloat) {
        screen = CGRect(x: display.frame.minX, y: primaryHeight - display.frame.maxY,
                        width: display.frame.width, height: display.frame.height)
        bounds = CGRect(origin: .zero, size: display.frame.size)
    }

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

    func syncDensity() -> Bool {
        let areaScale = sqrt(bounds.width * bounds.height / (1512 * 982))
        let count = Int((2.9 * density * sqrt(strength / 300) * areaScale).rounded())
        let target = min(1000, max(0, count))
        guard target != appliedFlakeCount else { return false }

        appliedFlakeCount = target
        var remaining = target
        snow.removeAll { flake in
            guard flake.depth < 3 else { return false }
            remaining -= 1
            return remaining < 0
        }
        replenishSnow(throughoutScreen: true)
        return true
    }

    private func replenishSnow(throughoutScreen: Bool = false) {
        let activeCount = snow.reduce(0) { $0 + ($1.depth < 3 ? 1 : 0) }
        let missing = appliedFlakeCount - activeCount
        guard missing > 0 else { return }

        for index in 0..<missing {
            let layer = Int.random(in: 0...2)
            let y = throughoutScreen
                ? bounds.height * (CGFloat(index) + .random(in: 0..<1)) / CGFloat(missing)
                : CGFloat.random(in: -35 ... -6)
            snow.append(Snow(point: CGPoint(x: .random(in: 0...bounds.width), y: y),
                             velocity: CGVector(dx: .random(in: -14...14),
                                                dy: .random(in: 27...47) + CGFloat(layer) * 20),
                             depth: layer, scale: .random(in: 0.72...1.28) * (0.49 + CGFloat(layer) * 0.25),
                             crystal: layer == 2 && Int.random(in: 0...4) == 0,
                             phase: .random(in: 0...(2 * .pi))))
        }
    }

    func tick(delta dt: Double, pointer: CGPoint, down: Bool) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        time += dt
        frameCount += 1
        if frameCount % 6 == 1 { refreshLedges() }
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
        replenishSnow()
        flashes.removeAll { time - $0.1 > 0.7 }
        handlePointer(dt, point: pointer, down: down)
        moveItems(dt)
        moveDecor(dt)
    }

    func handlePointer(_ dt: Double, point p: CGPoint, down: Bool) {
        let old = oldPointer ?? p
        let dx = p.x - old.x
        let dy = p.y - old.y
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

}
