//
//  AppFeature.swift
//  OpenPortsPackage
//
//  Created by Ratnesh Jain on 26/12/26.
//

import ComposableArchitecture
import Foundation
import PortsServiceFeature

/// The app's root: scopes the ports feature.
@Reducer
public struct AppFeature: Sendable {
    @ObservableState
    public struct State: Equatable {
        public var ports: PortsServiceFeature.State

        public init() {
            self.ports = PortsServiceFeature.State()
        }
    }

    public enum Action: Equatable {
        case ports(PortsServiceFeature.Action)
    }

    public init() {}

    public var body: some ReducerOf<Self> {
        Scope(state: \.ports, action: \.ports) {
            PortsServiceFeature()
        }
    }
}
