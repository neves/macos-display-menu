import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let displayManager = DisplayManager()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var menuViewController: DisplayMenuViewController!

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?

    private var hoverOpenWorkItem: DispatchWorkItem?
    private var hoverCloseWorkItem: DispatchWorkItem?

    private var isPinnedOpen = false

    private var openOnHover: Bool {
        get {
            if UserDefaults.standard.object(forKey: "openOnHover") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "openOnHover")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "openOnHover")
            menuViewController?.setOpenOnHover(newValue)
            if !newValue {
                hoverOpenWorkItem?.cancel()
                hoverCloseWorkItem?.cancel()
            }
        }
    }

    private var isOpenAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    private func setOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            displayManager.lastError = "Open at login failed: \(error.localizedDescription)"
        }
        menuViewController?.setOpenAtLogin(isOpenAtLoginEnabled)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupPopover()
        setupMouseMonitors()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }

        let image = NSImage(systemSymbolName: "display", accessibilityDescription: "Display Sizes")
        image?.isTemplate = true
        button.image = image
        button.toolTip = "Display Sizes"
        button.target = self
        button.action = #selector(statusButtonClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = self

        menuViewController = DisplayMenuViewController(
            displayManager: displayManager,
            openOnHover: openOnHover,
            openAtLogin: isOpenAtLoginEnabled,
            onToggleOpenOnHover: { [weak self] enabled in
                self?.openOnHover = enabled
            },
            onToggleOpenAtLogin: { [weak self] enabled in
                self?.setOpenAtLogin(enabled)
            },
            onSelectPreset: { [weak self] preset in
                self?.displayManager.selectPreset(preset)
                self?.closePopover()
            },
            onQuit: {
                NSApplication.shared.terminate(nil)
            }
        )
        popover.contentViewController = menuViewController
    }

    private func setupMouseMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown]

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            let eventType = event.type
            Task { @MainActor [weak self] in
                if eventType == .mouseMoved {
                    self?.handleMouseMoved()
                } else {
                    self?.handleMouseDown()
                }
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            let eventType = event.type
            Task { @MainActor [weak self] in
                if eventType == .mouseMoved {
                    self?.handleMouseMoved()
                } else {
                    self?.handleMouseDown()
                }
            }
            return event
        }
    }

    private func handleMouseDown() {
        guard popover.isShown else { return }
        let mouse = NSEvent.mouseLocation
        if !isMouseInStatusButton(mouse) && !isMouseInPopover(mouse) {
            closePopover()
        }
    }

    @objc private func statusButtonClicked(_ sender: NSStatusBarButton) {
        hoverOpenWorkItem?.cancel()
        hoverCloseWorkItem?.cancel()

        isPinnedOpen = true
        if !popover.isShown {
            showPopover()
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func showPopover() {
        guard let button = statusItem.button, !popover.isShown else { return }
        displayManager.refresh()
        menuViewController.setOpenAtLogin(isOpenAtLoginEnabled)
        menuViewController.reloadUI()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func closePopover() {
        hoverOpenWorkItem?.cancel()
        hoverCloseWorkItem?.cancel()
        isPinnedOpen = false
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    // MARK: - Hover Handling

    private func handleMouseMoved() {
        guard openOnHover else { return }

        let mouse = NSEvent.mouseLocation
        let inButton = isMouseInStatusButton(mouse)
        let inPopover = isMouseInPopover(mouse)

        if inButton {
            hoverCloseWorkItem?.cancel()
            hoverCloseWorkItem = nil

            if !popover.isShown && hoverOpenWorkItem == nil {
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.hoverOpenWorkItem = nil
                    let currentMouse = NSEvent.mouseLocation
                    if self.openOnHover && !self.popover.isShown && self.isMouseInStatusButton(currentMouse) {
                        self.isPinnedOpen = false
                        self.showPopover()
                    }
                }
                hoverOpenWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
            }
        } else if inPopover {
            hoverOpenWorkItem?.cancel()
            hoverOpenWorkItem = nil
            hoverCloseWorkItem?.cancel()
            hoverCloseWorkItem = nil
        } else {
            hoverOpenWorkItem?.cancel()
            hoverOpenWorkItem = nil

            if popover.isShown && !isPinnedOpen && hoverCloseWorkItem == nil {
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.hoverCloseWorkItem = nil
                    let currentMouse = NSEvent.mouseLocation
                    if self.openOnHover && !self.isPinnedOpen && self.popover.isShown
                        && !self.isMouseInStatusButton(currentMouse)
                        && !self.isMouseInPopover(currentMouse) {
                        self.closePopover()
                    }
                }
                hoverCloseWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
            }
        }
    }

    private func isMouseInStatusButton(_ mouse: NSPoint) -> Bool {
        guard let button = statusItem.button, let window = button.window else { return false }
        let rectInWindow = button.convert(button.bounds, to: nil)
        var screenRect = window.convertToScreen(rectInWindow)
        if popover.isShown {
            // Bridge the small gap between the menu bar button and the popover arrow
            screenRect.origin.y -= 8
            screenRect.size.height += 8
        }
        return screenRect.contains(mouse)
    }

    private func isMouseInPopover(_ mouse: NSPoint) -> Bool {
        guard popover.isShown, let window = popover.contentViewController?.view.window else { return false }
        return window.frame.contains(mouse)
    }

    // MARK: - NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        isPinnedOpen = false
        hoverCloseWorkItem?.cancel()
        hoverCloseWorkItem = nil
    }
}
