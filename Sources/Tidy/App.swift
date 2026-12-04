import AppKit
import Carbon.HIToolbox
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    private var drops: DropController!
    private var hotKey: EventHotKeyRef?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = statusItem.button!
        button.image = NSImage(systemSymbolName: "sparkles.rectangle.stack", accessibilityDescription: "Tidy")
        button.target = self
        button.action = #selector(toggle)
        let iconDrop = IconDropView(frame: button.bounds)
        iconDrop.onDrop = { [weak self] in self?.drops.organize($0) }
        button.addSubview(iconDrop)

        let host = NSHostingController(rootView: PopoverView(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient

        drops = DropController(app: model)
        registerHotKey()
        preview()
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { open() }
    }

    func open(folder: URL? = nil) {
        model.refresh(folder: folder)  // read Finder before Tidy takes focus
        guard let button = statusItem.button else { return }
        if !popover.isShown { popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            let delegate = Unmanaged<AppDelegate>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { delegate.open() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_O), UInt32(cmdKey | optionKey),
                                         EventHotKeyID(signature: 0x54494459, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr { NSLog("Tidy: could not register ⌥⌘O (%d)", status) }
    }

    /// `--folder <path>` opens the popover on a folder; `--wheel <file>…` shows the wheel. For trying the UI.
    private func preview() {
        let args = CommandLine.arguments
        guard args.count > 2 else { return }
        let urls = args.dropFirst(2).map { URL(fileURLWithPath: $0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
            if args[1] == "--folder" { popover.behavior = .applicationDefined; open(folder: urls[0]) }
            if args[1] == "--wheel" { drops.show(urls, preview: true) }
        }
    }
}
