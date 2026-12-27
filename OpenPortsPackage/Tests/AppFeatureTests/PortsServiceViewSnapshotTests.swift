//
//  PortsServiceViewSnapshotTests.swift
//  AppFeatureTests
//

import AppKit
import ComposableArchitecture
import Foundation
import Models
import NetworkService
import PortsServiceFeature
import SnapshotTesting
import SwiftUI
import Testing

@MainActor
@Suite
struct PortsServiceViewSnapshotTests {
    private static let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
    private static let popoverSize = CGSize(width: 360, height: 440)

    private func makeSampleState() -> PortsServiceFeature.State {
        var state = PortsServiceFeature.State()
        state.ports = [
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
        ]
        state.services = [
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
        state.lastUpdated = Self.fixedDate
        return state
    }

    private func makeHostView(
        state: PortsServiceFeature.State,
        colorScheme: ColorScheme
    ) -> NSView {
        let snapshot = NetworkSnapshot(ports: state.ports, services: state.services)
        var stubService = NetworkService()
        stubService.refresh = { snapshot }
        stubService.terminate = { _, _ in }

        let store = Store(initialState: state) {
            PortsServiceFeature()
        } withDependencies: {
            $0.date.now = Self.fixedDate
            $0.networkService = stubService
        }

        let rootView = PortsServiceView(store: store)
            .frame(width: Self.popoverSize.width, height: Self.popoverSize.height)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, colorScheme)
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)
            .environment(\.calendar, Calendar(identifier: .gregorian))

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        hostingView.frame = NSRect(origin: .zero, size: Self.popoverSize)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView
    }

    @Test
    func populatedLight() {
        let view = makeHostView(state: makeSampleState(), colorScheme: .light)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func populatedDark() {
        let view = makeHostView(state: makeSampleState(), colorScheme: .dark)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func emptyState() {
        var state = PortsServiceFeature.State()
        state.lastUpdated = Self.fixedDate
        let view = makeHostView(state: state, colorScheme: .light)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func filteredEmptyState() {
        var state = makeSampleState()
        state.protocolFilter = .udp
        state.searchText = "postgres"
        let view = makeHostView(state: state, colorScheme: .light)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func errorBanner() {
        var state = makeSampleState()
        state.errorMessage = "Port discovery failed: lsof missing"
        let view = makeHostView(state: state, colorScheme: .light)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func terminationConfirmation() {
        var state = makeSampleState()
        state.pendingTermination = state.services.first
        let view = makeHostView(state: state, colorScheme: .dark)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func searchByPortNumber() {
        var state = makeSampleState()
        state.searchText = "3000"
        let view = makeHostView(state: state, colorScheme: .light)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func searchByProcessName() {
        var state = makeSampleState()
        state.searchText = "MDNS"
        let view = makeHostView(state: state, colorScheme: .dark)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func searchByPID() {
        var state = makeSampleState()
        state.searchText = "912"
        let view = makeHostView(state: state, colorScheme: .light)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }

    @Test
    func searchByProtocolKeyword() {
        var state = makeSampleState()
        state.searchText = "udp"
        let view = makeHostView(state: state, colorScheme: .dark)
        assertSnapshot(of: view, as: .image(size: Self.popoverSize))
    }
}
