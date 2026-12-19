//
//  SoftwareDimmingOverlay.swift
//  boringNotch
//
//  Software dimming below the panel's hardware minimum. A click-through black
//  window over the built-in display fades in steps; the last step is fully
//  opaque ("off") so the backlight is never toggled and nothing flickers.
//

import AppKit

@MainActor
final class SoftwareDimmingOverlay {
    static let shared = SoftwareDimmingOverlay()

    /// Overlay opacity per level. 0 = none, last = screen visually off.
    static let levelAlphas: [CGFloat] = [0, 0.45, 0.75, 1.0]
    static var maxLevel: Int { levelAlphas.count - 1 }

    private(set) var level: Int = 0
    private var window: NSWindow?

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }
    }

    func setLevel(_ newLevel: Int) {
        let clamped = max(0, min(Self.maxLevel, newLevel))
        guard clamped != level || (clamped > 0 && window == nil) else { return }
        level = clamped
        let alpha = Self.levelAlphas[clamped]

        if clamped > 0 {
            let win = window ?? makeWindow()
            window = win
            reposition()
            if !win.isVisible {
                win.alphaValue = 0
                win.orderFrontRegardless()
            }
        }
        guard let win = window else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            win.animator().alphaValue = alpha
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.level == 0, let w = self.window else { return }
                w.orderOut(nil)
            }
        })
    }

    private func targetScreen() -> NSScreen? {
        NSScreen.screens.first(where: { ExtraBrightnessSupport.isBuiltIn($0) }) ?? NSScreen.main
    }

    private func reposition() {
        guard let win = window, let screen = targetScreen() else { return }
        win.setFrame(screen.frame, display: true)
    }

    private func makeWindow() -> NSWindow {
        let frame = targetScreen()?.frame ?? .zero
        let win = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        win.isOpaque = false
        win.backgroundColor = .black
        win.ignoresMouseEvents = true
        win.hasShadow = false
        win.isReleasedWhenClosed = false
        win.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        win.sharingType = .none
        return win
    }
}
