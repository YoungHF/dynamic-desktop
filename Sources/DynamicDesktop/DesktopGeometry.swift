import AppKit

protocol DesktopGeometry {
    func ledges(in screen: CGRect) -> [Ledge]
}

struct Ledge {
    let id: UInt32
    let rect: CGRect
    var dock = false
}

final class MacGeometry: DesktopGeometry {
    private let dockPreferences = UserDefaults(suiteName: "com.apple.dock")
    private var edgeEnteredAt: TimeInterval?
    private var dockVisibleUntil: TimeInterval = 0

    func ledges(in screen: CGRect) -> [Ledge] {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly,
                                                  kCGNullWindowID) as? [[String: Any]] ?? []
        let pid = ProcessInfo.processInfo.processIdentifier
        let dockPIDs = Set(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
            .map(\.processIdentifier))
        var result: [Ledge] = windows.compactMap { window in
            guard let id = window[kCGWindowNumber as String] as? UInt32,
                  let data = window[kCGWindowBounds as String] as? [String: CGFloat],
                  let box = CGRect(dictionaryRepresentation: data as CFDictionary),
                  box.intersects(screen), box.minY >= screen.minY,
                  window[kCGWindowOwnerPID as String] as? Int32 != pid else { return nil }
            let layer = window[kCGWindowLayer as String] as? Int ?? -1
            let ownerPID = window[kCGWindowOwnerPID as String] as? Int32
            let isDockOwner = window[kCGWindowOwnerName as String] as? String == "Dock"
                || ownerPID.map(dockPIDs.contains) == true
            let dock = isDockOwner && layer == Int(CGWindowLevelForKey(.dockWindow))
            guard (dock || layer == 0), box.width > 60, box.height > 22,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { return nil }
            return Ledge(id: id, rect: box.offsetBy(dx: -screen.minX, dy: -screen.minY), dock: dock)
        }
        let hasBottomDock = result.contains {
            $0.dock && $0.rect.width > $0.rect.height
                && $0.rect.maxY >= screen.height - 32 && $0.rect.midY > screen.height / 2
        }
        if !hasBottomDock,
           let primary = NSScreen.screens.first,
           let display = NSScreen.screens.first(where: {
               $0.frame.minX == screen.minX && primary.frame.maxY - $0.frame.maxY == screen.minY
           }) {
            let reserved = display.visibleFrame.minY - display.frame.minY
            let orientation = dockPreferences?.string(forKey: "orientation") ?? "bottom"
            if orientation == "bottom" {
                let configuredSize = dockPreferences?.double(forKey: "tilesize") ?? 0
                let tile = configuredSize > 0 ? configuredSize : 48
                let height = reserved >= 20 ? reserved : min(165, tile + 17)
                let apps = dockPreferences?.array(forKey: "persistent-apps")?.count ?? 10
                let extras = dockPreferences?.array(forKey: "persistent-others")?.count ?? 2
                let recent = dockPreferences?.array(forKey: "recent-apps")?.count ?? 0
                let width = min(screen.width, CGFloat(apps + extras + recent + 1) * (tile + 7) + 32)
                let gap = min(7, height / 5)
                let frame = CGRect(x: (screen.width - width) / 2, y: screen.height - height,
                                   width: width, height: height - gap)
                let automatic = dockPreferences?.bool(forKey: "autohide") ?? false
                let visible = automatic ? autoHiddenDockIsVisible(on: display, frame: frame) : reserved >= 20
                if visible { result.append(Ledge(id: UInt32.max - 1, rect: frame, dock: true)) }
            }
        }
        return result
    }

    private func autoHiddenDockIsVisible(on display: NSScreen, frame: CGRect) -> Bool {
        let pointer = NSEvent.mouseLocation
        let point = CGPoint(x: pointer.x - display.frame.minX, y: display.frame.maxY - pointer.y)
        let height = display.frame.height
        let withinDisplay = (0..<display.frame.width).contains(point.x)
        let atEdge = withinDisplay && point.y >= height - 3 && point.y <= height + 1
        let now = ProcessInfo.processInfo.systemUptime
        if atEdge {
            if edgeEnteredAt == nil { edgeEnteredAt = now }
        } else {
            edgeEnteredAt = nil
        }
        let delay = dockPreferences?.object(forKey: "autohide-delay") == nil
            ? 0.35 : max(0, dockPreferences?.double(forKey: "autohide-delay") ?? 0)
        let linger = dockPreferences?.object(forKey: "autohide-time-modifier") == nil
            ? 0.22 : max(0.08, dockPreferences?.double(forKey: "autohide-time-modifier") ?? 0)
        let hovered = withinDisplay && point.y <= height + 1
            && point.x >= frame.minX - 18 && point.x <= frame.maxX + 18
            && point.y >= frame.minY - 18
        if let entered = edgeEnteredAt, now - entered >= delay {
            dockVisibleUntil = now + linger
        } else if hovered && now < dockVisibleUntil {
            dockVisibleUntil = now + linger
        }
        return now < dockVisibleUntil
    }

}

