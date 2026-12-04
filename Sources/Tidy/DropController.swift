import AppKit
import SwiftUI
import TidyCore

func fileURLs(_ pasteboard: NSPasteboard) -> [URL] {
    pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
}

/// Watches for file drags anywhere and parks the wheel in the top-right corner.
@MainActor
final class DropController {
    private let model = WheelModel()
    private let app: AppModel
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private var seen = NSPasteboard(name: .drag).changeCount
    private var monitor: Any?
    private var watcher: Timer?
    private var urls: [URL] = []

    init(app: AppModel) {
        self.app = app
        // Top right, not bottom right: a drag into a hot corner (often Quick Note) would fire it.
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let view = DropView()
        view.controller = self
        let host = NSHostingView(rootView: WheelView(model: model))
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        view.addSubview(host)
        panel.contentView = view
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            MainActor.assumeIsolated { self?.dragMoved() }
        }
    }

    private func dragMoved() {
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != seen else { return }
        seen = pasteboard.changeCount
        let files = fileURLs(pasteboard)
        if !files.isEmpty { show(files) }
    }

    func show(_ files: [URL], preview: Bool = false) {
        guard !model.working else { return }
        urls = files
        model.toast = nil
        model.hit = .outside
        model.targets = Converter.actions(for: files)
        model.scan = files.contains(where: Converter.isScan)
        model.fileLabel = (files.count == 1 ? files[0].lastPathComponent : "\(files.count) files")
            + (model.scan ? " · scan, text read with OCR" : "")

        let mouse = NSEvent.mouseLocation
        let screen = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let size = WheelView.size
        panel.setFrame(NSRect(x: screen.maxX - size.width - 12, y: screen.maxY - size.height - 4,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        watcher?.invalidate()
        if preview { return }  // click to close
        // Drag sessions swallow mouse-up events, so poll the button instead.
        watcher = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] timer in
            guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
            timer.invalidate()
            MainActor.assumeIsolated { self?.hide(after: 0.25) }
        }
    }

    private func hide(after delay: TimeInterval) {
        let drag = seen
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
            if drag == seen && !model.working && (model.toast == nil || delay > 1) { panel.orderOut(nil) }
        }
    }

    func dismiss() {
        watcher?.invalidate()
        panel.orderOut(nil)
    }

    // MARK: drag destination

    func entered(_ files: [URL]) {
        guard !model.working, !files.isEmpty else { return }
        if files != urls || !panel.isVisible { show(files) }
        model.toast = nil
    }

    func moved(to point: NSPoint, in view: NSView) -> Bool {
        guard !model.working else { return false }
        // The dial is the square at the top of the panel; the file name sits under it.
        let hit = Wheel.hit(dx: point.x - view.bounds.midX, dy: point.y - (view.bounds.maxY - view.bounds.width / 2),
                            slices: model.targets.count)
        if hit != model.hit {
            model.hit = hit
            if isLive(hit) { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        }
        return isLive(hit)
    }

    /// Empty slots and the cancel zone accept nothing.
    private func isLive(_ hit: WheelHit) -> Bool {
        switch hit {
        case .center: true
        case .slice(let index): model.targets.indices.contains(index)
        case .outside: false
        }
    }

    func exited() {
        if !model.working { model.hit = .outside }
    }

    func dropped() -> Bool {
        let hit = model.hit
        let files = urls
        let action: DropAction?
        switch hit {
        case .outside: dismiss(); return false
        case .center: action = nil
        case .slice(let index):
            guard model.targets.indices.contains(index) else { dismiss(); return false }
            action = model.targets[index]
        }
        watcher?.invalidate()
        model.working = true
        // Let the drag session finish before doing the work.
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            if let action { await perform(action, on: files) } else { organize(files) }
        }
        return true
    }

    private func perform(_ action: DropAction, on files: [URL]) async {
        let (made, failure) = await Converter.perform(action, on: files)
        let problem = failure?.localizedDescription
        if !made.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(made) }
        let done = made.count == 1 ? "\(made[0].lastPathComponent) ready" : "\(made.count) files ready"
        finish(problem.map { made.isEmpty ? $0 : "\(done). Some failed: \($0)" } ?? done)
    }

    func organize(_ files: [URL]) {
        // Icon drops arrive here without the pill being up.
        if !panel.isVisible { show(files); watcher?.invalidate() }
        do {
            let plan = try Planner.planDrop(files)
            if plan.isEmpty { return finish("Already where it belongs") }
            let result = try app.mover.apply(plan)
            app.reloadHistory()
            if result.moved == 0 { finish("Couldn't move that") }
            else if plan.count == 1 { finish("Moved to \(plan[0].category.title). Undo from the menu bar.") }
            else { finish("Moved \(result.moved) items. Undo from the menu bar.") }
        } catch let refusal as Refusal {
            finish(refusal.reason)
        } catch {
            finish("Couldn't move that")
        }
    }

    private func finish(_ message: String) {
        model.working = false
        model.toast = message
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        hide(after: 2.6)
    }
}

final class DropView: NSView {
    weak var controller: DropController?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    private func operation(_ sender: NSDraggingInfo, accept: Bool) -> NSDragOperation {
        // .copy/.generic so the source app never deletes or moves the file itself.
        guard accept else { return [] }
        return sender.draggingSourceOperationMask.contains(.copy) ? .copy : .generic
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        controller?.entered(fileURLs(sender.draggingPasteboard))
        return draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let point = convert(sender.draggingLocation, from: nil)
        return operation(sender, accept: controller?.moved(to: point, in: self) ?? false)
    }

    override func mouseDown(with event: NSEvent) { controller?.dismiss() }
    override func draggingExited(_ sender: NSDraggingInfo?) { controller?.exited() }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { controller?.dropped() ?? false }
}

/// Sits on top of the menu-bar button so files can be dropped on the icon; clicks pass through.
final class IconDropView: NSView {
    var onDrop: ([URL]) -> Void = { _ in }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
        autoresizingMask = [.width, .height]
    }
    required init?(coder: NSCoder) { fatalError() }

    override func mouseDown(with event: NSEvent) { superview?.mouseDown(with: event) }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingSourceOperationMask.contains(.copy) ? .copy : .generic
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = fileURLs(sender.draggingPasteboard)
        if files.isEmpty { return false }
        DispatchQueue.main.async { self.onDrop(files) }
        return true
    }
}
