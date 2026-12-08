import SwiftUI

enum AuroraScene: String, CaseIterable, Identifiable {
    case sakura, cyber, aurora, audio, christmas

    var id: Self { self }

    var title: String {
        switch self {
        case .sakura: return "樱花纷飞"
        case .cyber: return "赛博霓虹雨"
        case .aurora: return "极光星尘"
        case .audio: return "桌面音频频谱"
        case .christmas: return "圣诞暖夜"
        }
    }

    var subtitle: String {
        switch self {
        case .sakura: return "柔和粉色花瓣随微风摇曳飘落"
        case .cyber: return "高对比青紫流光数字雨幕"
        case .aurora: return "北极光波浪与星轨引力连线"
        case .audio: return "环形声波与底部律动均衡器"
        case .christmas: return "冰蓝雪晶、暖金彩灯与驯鹿雪橇"
        }
    }

    var icon: String {
        switch self {
        case .sakura: return "flower"
        case .cyber: return "cloud"
        case .aurora: return "sparkles"
        case .audio: return "waveform"
        case .christmas: return "snowflake"
        }
    }

    var accent: UInt32 {
        switch self {
        case .sakura: return 0xf472b6
        case .cyber: return 0x22d3ee
        case .aurora: return 0x34d399
        case .audio: return 0xa78bfa
        case .christmas: return 0xfbbf24
        }
    }

    var cardColors: (UInt32, UInt32) {
        switch self {
        case .sakura: return (0x2d213c, 0x271c3b)
        case .cyber: return (0x152a3a, 0x26213e)
        case .aurora: return (0x172f35, 0x1f223e)
        case .audio: return (0x21203f, 0x2e2033)
        case .christmas: return (0x182e3d, 0x30263a)
        }
    }

    var hue: CGFloat {
        switch self {
        case .sakura: return 340
        case .cyber: return 190
        case .aurora: return 155
        case .audio: return 265
        case .christmas: return 35
        }
    }
}

enum AuroraMode {
    case console, pill, pure
}

enum AuroraTab: String, CaseIterable {
    case all = "全部特效"
    case particles = "氛围粒子"
    case cursor = "鼠标交互"
    case audio = "音频律动"

    var presets: [AuroraScene] {
        switch self {
        case .all: return AuroraScene.allCases
        case .particles: return [.sakura, .cyber, .aurora, .christmas]
        case .cursor: return []
        case .audio: return [.audio]
        }
    }
}

enum AuroraTint: String, CaseIterable {
    case original = "默认原色"
    case pink = "樱花粉"
    case cyan = "赛博青"
    case green = "极光绿"
    case purple = "电光紫"
    case gold = "落日金"

    var hue: CGFloat? {
        switch self {
        case .original: return nil
        case .pink: return 340
        case .cyan: return 185
        case .green: return 150
        case .purple: return 270
        case .gold: return 35
        }
    }

    var colors: [Color] {
        switch self {
        case .original: return [Color(hex: 0xf472b6), Color(hex: 0x22d3ee), Color(hex: 0x34d399)]
        case .pink: return [Color(hex: 0xc35b90)]
        case .cyan: return [Color(hex: 0x20a4b9)]
        case .green: return [Color(hex: 0x2ca581)]
        case .purple: return [Color(hex: 0x8443c4)]
        case .gold: return [Color(hex: 0xc99b2b)]
        }
    }
}

final class AuroraState: ObservableObject {
    @Published var scene: AuroraScene = .sakura
    @Published var mode: AuroraMode = .console
    @Published var tab: AuroraTab = .all
    @Published var playing = true
    @Published var trail = true
    @Published var ripple = true
    @Published var density = 65.0
    @Published var speed = 1.2
    @Published var glow = 75.0
    @Published var tint: AuroraTint = .original
    @Published var fps = 0
    @Published var memory = "— MB"
    @Published var sceneMenu = false

    func select(_ preset: AuroraScene) {
        scene = preset
        playing = true
    }

    func reset() {
        density = 65
        speed = 1.2
        glow = 75
        tint = .original
        trail = true
        ripple = true
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}
