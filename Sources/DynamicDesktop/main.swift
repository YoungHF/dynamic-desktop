import AppKit
import AVFoundation
import UniformTypeIdentifiers
import SwiftUI
import Combine

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let overlayLevel = Int(max(CGWindowLevelForKey(.dockWindow),
                                               CGWindowLevelForKey(.mainMenuWindow))) + 1
    private var windows: [NSWindow] = []
    private var canvases: [AuroraCanvasView] = []
    var scenes: [Scene] = []
    var controls: NSWindow?
    private var studioWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private let studio = AuroraState()
    private var modeChanges: AnyCancellable?
    var music: AVAudioPlayer?
    var bells: AVAudioPlayer?
    var timer: Timer?
    var saver: NSWindow?
    var values: [ObjectIdentifier: (Scene) -> Void] = [:]
    var actions: [ObjectIdentifier: (NSControl) -> Void] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenus()
        rebuildDisplays()
        showStudio()
        modeChanges = studio.$mode.removeDuplicates().dropFirst().sink { [weak self] mode in
            self?.positionStudio(mode: mode)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.renderDesktop()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    private func renderDesktop() {
        let now = ProcessInfo.processInfo.systemUptime
        let pointer = NSEvent.mouseLocation
        let down = NSEvent.pressedMouseButtons & 1 == 1
        let overControls = [studioWindow, controls, saver].contains { window in
            guard let window, window.isVisible, !window.isMiniaturized else { return false }
            return window.frame.contains(pointer)
        }
        for canvas in canvases {
            canvas.advance(now: now, mouse: pointer, down: down, overControls: overControls)
        }
    }

    @objc func displayChanged() {
        rebuildDisplays()
        positionStudio(mode: studio.mode)
    }

    func rebuildDisplays() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        scenes.removeAll()
        canvases.removeAll()
        guard let primary = NSScreen.screens.first else { return }
        for display in NSScreen.screens {
            let scene = Scene(display: display, primaryHeight: primary.frame.maxY)
            values.values.forEach { $0(scene) }
            if display == primary { scene.chime = { [weak self] in self?.playBells() } }
            let canvas = AuroraCanvasView(state: studio, snow: scene, displayFrame: display.frame,
                                          reportsPerformance: display == primary)
            let overlay = NSWindow(contentRect: display.frame, styleMask: .borderless,
                                   backing: .buffered, defer: false)
            overlay.isOpaque = false
            overlay.backgroundColor = .clear
            overlay.hasShadow = false
            overlay.ignoresMouseEvents = true
            overlay.level = NSWindow.Level(rawValue: Self.overlayLevel)
            overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            overlay.contentView = canvas
            overlay.setFrame(display.frame, display: false)
            overlay.orderFrontRegardless()
            windows.append(overlay)
            canvases.append(canvas)
            scenes.append(scene)
        }
    }

    private func buildMenus() {
        let main = NSMenu()
        let app = NSMenuItem()
        app.submenu = controlsMenu(keyboardShortcuts: true)
        main.addItem(app)
        NSApp.mainMenu = main

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            if let icon = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "AuroraFX Studio") {
                icon.isTemplate = true
                button.image = icon
            } else {
                button.title = "AuroraFX"
            }
            button.toolTip = "AuroraFX Studio"
            button.setAccessibilityLabel("AuroraFX Studio")
        }
        item.menu = controlsMenu(keyboardShortcuts: false)
        statusItem = item
    }

    private func controlsMenu(keyboardShortcuts: Bool) -> NSMenu {
        let menu = NSMenu(title: "AuroraFX Studio")
        menu.delegate = self
        menu.addItem(withTitle: "打开控制台", action: #selector(openConsole),
                     keyEquivalent: keyboardShortcuts ? "1" : "").target = self
        if keyboardShortcuts {
            menu.addItem(withTitle: "关闭当前窗口", action: #selector(closeWindow), keyEquivalent: "w").target = self
        } else {
            menu.addItem(withTitle: "隐藏控制台", action: #selector(hideConsole), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "暂停特效", action: #selector(togglePlayback), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 AuroraFX Studio", action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: keyboardShortcuts ? "q" : "").target = NSApp
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items where item.action == #selector(togglePlayback) {
            item.title = studio.playing ? "暂停特效" : "恢复特效"
        }
    }

    @objc private func togglePlayback() { studio.playing.toggle() }

    @objc private func openConsole() {
        if studio.mode != .console { studio.mode = .console }
        showStudio()
    }

    private func showStudio() {
        if NSApp.isHidden { NSApp.unhide(nil) }
        if studioWindow == nil {
            let window = StudioWindow(contentRect: CGRect(x: 0, y: 0, width: 390, height: 766),
                                      styleMask: .borderless, backing: .buffered, defer: false)
            window.title = "AuroraFX Studio"
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.level = NSWindow.Level(rawValue: Self.overlayLevel + 1)
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            let root = AuroraStudio(state: studio) { [weak self] in self?.buildControls() }
            let hosting = NSHostingView(rootView: root)
            hosting.sizingOptions = []
            window.contentView = hosting
            studioWindow = window
        }
        positionStudio(mode: studio.mode)
        studioWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func positionStudio(mode: AuroraMode) {
        guard let window = studioWindow else { return }
        let available = (window.isVisible ? window.screen : NSScreen.main)?.visibleFrame
            ?? NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1511, height: 840)
        let frame: CGRect
        switch mode {
        case .console:
            let width = min(390, available.width - 32)
            let height = min(766, available.height - 40)
            frame = CGRect(x: available.maxX - width - 20, y: available.maxY - height - 18,
                           width: width, height: height)
        case .pill:
            let width = min(410, available.width - 32)
            frame = CGRect(x: available.midX - width / 2, y: available.minY + 16, width: width, height: 50)
        case .pure:
            frame = CGRect(x: available.maxX - 188, y: available.minY + 16, width: 168, height: 34)
        }
        window.setFrame(frame, display: true)
        window.invalidateShadow()
    }

    @objc private func closeWindow() { NSApp.keyWindow?.orderOut(nil) }

    @objc private func hideConsole() { studioWindow?.orderOut(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        windows.forEach { $0.orderOut(nil) }
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }

    func buildControls() {
        if let controls {
            controls.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 460, height: 665),
                              styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = "圣诞暖夜"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.center()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 7
        stack.edgeInsets = NSEdgeInsets(top: 17, left: 20, bottom: 17, right: 20)
        window.contentView = stack

        slider(stack, "下雪强度", 40, 950, 300, \.strength)
        slider(stack, "雪花大小", 1, 9, 3, \.flakeSize)
        slider(stack, "左右风向", -150, 150, 0, \.wind)
        slider(stack, "积雪厚度", 2, 55, 24, \.thickness)
        slider(stack, "铲雪车速度", 55, 420, 160, \.truckSpeed)
        popup(stack, "铲雪定时", ["满载自动", "1 分钟", "3 分钟", "5 分钟", "10 分钟"]) { i, scene in
            scene.interval = [0, 60, 180, 300, 600][i]
            scene.lastTruck = scene.time
        }
        popup(stack, "铲雪车涂装", ["经典黄", "圣诞红", "姜饼糖", "冰晶雪"]) { $1.truckPaint = $0 }
        popup(stack, "彩灯配色", ["圣诞", "冰蓝", "糖果", "暖金"]) { $1.palette = $0 }
        for (index, name) in ["小狗", "企鹅", "麋鹿", "姜饼人", "北极熊", "小精灵"].enumerated() {
            popup(stack, name, ["0 只", "1 只", "2 只", "3 只"], index: 1) { count, scene in
                scene.petCounts[index] = count
            }
        }
        let toggles = NSStackView(views: [
            toggle("圣诞彩灯", \.lights), toggle("圣诞树", \.trees), toggle("驯鹿雪橇", \.sleigh)
        ])
        stack.addArrangedSubview(toggles)
        stack.addArrangedSubview(NSStackView(views: [
            button("立即铲雪") { [weak self] in self?.scenes.forEach { $0.startTruck() } },
            button("雪球大炮") { [weak self] in
                self?.scenes.forEach { scene in
                    scene.items.append(Item(p: CGPoint(x: 45, y: scene.bounds.height - 34),
                                            v: CGVector(dx: 360, dy: -670)))
                }
            },
            button("八音盒") { [weak self] in self?.toggleMusic() },
            button("导入音乐") { [weak self] in self?.chooseMusic() }
        ]))
        stack.addArrangedSubview(NSStackView(views: [
            button("壁炉预览") { [weak self] in self?.showCabin() },
            button("退出") { NSApp.terminate(nil) }
        ]))
        controls = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openConsole()
        return true
    }

    func bind(_ widget: NSControl, _ run: @escaping (NSControl) -> Void) {
        widget.target = self
        widget.action = #selector(action(_:))
        actions[ObjectIdentifier(widget)] = run
    }

    @objc func action(_ sender: NSControl) { actions[ObjectIdentifier(sender)]?(sender) }

    func setting(for control: NSControl, _ update: @escaping (Scene) -> Void) {
        values[ObjectIdentifier(control)] = update
        scenes.forEach(update)
    }

    func row(_ stack: NSStackView, _ text: String, _ widget: NSView, value: NSView? = nil) {
        let title = NSTextField(labelWithString: text)
        title.widthAnchor.constraint(equalToConstant: 95).isActive = true
        var fields: [NSView] = [title, widget]
        if let value { fields.append(value) }
        let row = NSStackView(views: fields)
        row.alignment = .centerY
        stack.addArrangedSubview(row)
    }

    func slider(_ stack: NSStackView, _ title: String, _ lower: Double, _ upper: Double,
                _ initial: Double, _ path: ReferenceWritableKeyPath<Scene, Double>) {
        let slider = NSSlider(value: initial, minValue: lower, maxValue: upper, target: nil, action: nil)
        slider.isContinuous = true
        slider.widthAnchor.constraint(equalToConstant: 225).isActive = true
        let value = NSTextField(labelWithString: String(Int(initial)))
        value.widthAnchor.constraint(equalToConstant: 42).isActive = true
        row(stack, title, slider, value: value)
        bind(slider) { [weak self] control in
            let number = control.doubleValue.rounded()
            value.stringValue = String(Int(number))
            self?.setting(for: control) { $0[keyPath: path] = number }
        }
    }

    func popup(_ stack: NSStackView, _ title: String, _ choices: [String], index: Int = 0,
               _ update: @escaping (Int, Scene) -> Void) {
        let popup = NSPopUpButton()
        popup.addItems(withTitles: choices)
        popup.selectItem(at: index)
        row(stack, title, popup)
        bind(popup) { [weak self] control in
            guard let choice = (control as? NSPopUpButton)?.indexOfSelectedItem else { return }
            self?.setting(for: control) { update(choice, $0) }
        }
    }

    func toggle(_ title: String, _ key: ReferenceWritableKeyPath<Scene, Bool>) -> NSButton {
        let widget = NSButton(checkboxWithTitle: title, target: nil, action: nil)
        widget.state = .on
        bind(widget) { [weak self] control in
            let enabled = (control as? NSButton)?.state == .on
            self?.setting(for: control) { $0[keyPath: key] = enabled }
        }
        return widget
    }

    func button(_ title: String, _ run: @escaping () -> Void) -> NSButton {
        let result = NSButton(title: title, target: nil, action: nil)
        bind(result) { _ in run() }
        return result
    }

    func chooseMusic() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.mp3, .mpeg4Audio, .wav]
        picker.allowsMultipleSelection = false
        if picker.runModal() == .OK, let url = picker.url {
            do {
                let player = try AVAudioPlayer(contentsOf: url)
                music?.stop()
                music = player
                player.numberOfLoops = -1
                player.play()
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    func toggleMusic() {
        if let music {
            if music.isPlaying { music.pause() } else { music.play() }
        } else {
            music = try? AVAudioPlayer(data: tones([523, 659, 784, 698, 587, 659, 494, 523], spacing: 0.42))
            music?.numberOfLoops = -1
            music?.volume = 0.38
            music?.play()
        }
    }

    func playBells() {
        bells = try? AVAudioPlayer(data: tones([1047, 1319, 1568, 1047], spacing: 0.12))
        bells?.volume = 0.33
        bells?.play()
    }

    func tones(_ notes: [Double], spacing: Double) -> Data {
        let rate = 22_050
        let duration = Double(notes.count) * spacing + 0.8
        let count = Int(duration * Double(rate))
        var data = Data()
        func word(_ number: UInt16) { withUnsafeBytes(of: number.littleEndian) { data.append(contentsOf: $0) } }
        func long(_ number: UInt32) { withUnsafeBytes(of: number.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8)
        long(UInt32(36 + count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        long(16); word(1); word(1); long(UInt32(rate)); long(UInt32(rate * 2)); word(2); word(16)
        data.append(contentsOf: "data".utf8)
        long(UInt32(count * 2))
        for sample in 0..<count {
            let time = Double(sample) / Double(rate)
            var amplitude = 0.0
            for (index, frequency) in notes.enumerated() {
                let age = time - Double(index) * spacing
                if age >= 0 && age < 1.2 {
                    let t = 2 * Double.pi * frequency * age
                    let bell = sin(t) + 0.27 * sin(2.76 * t) + 0.16 * sin(4.12 * t)
                    amplitude += bell * min(1, age * 250) * exp(-age * 7.5) * 0.21
                }
            }
            word(UInt16(bitPattern: Int16(max(-1, min(1, amplitude)) * 32767)))
        }
        return data
    }

    func showCabin() {
        guard let display = controls?.screen ?? NSScreen.main else { return }
        if let saver { saver.orderOut(nil); self.saver = nil; return }
        let window = CabinWindow(contentRect: display.frame, styleMask: .borderless,
                                 backing: .buffered, defer: false)
        let view = Cabin(frame: CGRect(origin: .zero, size: display.frame.size))
        view.dismiss = { [weak self] in
            self?.saver?.orderOut(nil)
            self?.saver = nil
            self?.controls?.makeKeyAndOrderFront(nil)
        }
        window.contentView = view
        window.level = .screenSaver
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        saver = window
    }
}

final class StudioWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class CabinWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

final class Cabin: NSView {
    var dismiss: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) { dismiss?() }
    override func keyDown(with event: NSEvent) { dismiss?() }
    override func draw(_ dirtyRect: CGRect) {
        let width = bounds.width
        let height = bounds.height
        NSGradient(starting: NSColor(red: 0.15, green: 0.07, blue: 0.04, alpha: 1),
                   ending: NSColor(red: 0.46, green: 0.25, blue: 0.13, alpha: 1))?.draw(in: bounds, angle: 90)
        for y in stride(from: 0.0, to: height, by: 32) {
            NSColor.black.withAlphaComponent(0.19).setFill()
            CGRect(x: 0, y: y, width: width, height: 2).fill()
        }
        func symbol(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat) {
            let label = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size)])
            label.draw(at: CGPoint(x: x - label.size().width / 2, y: y))
        }
        let hearth = CGRect(x: width * 0.36, y: height * 0.13, width: width * 0.28, height: height * 0.46)
        NSColor(calibratedWhite: 0.17, alpha: 1).setFill()
        NSBezierPath(roundedRect: hearth, xRadius: 22, yRadius: 22).fill()
        NSColor.black.setFill()
        NSBezierPath(roundedRect: hearth.insetBy(dx: hearth.width * 0.14, dy: hearth.height * 0.17),
                     xRadius: 22, yRadius: 22).fill()
        symbol("🔥", x: width / 2, y: height * 0.22, size: min(height * 0.23, width * 0.17))
        symbol("🎄", x: width * 0.23, y: height * 0.12, size: height * 0.28)
        symbol("🕯️", x: width * 0.73, y: height * 0.12, size: height * 0.13)
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
