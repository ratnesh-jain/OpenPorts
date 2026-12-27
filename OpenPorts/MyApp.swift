//
//  MyApp.swift
//  OpenPorts
//
//  Created by Ratnesh Jain on 26/12/26.
//

import AppFeature
import AppKit
import ComposableArchitecture
import PortsServiceFeature

@main
struct MyApp {
    private static var delegate: AppDelegate?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItemHost: StatusItemHost?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store: StoreOf<AppFeature>
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-test-fixtures") {
            store = Store(initialState: AppFeature.State()) {
                AppFeature()
            } withDependencies: {
                PortsServiceFeature.configureUITestDependencies(&$0)
            }
        } else {
            store = Store(initialState: AppFeature.State()) {
                AppFeature()
            }
        }
        #else
        store = Store(initialState: AppFeature.State()) {
            AppFeature()
        }
        #endif
        statusItemHost = StatusItemHost(store: store)
    }
}
