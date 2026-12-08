import SwiftUI

private let ink = Color(hex: 0xe2e8f0)
private let muted = Color(hex: 0x96a4ba)
private let lavender = Color(hex: 0x818cf8)
private let indigo = Color(hex: 0x6663f2)
private let cyan = Color(hex: 0x22d3ee)
private let magenta = Color(hex: 0xe879f9)
private let green = Color(hex: 0x34d399)
private let outline = Color.white.opacity(0.12)
private let panel = Color(hex: 0x101525)

struct AuroraStudio: View {
    @ObservedObject var state: AuroraState
    let christmasSettings: () -> Void

    var body: some View {
        GeometryReader { geometry in
            switch state.mode {
            case .console:
                console(maxHeight: geometry.size.height)
            case .pill:
                pill.frame(maxWidth: .infinity, maxHeight: .infinity)
            case .pure:
                Button { state.mode = .console } label: {
                    Label("呼出 AuroraFX 控制台", systemImage: "eye")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(panel, in: Capsule())
                        .overlay(Capsule().strokeBorder(outline))
                }
            }
        }
        .buttonStyle(.aurora)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(ink)
        .environment(\.colorScheme, .dark)
    }

    private func console(maxHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            consoleTitle
            line
            tabs
            line
            ViewThatFits(in: .vertical) {
                consoleBody.fixedSize(horizontal: false, vertical: true)
                ScrollView { consoleBody }
                    .scrollIndicators(.hidden)
            }
            .frame(maxHeight: max(1, maxHeight - 134), alignment: .top)
            line
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panel.opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.16)))
        .shadow(color: .black.opacity(0.63), radius: 27, x: 0, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("桌面特效控制台")
    }

    private var consoleTitle: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 15)).foregroundStyle(lavender)
            Text("桌面特效控制台").font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white).tracking(0.3)
            Spacer()
            if state.scene == .christmas {
                Button(action: christmasSettings) {
                    Text("圣诞设置")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 8)
                        .frame(height: 26)
                        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            playButton()
            toolButton("重置参数", icon: "arrow.counterclockwise") { state.reset() }
            toolButton("收起为灵动胶囊", icon: "arrow.down.right.and.arrow.up.left") { state.mode = .pill }
        }
        .padding(.horizontal, 16)
        .frame(height: 51)
        .background(.white.opacity(0.02))
    }

    private var tabs: some View {
        HStack(spacing: 5) {
            ForEach(AuroraTab.allCases, id: \.self) { tab in
                Button { state.tab = tab } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.tab == tab ? .white : muted)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(state.tab == tab ? .white.opacity(0.14) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8))
                }
                .accessibilityAddTraits(state.tab == tab ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 44)
    }

    private var consoleBody: some View {
        VStack(spacing: 16) {
            if !state.tab.presets.isEmpty { scenePicker }
            if state.tab == .all || state.tab == .cursor { interactions }
            parameters
        }
        .padding(16)
    }

    private var scenePicker: some View {
        VStack(spacing: 8) {
            HStack {
                Text("选择背景场景特效")
                Spacer()
                Button { state.sceneMenu.toggle() } label: {
                    HStack(spacing: 4) {
                        Text(state.scene.title)
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .semibold))
                    }
                    .foregroundStyle(lavender)
                }
                .accessibilityLabel("切换背景场景，当前为\(state.scene.title)")
                .help("切换背景场景，包括圣诞暖夜")
                .popover(isPresented: $state.sceneMenu, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(AuroraScene.allCases) { scene in
                            Button {
                                state.select(scene)
                                state.sceneMenu = false
                            } label: {
                                HStack {
                                    PresetIcon(name: scene.icon).foregroundStyle(Color(hex: scene.accent))
                                    Text(scene.title)
                                    Spacer()
                                    if state.scene == scene { Image(systemName: "checkmark").foregroundStyle(lavender) }
                                }
                                .padding(.horizontal, 8)
                                .frame(height: 29)
                                .contentShape(Rectangle())
                            }
                        }
                    }
                    .frame(width: 170)
                    .padding(8)
                    .buttonStyle(.aurora)
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(muted)
            .frame(height: 16)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(state.tab.presets) { preset in
                    presetCard(preset)
                }
            }
        }
    }

    private func presetCard(_ preset: AuroraScene) -> some View {
        let selected = state.scene == preset
        let shape = RoundedRectangle(cornerRadius: 12)
        return Button { state.select(preset) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    PresetIcon(name: preset.icon)
                        .foregroundStyle(Color(hex: preset.accent))
                        .frame(width: 29, height: 29)
                        .background(Color(hex: 0x070b1a).opacity(0.64), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(outline))
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 16, height: 16)
                            .background(indigo, in: Circle())
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.title).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    Text(preset.subtitle).font(.system(size: 10, weight: .medium))
                        .foregroundStyle(ink.opacity(0.72)).lineLimit(1)
                }
            }
            .padding(.horizontal, 13)
            .frame(height: 97)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(LinearGradient(colors: [Color(hex: preset.cardColors.0), Color(hex: preset.cardColors.1)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                if selected { shape.fill(indigo.opacity(0.12)) }
            }
            .overlay(shape.strokeBorder(selected ? lavender : outline))
            .shadow(color: selected ? indigo.opacity(0.18) : .clear, radius: 12)
        }
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var interactions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("指针与点击实时反馈")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(muted)
                .frame(height: 16)
            HStack(spacing: 10) {
                interaction("鼠标光尘拖尾", icon: "sparkles", color: cyan, enabled: $state.trail)
                interaction("点击波纹扩散", icon: "dot.radiowaves.left.and.right", color: magenta, enabled: $state.ripple)
            }
        }
    }

    private func interaction(_ title: String, icon: String, color: Color, enabled: Binding<Bool>) -> some View {
        let active = enabled.wrappedValue
        let shape = RoundedRectangle(cornerRadius: 12)
        return Button { enabled.wrappedValue.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 13)).foregroundStyle(color)
                Text(title).foregroundStyle(active ? .white : muted).lineLimit(1)
                Spacer(minLength: 3)
                Circle().fill(active ? color : muted.opacity(0.35))
                    .frame(width: 8, height: 8)
                    .shadow(color: active ? color.opacity(0.9) : .clear, radius: 5)
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(active ? color.opacity(0.075) : .white.opacity(0.03), in: shape)
            .overlay(shape.strokeBorder(active ? color.opacity(0.55) : outline))
        }
        .accessibilityValue(active ? "已开启" : "已关闭")
    }

    private var parameters: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Image(systemName: "slider.vertical.3").foregroundStyle(lavender)
                Text("实时渲染参数调节").fontWeight(.bold)
                Spacer()
                Text("所见即所得").font(.system(size: 10)).foregroundStyle(muted)
            }
            .frame(height: 17)
            parameter(state.scene == .christmas ? "雪花粒子密度" : "粒子数量密度", value: $state.density, range: 10...100, step: 1,
                      display: "\(Int(state.density))%")
            parameter("物理运动速率", value: $state.speed, range: 0.2...3, step: 0.1,
                      display: String(format: "%.1fx", state.speed))
            parameter(state.scene == .christmas ? "雪景辉光强度" : "霓虹辉光强度", value: $state.glow, range: 0...100, step: 1,
                      display: "\(Int(state.glow))%")
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("主题光效色调")
                    Spacer()
                    Text(state.tint.rawValue).foregroundStyle(muted)
                }
                .font(.system(size: 11, weight: .medium))
                HStack(spacing: 8) {
                    ForEach(AuroraTint.allCases, id: \.self) { tint in
                        Button { state.tint = tint } label: {
                            Circle()
                                .fill(LinearGradient(colors: tint.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 24, height: 24)
                                .overlay(Circle().strokeBorder(state.tint == tint ? .white : .white.opacity(0.2)))
                                .overlay(Circle().strokeBorder(lavender.opacity(0.68), lineWidth: 2)
                                    .padding(-2).opacity(state.tint == tint ? 1 : 0))
                        }
                        .help(tint.rawValue)
                        .accessibilityLabel(tint.rawValue)
                        .accessibilityAddTraits(state.tint == tint ? [.isSelected] : [])
                    }
                }
            }
            .padding(.top, 9)
        }
        .padding(15)
        .background(Color(hex: 0x090e1f), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(outline))
    }

    private func parameter(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                           step: Double, display: String) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(display).font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xa5b4fc))
            }
            .font(.system(size: 11, weight: .medium))
            AuroraSlider(value: value, range: range, step: step, title: title, display: display)
        }
        .frame(height: 40, alignment: .top)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Image(systemName: "bolt")
                fpsLabel
            }
            .foregroundStyle(green)
            HStack(spacing: 4) {
                Image(systemName: "cpu").foregroundStyle(lavender)
                Text("GPU —")
            }
            .help("当前渲染器未提供 GPU 使用率")
            Spacer()
            Text(state.memory)
        }
        .foregroundStyle(muted)
        .font(.system(size: 11, weight: .medium, design: .monospaced))
        .padding(.horizontal, 16)
        .frame(height: 36)
        .background(Color(hex: 0x070b1a))
    }

    private var pill: some View {
        HStack(spacing: 9) {
            HStack(spacing: 3) {
                ForEach(AuroraScene.allCases) { scene in
                    Button { state.select(scene) } label: {
                        PresetIcon(name: scene.icon)
                            .foregroundStyle(state.scene == scene ? .white : muted)
                            .frame(width: 32, height: 32)
                            .background(state.scene == scene ? indigo : .clear, in: Circle())
                    }
                    .help(scene.title)
                    .accessibilityLabel(scene.title)
                    .accessibilityAddTraits(state.scene == scene ? [.isSelected] : [])
                }
            }
            Rectangle().fill(outline).frame(width: 1, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.scene.title).foregroundStyle(.white)
                fpsLabel.foregroundStyle(green)
            }
            .font(.system(size: 10, weight: .semibold))
            playButton(round: true)
            toolButton("纯净桌面", icon: "eye.slash", round: true) { state.mode = .pure }
            Button { state.mode = .console } label: {
                Label("展开面板", systemImage: "arrow.up.left.and.arrow.down.right")
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(indigo, in: Capsule())
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 8)
        .background(panel, in: Capsule())
        .overlay(Capsule().strokeBorder(outline))
        .shadow(color: .black.opacity(0.65), radius: 18, y: 8)
    }

    private var fpsLabel: some View {
        Text("\(state.playing ? state.fps : 0) FPS").monospaced()
    }

    private var line: some View { Rectangle().fill(outline).frame(height: 1) }

    private func playButton(round: Bool = false) -> some View {
        toolButton(state.playing ? "暂停特效" : "恢复特效", icon: state.playing ? "pause" : "play", round: round) {
            state.playing.toggle()
        }
    }

    private func toolButton(_ title: String, icon: String, round: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: round ? 13 : 8))
        }
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct AuroraSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let title: String
    let display: String

    var body: some View {
        GeometryReader { geometry in
            let travel = max(1, geometry.size.width - 24)
            let progress = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x1e293b)).frame(height: 6)
                Capsule().fill(.white).frame(width: 24, height: 16)
                    .offset(x: travel * progress)
            }
            .frame(height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                let fraction = min(1, max(0, (event.location.x - 12) / travel))
                let scaled = fraction * (range.upperBound - range.lowerBound)
                value = min(range.upperBound, range.lowerBound + (scaled / step).rounded() * step)
            })
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(display)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
}

private struct PresetIcon: View {
    let name: String

    var body: some View {
        Group {
            switch name {
            case "flower":
                Canvas { context, _ in
                    var flower = Path()
                    for center in [CGPoint(x: 5.8, y: 3.6), CGPoint(x: 10.2, y: 3.6),
                                   CGPoint(x: 5.8, y: 8), CGPoint(x: 10.2, y: 8)] {
                        flower.addEllipse(in: CGRect(x: center.x - 2.15, y: center.y - 2.15, width: 4.3, height: 4.3))
                    }
                    flower.move(to: CGPoint(x: 8, y: 10))
                    flower.addLine(to: CGPoint(x: 8, y: 15))
                    flower.addQuadCurve(to: CGPoint(x: 2.5, y: 11.7), control: CGPoint(x: 3.5, y: 15))
                    flower.addQuadCurve(to: CGPoint(x: 8, y: 14.6), control: CGPoint(x: 5.5, y: 11.3))
                    flower.addQuadCurve(to: CGPoint(x: 13.5, y: 11.7), control: CGPoint(x: 10.5, y: 11.3))
                    flower.addQuadCurve(to: CGPoint(x: 8, y: 15), control: CGPoint(x: 12.5, y: 15))
                    context.stroke(flower, with: .foreground, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                }
            case "cloud":
                Image(systemName: "cloud.rain")
            default:
                Image(systemName: name)
            }
        }
        .font(.system(size: 15, weight: .medium))
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}

private struct AuroraButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.68 : 1)
    }
}

private extension ButtonStyle where Self == AuroraButtonStyle {
    static var aurora: AuroraButtonStyle { AuroraButtonStyle() }
}
