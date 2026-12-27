//
//  AppView.swift
//  OpenPortsPackage
//
//  Created by Ratnesh Jain on 26/12/26.
//

import ComposableArchitecture
import PortsServiceFeature
import SwiftUI

/// Hosts the menu bar popover content: the ports service view.
public struct AppView: View {
    let store: StoreOf<AppFeature>

    public init(store: StoreOf<AppFeature>) {
        self.store = store
    }

    public var body: some View {
        let portsStore = store.scope(state: \.ports, action: \.ports)
        return PortsServiceView(store: portsStore)
    }
}
