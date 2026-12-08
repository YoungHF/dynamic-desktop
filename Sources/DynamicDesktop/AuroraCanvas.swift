import AppKit

final class AuroraCanvasView: NSView {
    private struct Particle {
        var position: CGPoint
        var angle = CGFloat.random(in: 0...(.pi * 2))
        let size = CGFloat.random(in: 2...6)
        let drift = CGFloat.random(in: -0.6...0.6)
        let fall = CGFloat.random(in: 0.5...2)
        let spin = CGFloat.random(in: -0.02...0.02)
        let hue = CGFloat.random(in: -20...20)
        let length = CGFloat.random(in: 14...38)
    }

    private struct Spark {
        var position: CGPoint
        var life: CGFloat = 1
        let velocity = CGVector(dx: .random(in: -0.8...0.8), dy: .random(in: -1.2...0.4))
        let size = CGFloat.random(in: 1.5...5)
        let hue = CGFloat.random(in: -25...25)
    }

    private struct Ripple {
        let position: CGPoint
        var age: CGFloat = 0
    }

    private struct Appearance: Equatable {
        let density: Double
        let glow: Double
        let tint: AuroraTint
        let trail: Bool
        let ripple: Bool
    }

    private let state: AuroraState
    private let snow: Scene
    private var currentScene: AuroraScene?
    private var currentAppearance: Appearance?
    private var particles: [Particle] = []
    private var sparks: [Spark] = []
    private var ripples: [Ripple] = []
    private let displayFrame: CGRect
    private let reportsPerformance: Bool
    private var previousPointer: CGPoint?
    private var mouseWasDown = false
    private var tick: CGFloat = 0
    private var previousFrame = ProcessInfo.processInfo.systemUptime
    private var sampleStart = ProcessInfo.processInfo.systemUptime
    private var frames = 0

    override var isFlipped: Bool { true }

    init(state: AuroraState, snow: Scene, displayFrame: CGRect, reportsPerformance: Bool) {
        self.state = state
        self.snow = snow
        self.displayFrame = displayFrame
        self.reportsPerformance = reportsPerformance
        super.init(frame: CGRect(origin: .zero, size: displayFrame.size))
        snow.bounds = bounds
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    private func updatePointer(_ point: CGPoint, down: Bool, enabled: Bool) {
        let previous = previousPointer
        let newClick = down && !mouseWasDown
        mouseWasDown = down
        guard enabled, bounds.contains(point) else {
            previousPointer = nil
            return
        }
        previousPointer = point
        if state.trail, let previous, previous != point {
            for _ in 0..<2 {
                sparks.append(Spark(position: CGPoint(x: point.x + .random(in: -4...4),
                                                      y: point.y + .random(in: -4...4))))
            }
        }
        if state.ripple, newClick { ripples.append(Ripple(position: point)) }
    }

    func advance(now: TimeInterval, mouse: CGPoint, down: Bool, overControls: Bool) {
        let step = min(3, (now - previousFrame) * 60)
        previousFrame = now
        guard window?.isVisible == true, bounds.width > 0, bounds.height > 0 else { return }

        let point = CGPoint(x: mouse.x - displayFrame.minX, y: displayFrame.maxY - mouse.y)
        updatePointer(point, down: down, enabled: state.playing && !overControls)
        let sceneChanged = currentScene != state.scene
        if sceneChanged {
            currentScene = state.scene
            let verticalOffset = CGFloat.random(in: 0..<1)
            // Spread the first particles across the full height even at low density.
            particles = (0..<180).map { index in
                let fraction = (verticalOffset + CGFloat(index) * 0.618034).truncatingRemainder(dividingBy: 1)
                return Particle(position: CGPoint(x: .random(in: 0...bounds.width), y: bounds.height * fraction))
            }
        }
        let appearance = Appearance(density: state.density, glow: state.glow, tint: state.tint,
                                    trail: state.trail, ripple: state.ripple)
        let appearanceChanged = appearance != currentAppearance
        if appearanceChanged {
            currentAppearance = appearance
            snow.density = state.density
            snow.glow = state.glow / 100
            snow.hue = state.tint.hue
            if !state.trail { sparks.removeAll() }
            if !state.ripple { ripples.removeAll() }
        }

        let snowDensityChanged = state.scene == .christmas && snow.syncDensity()
        if state.playing {
            let speed = step * state.speed
            tick += 0.02 * speed
            if state.scene == .christmas {
                snow.tick(delta: speed / 60, pointer: point, down: down && !overControls)
            }
            for index in 0..<particleCount {
                move(&particles[index], effect: state.scene, speed: speed, size: bounds.size, tick: tick)
            }
            for index in sparks.indices {
                sparks[index].position.x += sparks[index].velocity.dx * step
                sparks[index].position.y += sparks[index].velocity.dy * step
                sparks[index].life -= 0.028 * step
            }
            sparks.removeAll { $0.life <= 0 }
            for index in ripples.indices { ripples[index].age += step }
            ripples.removeAll { $0.age >= 0.9 / 0.022 }
        }
        if state.playing || sceneChanged || appearanceChanged || snowDensityChanged { needsDisplay = true }

        if reportsPerformance && now - sampleStart >= 1 {
            let fps = state.playing ? Int((Double(frames) / (now - sampleStart)).rounded()) : 0
            if state.fps != fps { state.fps = fps }
            let memory = Self.memoryFootprint()
            if state.memory != memory { state.memory = memory }
            frames = 0
            sampleStart = now
        }
    }

    private var particleCount: Int {
        let count = min(particles.count, Int(state.density * 1.8))
        switch state.scene {
        case .audio, .christmas: return 0
        case .aurora: return min(count, 110)
        case .sakura, .cyber: return count
        }
    }

    private func move(_ particle: inout Particle, effect: AuroraScene, speed: CGFloat, size: CGSize, tick: CGFloat) {
        switch effect {
        case .sakura:
            particle.position.x += (sin(tick + particle.hue) * 0.9 + 0.35) * speed
            particle.position.y += (particle.fall * 0.85 + 0.4) * speed
            particle.angle += particle.spin * speed
        case .cyber:
            particle.position.y += (particle.fall * 5.5 + 4) * speed
        case .aurora:
            particle.position.x += particle.drift * speed
            particle.position.y += (particle.fall - 0.8) * 0.6 * speed
        case .audio, .christmas:
            return
        }
        let margin: CGFloat = effect == .cyber ? 40 : 20
        if particle.position.y > size.height + margin {
            particle.position.y = -margin
            if effect != .aurora { particle.position.x = .random(in: 0...size.width) }
        }
        if particle.position.y < -margin { particle.position.y = size.height + margin }
        if particle.position.x > size.width + margin { particle.position.x = -margin }
        if particle.position.x < -margin { particle.position.x = size.width + margin }
    }

    private static func memoryFootprint() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return "— MB" }
        return String(format: "%.1f MB", Double(info.phys_footprint) / 1_048_576)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        frames += 1
        context.clear(dirtyRect)

        let hue = state.tint.hue ?? state.scene.hue
        switch state.scene {
        case .sakura: drawPetals(in: context, hue: hue)
        case .cyber: drawRain(in: context, hue: hue)
        case .aurora: drawAurora(in: context, hue: hue)
        case .audio: drawSpectrum(in: context, hue: hue)
        case .christmas: snow.render(in: context)
        }
        for spark in sparks {
            let color = color(hue + spark.hue, light: 0.78, alpha: spark.life)
            dot(spark.position, radius: spark.size * spark.life, color: color, in: context)
        }
        for ripple in ripples {
            let radius = 6 + ripple.age * 4.2
            let color = color(hue, light: 0.75, alpha: 0.9 - ripple.age * 0.022)
            context.saveGState()
            shadow(color, in: context)
            context.setStrokeColor(color)
            context.setLineWidth(2)
            context.strokeEllipse(in: circle(at: ripple.position, radius: radius))
            context.restoreGState()
        }
    }

    private func drawPetals(in context: CGContext, hue: CGFloat) {
        for particle in particles.prefix(particleCount) {
            let size = particle.size
            let pink = color(hue + particle.hue, light: 0.69, alpha: 0.8)
            context.saveGState()
            context.translateBy(x: particle.position.x, y: particle.position.y)
            context.rotate(by: particle.angle)
            shadow(pink, in: context)
            context.setFillColor(color(hue + particle.hue, light: 0.78, alpha: 0.82))
            context.beginPath()
            context.move(to: CGPoint(x: 0, y: -size))
            context.addCurve(to: CGPoint(x: 0, y: size * 1.3),
                             control1: CGPoint(x: size * 1.3, y: -size * 0.6),
                             control2: CGPoint(x: size * 1.1, y: size))
            context.addCurve(to: CGPoint(x: 0, y: -size),
                             control1: CGPoint(x: -size * 1.1, y: size),
                             control2: CGPoint(x: -size * 1.3, y: -size * 0.6))
            context.fillPath()
            context.restoreGState()
        }
    }

    private func drawRain(in context: CGContext, hue: CGFloat) {
        for (index, particle) in particles.prefix(particleCount).enumerated() {
            let point = particle.position
            let hue = hue + (index.isMultiple(of: 3) ? 115 : 0)
            let tint = color(hue, light: 0.65, alpha: 0.85)
            let start = CGPoint(x: point.x, y: point.y - particle.length)
            context.saveGState()
            context.clip(to: CGRect(x: point.x - 0.8, y: start.y, width: 1.6, height: particle.length))
            gradient([color(hue, light: 0.60, alpha: 0), tint], from: start, to: point, in: context)
            context.restoreGState()
            dot(point, radius: 0.95, color: tint, in: context)
        }
    }

    private func drawAurora(in context: CGContext, hue: CGFloat) {
        let size = bounds.size
        for wave in 0..<3 {
            let layer = CGFloat(wave)
            let colorHue = hue + layer * 35
            func height(at x: CGFloat) -> CGFloat {
                size.height * (0.28 + layer * 0.08)
                    + sin(x * 0.003 + tick + layer * 1.4) * 55
                    + cos(x * 0.006 - tick * 0.7) * 25
            }
            context.saveGState()
            context.beginPath()
            context.move(to: CGPoint(x: 0, y: height(at: 0)))
            for x in stride(from: CGFloat(20), to: size.width, by: 20) {
                context.addLine(to: CGPoint(x: x, y: height(at: x)))
            }
            context.addLine(to: CGPoint(x: size.width, y: height(at: size.width)))
            context.addLine(to: CGPoint(x: size.width, y: size.height))
            context.addLine(to: CGPoint(x: 0, y: size.height))
            context.closePath()
            context.clip()
            gradient([color(colorHue, light: 0.55, alpha: 0),
                      color(colorHue, light: 0.60, alpha: 0.08 + state.glow * 0.0009),
                      color(colorHue + 50, light: 0.55, alpha: 0)],
                     from: CGPoint(x: 0, y: size.height * 0.15),
                     to: CGPoint(x: size.width, y: size.height * 0.65), in: context)
            context.restoreGState()
        }
        for (index, particle) in particles.prefix(particleCount).enumerated() {
            let point = particle.position
            let tint = hue + particle.hue
            for other in particles[(index + 1)..<particleCount] {
                let dx = point.x - other.position.x
                let dy = point.y - other.position.y
                let square = dx * dx + dy * dy
                guard square < 105 * 105 else { continue }
                context.setStrokeColor(color(tint, light: 0.7, alpha: (1 - sqrt(square) / 105) * 0.25))
                context.setLineWidth(0.8)
                context.strokeLineSegments(between: [point, other.position])
            }
            dot(point, radius: particle.size * 0.55, color: color(tint, light: 0.75, alpha: 0.85), in: context)
        }
    }

    private func drawSpectrum(in context: CGContext, hue: CGFloat) {
        let width = bounds.width
        let height = bounds.height
        let center = CGPoint(x: width * 0.36, y: height * 0.48)
        let radius = min(width, height) * 0.16
        let bars = max(36, Int(state.density * 0.96))
        context.saveGState()
        context.setLineWidth(3)
        context.setLineCap(.round)
        for index in 0..<bars {
            let n = CGFloat(index)
            let fraction = n / CGFloat(bars)
            let angle = fraction * .pi * 2 - .pi / 2
            let wave = sin(n * 0.35 + tick * 3.5) * 0.5 + cos(n * 0.18 - tick * 2.2) * 0.5
            let amplitude = max(6, (wave + 1) * 38 * (0.5 + state.glow * 0.007))
            let tint = color(hue + fraction * 90, light: 0.68, alpha: 0.9)
            shadow(tint, in: context)
            context.setStrokeColor(tint)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            let end = CGPoint(x: start.x + cos(angle) * amplitude, y: start.y + sin(angle) * amplitude)
            context.strokeLineSegments(between: [start, end])
        }
        context.restoreGState()
        let barWidth = width / 64
        for index in 0..<64 {
            let n = CGFloat(index)
            let wave = abs(sin(n * 0.22 + tick * 3)) * abs(cos(n * 0.09 - tick * 1.8))
            let barHeight = 12 + wave * 130 * (state.density / 100 + 0.3)
            context.setFillColor(color(hue + n * 1.8, light: 0.62, alpha: 0.45))
            context.fill(CGRect(x: n * barWidth + 2, y: height - barHeight,
                                width: max(2, barWidth - 4), height: barHeight))
        }
    }

    private func dot(_ point: CGPoint, radius: CGFloat, color: CGColor, in context: CGContext) {
        context.saveGState()
        shadow(color, in: context)
        context.setFillColor(color)
        context.fillEllipse(in: circle(at: point, radius: radius))
        context.restoreGState()
    }

    private func circle(at point: CGPoint, radius: CGFloat) -> CGRect {
        CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
    }

    private func shadow(_ color: CGColor, in context: CGContext) {
        guard state.glow > 0 else { return }
        context.setShadow(offset: .zero, blur: state.glow * 0.15, color: color.copy(alpha: 0.8))
    }

    private func gradient(_ colors: [CGColor], from: CGPoint, to: CGPoint, in context: CGContext) {
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                     colors: colors as CFArray, locations: nil) {
            context.drawLinearGradient(gradient, start: from, end: to,
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    private func color(_ hue: CGFloat, light: CGFloat, alpha: CGFloat) -> CGColor {
        NSColor(hueDegrees: hue, saturation: 0.9, lightness: light, alpha: alpha).cgColor
    }
}

extension NSColor {
    convenience init(hueDegrees: CGFloat, saturation: CGFloat, lightness: CGFloat, alpha: CGFloat = 1) {
        let hue = (hueDegrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let brightness = lightness + saturation * min(lightness, 1 - lightness)
        let vividness = brightness == 0 ? 0 : 2 * (1 - lightness / brightness)
        self.init(hue: hue / 360, saturation: vividness, brightness: brightness, alpha: alpha)
    }
}
