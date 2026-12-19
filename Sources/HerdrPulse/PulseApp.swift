import AppKit
import SwiftUI

@main
@MainActor
final class PulseApp: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = PulseApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    private let client = HerdrClient()
    private let cli = HerdrCLI()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var outsideClicks: Any?
    private var localEvents: Any?
    private var fleet = Fleet()
    private var requests: [Machine.ID: Task<Void, Never>] = [:]
    private var discovering = false
    private var navigationTask: Task<Void, Never>?
    private var navigation: PulsePanel.Navigation = .idle {
        didSet { panel.rootView = makePanel() }
    }
    private lazy var panel = NSHostingController(rootView: makePanel())

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: .leftMouseDown)
        popover.behavior = .applicationDefined
        popover.delegate = self
        popover.animates = false
        popover.contentViewController = panel
        updateDisplay()
        Task {
            while true {
                refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !popover.isShown { toggle() }
        return true
    }

    @objc private func toggle() {
        guard let button = item.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        NSApp.activate()
        popover.contentSize = panel.view.fittingSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        panel.view.window?.makeKey()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.popover.performClose(nil)
        }
        localEvents = NSEvent.addLocalMonitorForEvents(matching: [clicks, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 {
                    popover.performClose(nil)
                    return nil
                }
            } else if event.window !== panel.view.window && event.window !== item.button?.window {
                popover.performClose(nil)
            }
            return event
        }
        refresh()
    }

    func applicationDidResignActive(_ notification: Notification) {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverDidClose(_ notification: Notification) {
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        if let localEvents { NSEvent.removeMonitor(localEvents) }
        outsideClicks = nil
        localEvents = nil
        navigationTask?.cancel()
        navigationTask = nil
        if navigation != .idle { navigation = .idle }
    }

    private func makePanel() -> PulsePanel {
        PulsePanel(fleet: fleet, navigation: navigation,
                   refresh: { [weak self] in self?.refresh() },
                   focus: { [weak self] in self?.focus($0) })
    }

    private func focus(_ target: AgentTarget) {
        guard navigation != .focusing else { return }
        navigation = .focusing
        navigationTask = Task {
            guard !Task.isCancelled else { return }
            do {
                try await cli.focus(target)
            } catch {
                guard !Task.isCancelled else { return }
                navigation = .failed("Can’t focus this agent")
                return
            }
            guard !Task.isCancelled, popover.isShown else { return }
            do {
                try await cli.showTerminal()
                guard !Task.isCancelled else { return }
                popover.performClose(nil)
            } catch {
                guard !Task.isCancelled else { return }
                navigation = .failed("Can’t show Herdr in Ghostty")
            }
        }
    }

    private func refresh() {
        fetch(.local)
        guard !discovering else { return }
        discovering = true
        Task {
            defer { discovering = false }
            let profiles = try? await cli.profiles()
            let previous = fleet
            if let profiles {
                fleet.updateProfiles(profiles)
            } else {
                fleet.discoveryFailed = true
            }
            let enabled = fleet.machines.filter { $0.connection != .disabled }.map(\.id)
            for id in Array(requests.keys) where !enabled.contains(id) {
                requests.removeValue(forKey: id)?.cancel()
            }
            for id in enabled where id != .local { fetch(id) }
            if fleet != previous { updateDisplay() }
        }
    }

    private func fetch(_ id: Machine.ID) {
        guard requests[id] == nil else { return }
        requests[id] = Task {
            let next: Connection
            do {
                switch id {
                case .local: next = .online(try await client.fetch())
                case .remote(let remoteID): next = .online(try await cli.snapshot(id: remoteID))
                }
            } catch {
                next = .disconnected
            }
            guard !Task.isCancelled else { return }
            requests[id] = nil
            guard let index = fleet.machines.firstIndex(where: { $0.id == id }),
                  fleet.machines[index].connection != next else { return }
            fleet.machines[index].connection = next
            updateDisplay()
        }
    }

    private func updateDisplay() {
        let renderer = ImageRenderer(content: StatusImage(fleet: fleet))
        renderer.scale = 2
        let image = renderer.nsImage
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = fleet.description
        item.button?.setAccessibilityLabel("Herdr Pulse, " + fleet.description)
        panel.rootView = makePanel()
    }
}

private struct StatusImage: View {
    let fleet: Fleet

    var body: some View {
        HStack(spacing: 10) {
            if fleet.hasData {
                ForEach(fleet.total.counts, id: \.activity) { item in
                    HStack(spacing: 4) {
                        Image(systemName: item.activity.symbol)
                        Text(String(item.count)).monospacedDigit()
                    }
                }
            }
            if !fleet.unavailable.isEmpty || fleet.discoveryFailed {
                Image(systemName: "waveform.slash")
            } else if fleet.isConnecting {
                Image(systemName: "ellipsis")
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.black)
        .frame(height: 20)
        .fixedSize()
    }
}
