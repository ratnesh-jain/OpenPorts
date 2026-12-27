//
//  PortsServiceFeatureTests.swift
//  AppFeatureTests
//
//  Created by Ratnesh Jain on 26/12/26.
//

import ComposableArchitecture
import Foundation
import Models
import NetworkService
import PortsServiceFeature
import Testing

@MainActor
struct PortsServiceFeatureTests {
    private func makeSnapshot() -> NetworkSnapshot {
        NetworkSnapshot(
            ports: [
                PortEndpoint(port: 8080, kind: "TCP"),
                PortEndpoint(port: 5432, kind: "TCP"),
            ],
            services: [
                ServiceEndpoint(name: "Safari", pid: 1, port: 8080, kind: "TCP"),
                ServiceEndpoint(name: "postgres", pid: 2, port: 5432, kind: "TCP"),
            ]
        )
    }

    /// Tapping refresh stores the snapshot from the network service.
    @Test
    func refreshStoresSnapshot() async {
        let snapshot = makeSnapshot()
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

        var service = NetworkService()
        service.refresh = { snapshot }

        let store = TestStore(initialState: PortsServiceFeature.State()) {
            PortsServiceFeature()
        } withDependencies: {
            $0.date.now = fixedDate
            $0.networkService = service
        }

        await store.send(.user(.refreshTapped)) {
            $0.isRefreshing = true
        }
        await store.receive(.system(.loaded(snapshot))) {
            $0.isRefreshing = false
            $0.ports = snapshot.ports
            $0.services = snapshot.services
            $0.lastUpdated = fixedDate
        }
    }

    /// A failed refresh clears the refreshing state and records the error.
    @Test
    func refreshFailureClearsRefreshing() async {
        var service = NetworkService()
        service.refresh = { () -> NetworkSnapshot in
            throw NetworkServiceError(reason: .discoveryFailed("lsof missing"))
        }

        let store = TestStore(initialState: PortsServiceFeature.State()) {
            PortsServiceFeature()
        } withDependencies: {
            $0.networkService = service
        }

        await store.send(.user(.refreshTapped)) {
            $0.isRefreshing = true
        }
        await store.receive(
            .system(.refreshFailed(message: "Port discovery failed: lsof missing"))
        ) {
            $0.isRefreshing = false
            $0.errorMessage = "Port discovery failed: lsof missing"
        }

        await store.send(.user(.dismissErrorTapped)) {
            $0.errorMessage = nil
        }
    }

    /// Services are grouped by port.
    @Test
    func servicesByPortGroupsServicesByPort() {
        var state = PortsServiceFeature.State()
        state.services = [
            ServiceEndpoint(name: "Safari", pid: 1, port: 8080, kind: "TCP"),
            ServiceEndpoint(name: "postgres", pid: 2, port: 5432, kind: "TCP"),
        ]

        #expect(state.servicesByPort[8080]?.count == 1)
        #expect(state.servicesByPort[5432]?.count == 1)
    }

    /// Filtered ports sort by port number and respect protocol and search query.
    @Test
    func filteredPortsAppliesSearchProtocolAndSorting() {
        var state = PortsServiceFeature.State()
        state.ports = [
            PortEndpoint(port: 8080, kind: "TCP"),
            PortEndpoint(port: 5353, kind: "UDP"),
            PortEndpoint(port: 3000, kind: "TCP"),
        ]
        state.services = [
            ServiceEndpoint(name: "/usr/local/bin/node", pid: 42, port: 3000, kind: "TCP"),
            ServiceEndpoint(name: "Safari", pid: 1, port: 8080, kind: "TCP"),
            ServiceEndpoint(name: "mDNSResponder", pid: 99, port: 5353, kind: "UDP"),
        ]

        #expect(state.filteredPorts.map(\.port) == [3000, 5353, 8080])

        state.protocolFilter = .tcp
        #expect(state.filteredPorts.map(\.port) == [3000, 8080])

        state.searchText = "node"
        #expect(state.filteredPorts.map(\.port) == [3000])

        state.searchText = "42"
        #expect(state.filteredPorts.map(\.port) == [3000])

        state.protocolFilter = .udp
        state.searchText = "mdns"
        #expect(state.filteredPorts.map(\.port) == [5353])
    }

    /// Confirming termination calls the network service and refreshes the snapshot.
    @Test
    func terminateProcessRefreshesSnapshot() async {
        let target = ServiceEndpoint(name: "node", pid: 4821, port: 3000, kind: "TCP")
        let initialSnapshot = NetworkSnapshot(
            ports: [PortEndpoint(port: 3000, kind: "TCP")],
            services: [target]
        )
        let afterSnapshot = NetworkSnapshot(ports: [], services: [])
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let received = LockIsolated<(Int, Bool)?>(nil)

        var service = NetworkService()
        service.refresh = { afterSnapshot }
        service.terminate = { pid, force in
            received.setValue((pid, force))
        }

        var initialState = PortsServiceFeature.State()
        initialState.ports = initialSnapshot.ports
        initialState.services = initialSnapshot.services

        let store = TestStore(initialState: initialState) {
            PortsServiceFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.date.now = fixedDate
            $0.networkService = service
        }

        await store.send(.user(.terminateRequested(target))) {
            $0.pendingTermination = target
        }
        await store.send(.user(.cancelTerminationTapped)) {
            $0.pendingTermination = nil
        }
        await store.send(.user(.terminateRequested(target))) {
            $0.pendingTermination = target
        }
        await store.send(.user(.confirmTerminateTapped(pid: 4821, force: true))) {
            $0.pendingTermination = nil
            $0.terminatingPIDs = [4821]
        }
        await store.receive(.system(.terminated(pid: 4821))) {
            $0.terminatingPIDs = []
            $0.isRefreshing = true
        }
        await store.receive(.system(.loaded(afterSnapshot))) {
            $0.isRefreshing = false
            $0.ports = []
            $0.services = []
            $0.lastUpdated = fixedDate
        }

        #expect(received.value?.0 == 4821)
        #expect(received.value?.1 == true)
    }

    /// A failed termination clears the pending PID and records the error.
    @Test
    func terminateProcessFailureShowsError() async {
        var service = NetworkService()
        service.terminate = { pid, _ in
            throw NetworkServiceError(
                reason: .terminationFailed(pid: pid, detail: "Operation not permitted")
            )
        }

        let store = TestStore(initialState: PortsServiceFeature.State()) {
            PortsServiceFeature()
        } withDependencies: {
            $0.continuousClock = ImmediateClock()
            $0.networkService = service
        }

        await store.send(.user(.confirmTerminateTapped(pid: 1, force: false))) {
            $0.terminatingPIDs = [1]
        }
        await store.receive(
            .system(.terminateFailed(pid: 1, message: "Could not terminate PID 1: Operation not permitted"))
        ) {
            $0.terminatingPIDs = []
            $0.errorMessage = "Could not terminate PID 1: Operation not permitted"
        }
    }
}
