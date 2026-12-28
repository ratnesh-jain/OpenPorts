//
//  PortsServiceView.swift
//  OpenPortsPackage
//
//  Created by Ratnesh Jain on 26/12/26.
//

#if canImport(AppKit)
import AppKit
#endif
import ComposableArchitecture
import Models
import SwiftUI

public struct PortsServiceView: View {
    @Bindable var store: StoreOf<PortsServiceFeature>

    public init(store: StoreOf<PortsServiceFeature>) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            header

            Divider()

            filterBar

            if let errorMessage = store.errorMessage {
                errorBanner(errorMessage)
            }

            content

            Divider()

            footer
        }
        .frame(minWidth: 340, idealWidth: 360, minHeight: 380, idealHeight: 440)
        .task {
            if store.ports.isEmpty && !store.isRefreshing && store.lastUpdated == nil {
                store.send(.user(.refreshTapped))
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "network")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
                .background(.tint.opacity(0.14), in: .rect(cornerRadius: 7))

            VStack(alignment: .leading, spacing: 1) {
                Text("Open Ports")
                    .font(.headline)

                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Button {
                store.send(.user(.refreshTapped))
            } label: {
                Group {
                    if store.isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .medium))
                    }
                }
                .frame(width: 18, height: 18)
            }
            .buttonStyle(.borderless)
            .disabled(store.isRefreshing)
            .keyboardShortcut("r", modifiers: .command)
            .help("Refresh listening ports (⌘R)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var subtitleText: String {
        let count = store.ports.count
        if count == 0 {
            return store.isRefreshing ? "Scanning…" : "No listeners"
        }
        return "\(count) listening \(count == 1 ? "port" : "ports")"
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextField("Filter by port, service, or PID", text: $store.searchText)
                    .textFieldStyle(.plain)
                    .font(.callout)

                if !store.searchText.isEmpty {
                    Button {
                        store.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                    .accessibilityLabel("Clear search")
                    .accessibilityIdentifier("openports.clearSearch")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 8))

            Picker("Protocol", selection: $store.protocolFilter) {
                ForEach(PortsServiceFeature.ProtocolFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Error Banner

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.caption)

            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button {
                store.send(.user(.dismissErrorTapped))
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Dismiss error")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.orange.opacity(0.12), in: .rect(cornerRadius: 8))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        let filtered = store.filteredPorts

        if store.isRefreshing && store.ports.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text("Scanning active ports…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.ports.isEmpty {
            ContentUnavailableView {
                Label("No active ports", systemImage: "network.slash")
            } description: {
                Text("Listening TCP and UDP ports will appear here.")
            } actions: {
                Button("Scan Again") {
                    store.send(.user(.refreshTapped))
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filtered.isEmpty {
            ContentUnavailableView {
                Label("No matching ports", systemImage: "magnifyingglass")
            } description: {
                Text("Try a different port number, process name, or protocol filter.")
            } actions: {
                Button("Clear Filters") {
                    store.send(.user(.clearFiltersTapped))
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { index, port in
                        let services = store.servicesByPort[port.port] ?? []
                        let primaryService = services.first
                        let primaryPID = primaryService?.pid
                        let isConfirming = primaryService != nil && store.pendingTermination == primaryService
                        let isTerminating = primaryPID.map { store.terminatingPIDs.contains($0) } ?? false

                        PortRowView(
                            port: port,
                            services: services,
                            isConfirmingTermination: isConfirming,
                            isTerminating: isTerminating,
                            onTerminateRequest: { service in
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    _ = store.send(.user(.terminateRequested(service)))
                                }
                            },
                            onCancelTermination: {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    _ = store.send(.user(.cancelTerminationTapped))
                                }
                            },
                            onConfirmTermination: { pid, force in
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    _ = store.send(.user(.confirmTerminateTapped(pid: pid, force: force)))
                                }
                            }
                        )

                        if index < filtered.count - 1 {
                            Divider()
                                .padding(.leading, 76)
                                .padding(.trailing, 10)
                                .opacity(0.45)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            if store.isRefreshing {
                Text("Refreshing…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let lastUpdated = store.lastUpdated {
                Text("Updated \(lastUpdated, format: .dateTime.hour().minute().second())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text("Ready")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Quit") {
                #if canImport(AppKit)
                NSApplication.shared.terminate(nil)
                #endif
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .foregroundStyle(.secondary)
            .keyboardShortcut("q", modifiers: .command)
            .help("Quit OpenPorts (⌘Q)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

// MARK: - Port Row

private struct PortRowView: View {
    let port: PortEndpoint
    let services: [ServiceEndpoint]
    let isConfirmingTermination: Bool
    let isTerminating: Bool
    let onTerminateRequest: (ServiceEndpoint) -> Void
    let onCancelTermination: () -> Void
    let onConfirmTermination: (_ pid: Int, _ force: Bool) -> Void

    @State private var isHovering = false
    @State private var isExpanded = false
    @State private var didCopy = false

    private var isTCP: Bool {
        port.kind.uppercased() == "TCP"
    }

    private var primaryService: ServiceEndpoint? {
        services.first
    }

    private var canTerminate: Bool {
        guard let pid = primaryService?.pid, pid > 0 else { return false }
        return pid != Int(ProcessInfo.processInfo.processIdentifier)
    }

    private var displayName: String {
        guard let rawName = primaryService?.name, !rawName.isEmpty else {
            return "Unknown process"
        }
        return URL(fileURLWithPath: rawName).lastPathComponent
    }

    private var fullProcessTooltip: String {
        guard let rawName = primaryService?.name, !rawName.isEmpty else {
            return "No process info available"
        }
        if let pid = primaryService?.pid {
            return "\(rawName) (PID \(pid))"
        }
        return rawName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(port.port))
                        .font(.system(.callout, design: .monospaced, weight: .semibold))
                        .foregroundStyle(.primary)

                    Text(port.kind.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .foregroundStyle(isTCP ? Color.blue : Color.orange)
                        .background((isTCP ? Color.blue : Color.orange).opacity(0.14), in: .capsule)
                }
                .frame(minWidth: 56, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(displayName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    HStack(spacing: 6) {
                        if let pid = primaryService?.pid {
                            Text("PID \(String(pid))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        if services.count > 1 {
                            Text("+\(services.count - 1) more")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .help(fullProcessTooltip)

                Spacer(minLength: 4)

                if isTerminating {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 18, height: 18)
                } else {
                    HStack(spacing: 6) {
                        if isTCP {
                            Button {
                                openInBrowser()
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .help(Text(verbatim: "Open http://localhost:\(port.port)"))
                        }

                        Button {
                            copyPort()
                        } label: {
                            Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                                .font(.caption)
                                .foregroundStyle(didCopy ? Color.green : Color.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help(didCopy ? "Copied" : "Copy port number")

                        if canTerminate, let service = primaryService, let pid = service.pid {
                            Button {
                                if isConfirmingTermination {
                                    onCancelTermination()
                                } else {
                                    onTerminateRequest(service)
                                }
                            } label: {
                                Image(systemName: "stop.circle")
                                    .font(.caption)
                                    .foregroundStyle(isConfirmingTermination ? Color.red : Color.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help(Text(verbatim: "Terminate PID \(pid)"))
                        }
                    }
                    .opacity(isHovering || didCopy || isConfirmingTermination ? 1 : 0)
                }
            }
            .contentShape(.rect)
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.15)) {
                    isExpanded.toggle()
                }
            }

            if isExpanded, !isConfirmingTermination {
                VStack(alignment: .leading, spacing: 2) {
                    if let rawName = primaryService?.name, !rawName.isEmpty {
                        detailLine(label: "path:", value: rawName)
                    }
                    detailLine(
                        label: "bind:",
                        value: "\(port.address ?? "*:\(port.port)") (\(port.kind.uppercased())\(isTCP ? " LISTEN" : ""))"
                    )
                    let pids = services.compactMap(\.pid)
                    if services.count > 1, !pids.isEmpty {
                        detailLine(
                            label: "pids:",
                            value: pids.map(String.init).joined(separator: ", ")
                        )
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.45), in: .rect(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(.quaternary, lineWidth: 0.5)
                )
                .textSelection(.enabled)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if isConfirmingTermination, let pid = primaryService?.pid {
                HStack(spacing: 6) {
                    Text(verbatim: "Stop PID \(pid)?")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()

                    Spacer()

                    Button("Cancel") {
                        onCancelTermination()
                    }
                    .controlSize(.mini)

                    Button("Terminate") {
                        onConfirmTermination(pid, false)
                    }
                    .controlSize(.mini)
                    .help(Text(verbatim: "Send SIGTERM to PID \(pid)"))

                    Button("Force Kill", role: .destructive) {
                        onConfirmTermination(pid, true)
                    }
                    .controlSize(.mini)
                    .tint(.red)
                    .help(Text(verbatim: "Send SIGKILL to PID \(pid)"))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(.red.opacity(0.08), in: .rect(cornerRadius: 6))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovering || isExpanded || isConfirmingTermination ? Color.primary.opacity(0.06) : Color.clear)
        )
        .contentShape(.rect(cornerRadius: 8))
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
    }

    private func detailLine(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
            Text(value)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func copyPort() {
        #if canImport(AppKit)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(String(port.port), forType: .string)
        #endif

        withAnimation(.easeInOut(duration: 0.15)) {
            didCopy = true
        }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.15)) {
                    didCopy = false
                }
            }
        }
    }

    private func openInBrowser() {
        guard let url = URL(string: "http://localhost:\(port.port)") else { return }
        #if canImport(AppKit)
        NSWorkspace.shared.open(url)
        #endif
    }
}

#Preview {
    PortsServiceView(
        store: .init(
            initialState: {
                var state = PortsServiceFeature.State()
                state.ports = [
                    PortEndpoint(port: 3000, kind: "TCP", address: "*:3000"),
                    PortEndpoint(port: 5173, kind: "TCP", address: "127.0.0.1:5173"),
                    PortEndpoint(port: 5432, kind: "TCP", address: "127.0.0.1:5432"),
                    PortEndpoint(port: 5353, kind: "UDP", address: "*:5353"),
                ]
                state.services = [
                    ServiceEndpoint(name: "/usr/local/bin/node", pid: 4821, port: 3000, kind: "TCP"),
                    ServiceEndpoint(name: "/opt/homebrew/bin/node", pid: 6142, port: 5173, kind: "TCP"),
                    ServiceEndpoint(name: "/opt/homebrew/opt/postgresql/bin/postgres", pid: 912, port: 5432, kind: "TCP"),
                    ServiceEndpoint(name: "mDNSResponder", pid: 344, port: 5353, kind: "UDP"),
                ]
                state.lastUpdated = Date()
                return state
            }()
        ) {
            PortsServiceFeature()
        }
    )
}
