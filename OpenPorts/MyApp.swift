//
//  MyApp.swift
//  OpenPorts
//
//  Created by Ratnesh Jain on 26/12/26.
//

import AppFeature
import AppKit
import ComposableArchitecture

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
        let store = Store(initialState: AppFeature.State()) {
            AppFeature()
        }
        statusItemHost = StatusItemHost(store: store)
    }
}
