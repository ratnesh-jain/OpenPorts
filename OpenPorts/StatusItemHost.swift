//
//  StatusItemHost.swift
//  OpenPorts
//
//  Created by Ratnesh Jain on 26/12/26.
//

import AppFeature
import AppKit
import ComposableArchitecture
import PortsServiceFeature
import SwiftUI

/// Hosts the menu bar status item. Tapping it pops up the app's SwiftUI
/// view, which lists the active ports and the services using them.
final class StatusItemHost {
    let statusItem: NSStatusItem
    private let popover: NSPopover
    private let store: StoreOf<AppFeature>

    init(store: StoreOf<AppFeature>) {
        self.store = store
        let view = AppView(store: store)
        let hostingController = NSHostingController(rootView: view)
        hostingController.view.setAccessibilityIdentifier("openports.popover")
        popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = hostingController
        popover.contentSize = NSSize(width: 360, height: 440)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let icon = NSImage(named: "MenuBarIcon")
            icon?.isTemplate = true
            icon?.size = NSSize(width: 18, height: 18)
            icon?.accessibilityDescription = "OpenPorts"
            button.image = icon
            button.setAccessibilityIdentifier("openports.statusItem")
            button.toolTip = "OpenPorts"
            button.target = self
            button.action = #selector(tapped)
        }
    }

    @objc private func tapped() {
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = statusItem.button {
            store.send(.ports(.user(.refreshTapped)))
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
