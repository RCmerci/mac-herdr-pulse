import SwiftUI

struct PulsePanel: View {
    enum Navigation: Equatable {
        case idle, focusing, failed(String)
    }

    let fleet: Fleet
    let navigation: Navigation
    let refresh: () -> Void
    let focus: (AgentTarget) -> Void
    @State private var selection: Machine.ID?

    private var visible: [Machine] {
        guard let selected = fleet.machines.first(where: { $0.id == selection }) else { return fleet.machines }
        return [selected]
    }

    private var summary: String {
        let count = fleet.total.agents.count
        let agents = count == 1 ? "1 agent" : "\(count) agents"
        let hosts = fleet.machines.count == 1 ? "1 machine" : "\(fleet.machines.count) machines"
        return fleet.hasData ? "\(agents) · \(hosts)" : hosts
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Herdr Pulse").font(.system(size: 15, weight: .semibold))
                Spacer()
                switch navigation {
                case .idle: Text(summary).font(.system(size: 12)).foregroundStyle(.secondary)
                case .focusing: ProgressView().controlSize(.small)
                case .failed(let message): Text(message).font(.callout).foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            Divider()
            if fleet.discoveryFailed {
                Label("Machine list unavailable", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(fleet.machines) { machine in
                        Button {
                            selection = selection == machine.id ? nil : machine.id
                        } label: {
                            MachineRow(machine: machine, selected: machine.id == selection)
                        }
                        .buttonStyle(.plain)
                        .help(selection == machine.id ? "Show all machines" : "Show only " + machine.label)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: CGFloat(min(fleet.machines.count, 5)) * 30)
            .padding(.vertical, 5)
            Divider()
            agentList
            Divider()
            HStack {
                Button(action: refresh) { Label("Refresh", systemImage: "arrow.clockwise") }
                    .keyboardShortcut("r")
                Spacer()
                if selection != nil {
                    Button("Show all") { selection = nil }
                }
                Spacer()
                Button("Quit Herdr Pulse") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .frame(height: 39)
        }
        .padding(.horizontal, 9)
        .frame(width: 400)
        .fixedSize()
        .onChange(of: fleet.machines.map(\.id)) {
            if !fleet.machines.contains(where: { $0.id == selection }) { selection = nil }
        }
    }

    @ViewBuilder private var agentList: some View {
        let count = visible.reduce(0) { $0 + $1.connection.agents.count }
        if count > 0 {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(visible) { machine in
                        ForEach(machine.connection.agents) { agent in
                            Button {
                                focus(AgentTarget(machine: machine.id, paneID: agent.id))
                            } label: {
                                AgentRow(agent: agent, machine: machine.label)
                            }
                            .buttonStyle(.plain)
                            .disabled(navigation == .focusing)
                            .accessibilityHint("Focus this agent in Herdr")
                            .overlay(alignment: .bottom) { Divider() }
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: CGFloat(min(count, 7)) * 56)
            .id(selection)
        } else if visible.contains(where: { $0.connection == .connecting }) {
            ProgressView().controlSize(.small).frame(height: 110)
        } else if visible.allSatisfy({ $0.connection == .disabled }) {
            message("pause.circle", "Machine disabled", "Enable this machine in Herdr")
        } else if visible.allSatisfy({ $0.connection == .disconnected || $0.connection == .disabled }) {
            message("waveform.slash", "Can’t reach Herdr", "Reconnecting automatically")
        } else {
            message("rectangle.stack", "No agents", "Waiting for agents in Herdr")
        }
    }

    private func message(_ symbol: String, _ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title).foregroundStyle(.secondary)
            Text(title).fontWeight(.semibold)
            Text(subtitle).font(.callout).foregroundStyle(.secondary)
        }
        .frame(height: 132)
    }
}

private struct MachineRow: View {
    let machine: Machine
    let selected: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: machine.id == .local ? "desktopcomputer" : "server.rack")
                .frame(width: 17).foregroundStyle(.secondary)
            Text(machine.label).fontWeight(.medium).lineLimit(1)
            if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            Spacer()
            switch machine.connection {
            case .connecting: Text("Connecting").foregroundStyle(.secondary)
            case .disconnected: Label("Disconnected", systemImage: "waveform.slash").foregroundStyle(.secondary)
            case .disabled: Text("Disabled").foregroundStyle(.secondary)
            case .online(let snapshot):
                ForEach(snapshot.counts, id: \.activity) { item in
                    HStack(spacing: 4) {
                        Image(systemName: item.activity.symbol)
                            .foregroundStyle(item.activity == .working ? Color.blue : item.activity == .blocked ? .orange : .secondary)
                        Text(String(item.count)).monospacedDigit()
                    }
                    .frame(minWidth: 34)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.activity.label): \(item.count)")
                }
            }
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(selected ? Color.accentColor.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }
}

private struct AgentRow: View {
    let agent: Agent
    let machine: String
    @State private var hovered = false

    private var tint: Color {
        switch agent.activity {
        case .working: .blue
        case .blocked: .orange
        case .idle, .done, .unknown: .secondary
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(agent.name).fontWeight(.semibold).truncationMode(.middle)
                    Text("\(machine) · \(agent.workspace)").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Text(agent.task).font(.system(size: 12.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Image(systemName: agent.activity.symbol).accessibilityHidden(true)
                Text(agent.activity.label)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(tint)
            .fixedSize()
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 56)
        .background(hovered ? Color.accentColor.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .accessibilityElement(children: .combine)
        .help("\(agent.name) · \(machine) · \(agent.workspace)\n\(agent.task)")
    }
}
