//
//  PortsServiceFeature.swift
//  OpenPortsPackage
//
//  Created by Ratnesh Jain on 26/12/26.
//

import ComposableArchitecture
import Foundation
import Models
import NetworkService

/// Monitors the active listening ports and the services using them.
@Reducer
public struct PortsServiceFeature: Sendable {
    public enum ProtocolFilter: String, CaseIterable, Equatable, Identifiable, Sendable {
        case all = "All"
        case tcp = "TCP"
        case udp = "UDP"

        public var id: Self { self }
    }

    @ObservableState
    public struct State: Equatable {
        public var ports: [PortEndpoint] = []
        public var services: [ServiceEndpoint] = []
        public var isRefreshing = false
        public var searchText = ""
        public var protocolFilter: ProtocolFilter = .all
        public var lastUpdated: Date?
        public var errorMessage: String?
        public var pendingTermination: ServiceEndpoint?
        public var terminatingPIDs: Set<Int> = []

        public init() {}

        /// Services grouped by port number.
        public var servicesByPort: [Int: [ServiceEndpoint]] {
            var grouped: [Int: [ServiceEndpoint]] = [:]
            for service in services {
                if let port = service.port {
                    grouped[port, default: []].append(service)
                }
            }
            return grouped
        }

        /// Ports filtered by protocol and search query, sorted by port number.
        public var filteredPorts: [PortEndpoint] {
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let grouped = servicesByPort

            return ports
                .filter { endpoint in
                    switch protocolFilter {
                    case .all:
                        break
                    case .tcp:
                        if endpoint.kind.uppercased() != "TCP" { return false }
                    case .udp:
                        if endpoint.kind.uppercased() != "UDP" { return false }
                    }

                    guard !query.isEmpty else { return true }
                    if String(endpoint.port).contains(query) { return true }
                    if endpoint.kind.lowercased().contains(query) { return true }

                    let matchingServices = grouped[endpoint.port] ?? []
                    return matchingServices.contains { service in
                        if service.name.lowercased().contains(query) { return true }
                        if let pid = service.pid, String(pid).contains(query) { return true }
                        return false
                    }
                }
                .sorted { lhs, rhs in
                    if lhs.port != rhs.port { return lhs.port < rhs.port }
                    return lhs.kind < rhs.kind
                }
        }
    }

    public enum Action: Equatable, BindableAction {
        public enum SystemAction: Equatable {
            case loaded(NetworkSnapshot)
            case refreshFailed(message: String)
            case terminated(pid: Int)
            case terminateFailed(pid: Int, message: String)
        }

        public enum UserAction: Equatable {
            case refreshTapped
            case dismissErrorTapped
            case clearFiltersTapped
            case terminateRequested(ServiceEndpoint)
            case cancelTerminationTapped
            case confirmTerminateTapped(pid: Int, force: Bool)
        }

        case binding(BindingAction<State>)
        case system(SystemAction)
        case user(UserAction)
    }

    public enum CancelID: Hashable, Sendable {
        case refresh
    }

    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now
    @Dependency(\.networkService) var networkService

    public init() {}

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce<State, Action> { state, action in
            switch action {
            case .binding:
                return .none

            case .system(.loaded(let snapshot)):
                state.ports = snapshot.ports
                state.services = snapshot.services
                state.isRefreshing = false
                state.errorMessage = nil
                state.lastUpdated = now
                if let pendingPID = state.pendingTermination?.pid,
                   !snapshot.services.contains(where: { $0.pid == pendingPID }) {
                    state.pendingTermination = nil
                }
                return .none

            case .system(.refreshFailed(let message)):
                state.isRefreshing = false
                state.errorMessage = message
                return .none

            case .system(.terminated(let pid)):
                state.terminatingPIDs.remove(pid)
                state.isRefreshing = true
                return self.refresh()

            case .system(.terminateFailed(let pid, let message)):
                state.terminatingPIDs.remove(pid)
                state.errorMessage = message
                return .none

            case .user(.refreshTapped):
                state.isRefreshing = true
                state.errorMessage = nil
                return self.refresh()

            case .user(.dismissErrorTapped):
                state.errorMessage = nil
                return .none

            case .user(.clearFiltersTapped):
                state.searchText = ""
                state.protocolFilter = .all
                return .none

            case .user(.terminateRequested(let service)):
                state.pendingTermination = service
                return .none

            case .user(.cancelTerminationTapped):
                state.pendingTermination = nil
                return .none

            case .user(.confirmTerminateTapped(let pid, let force)):
                state.pendingTermination = nil
                guard !state.terminatingPIDs.contains(pid) else { return .none }
                state.terminatingPIDs.insert(pid)
                state.errorMessage = nil
                return self.terminate(pid: pid, force: force)
            }
        }
    }
}

extension PortsServiceFeature {
    /// Fetches a fresh snapshot from the network service.
    func refresh() -> Effect<PortsServiceFeature.Action> {
        .run { send in
            do {
                let snapshot = try await networkService.refresh()
                await send(.system(.loaded(snapshot)))
            } catch {
                await send(.system(.refreshFailed(message: error.localizedDescription)))
            }
        }
        .cancellable(id: CancelID.refresh, cancelInFlight: true)
    }

    /// Terminates or force-kills a process, waits briefly for it to release its
    /// socket, and reports completion so the list refreshes.
    func terminate(pid: Int, force: Bool) -> Effect<PortsServiceFeature.Action> {
        .run { send in
            do {
                try await networkService.terminate(pid: pid, force: force)
                try? await clock.sleep(for: .milliseconds(200))
                await send(.system(.terminated(pid: pid)))
            } catch {
                await send(.system(.terminateFailed(pid: pid, message: error.localizedDescription)))
            }
        }
    }
}

#if DEBUG
extension PortsServiceFeature {
    /// Installs deterministic port data and a fixed clock for UI tests launched
    /// with `--ui-test-fixtures`, keeping live app behavior untouched.
    public static func configureUITestDependencies(_ values: inout DependencyValues) {
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = NetworkSnapshot(
            ports: [
                PortEndpoint(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                    port: 3000,
                    kind: "TCP"
                ),
                PortEndpoint(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                    port: 5432,
                    kind: "TCP"
                ),
                PortEndpoint(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
                    port: 5353,
                    kind: "UDP"
                ),
            ],
            services: [
                ServiceEndpoint(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000101")!,
                    name: "/usr/local/bin/node",
                    pid: 4821,
                    port: 3000,
                    kind: "TCP"
                ),
                ServiceEndpoint(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000102")!,
                    name: "/usr/local/bin/node",
                    pid: 4822,
                    port: 3000,
                    kind: "TCP"
                ),
                ServiceEndpoint(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000103")!,
                    name: "/opt/homebrew/opt/postgresql/bin/postgres",
                    pid: 912,
                    port: 5432,
                    kind: "TCP"
                ),
                ServiceEndpoint(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000104")!,
                    name: "mDNSResponder",
                    pid: 344,
                    port: 5353,
                    kind: "UDP"
                ),
            ]
        )

        values.date.now = fixedDate
        values.networkService = NetworkService(
            refresh: { snapshot },
            terminate: { _, _ in }
        )
    }
}
#endif
