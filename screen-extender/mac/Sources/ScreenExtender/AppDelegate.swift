import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let statusLine = NSMenuItem(title: "Off", action: nil, keyEquivalent: "")
    private let toggleItem = NSMenuItem(title: "Start Extra Screen", action: #selector(toggle), keyEquivalent: "")
    private let session = StreamSession()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setIcon(active: false)

        let menu = NSMenu()
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        session.onStatus = { [weak self] text, active in
            DispatchQueue.main.async {
                guard let self else { return }
                self.statusLine.title = text
                self.setIcon(active: active)
                self.toggleItem.title = self.session.isRunning ? "Stop Extra Screen" : "Start Extra Screen"
            }
        }
    }

    @objc private func toggle() {
        if session.isRunning { session.stop() } else { session.start() }
        toggleItem.title = session.isRunning ? "Stop Extra Screen" : "Start Extra Screen"
    }

    func applicationWillTerminate(_ notification: Notification) {
        session.stop()
    }

    private func setIcon(active: Bool) {
        let name = active ? "display.2" : "display"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Extra Screen")
        image?.isTemplate = true
        statusItem.button?.image = image
    }
}
