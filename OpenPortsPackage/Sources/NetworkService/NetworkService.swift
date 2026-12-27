//
//  NetworkService.swift
//  OpenPortsPackage
//
//  Created by Ratnesh Jain on 26/12/26.
//

import Dependencies
import DependenciesMacros
import Foundation
import Models

/// Discovers listening ports and the services bound to them.
@DependencyClient
public struct NetworkService: Sendable {
    /// Refreshes the listening ports and the services using them.
    public var refresh: @Sendable () async throws -> NetworkSnapshot
    /// Terminates (`SIGTERM`) or force-kills (`SIGKILL`) the given process ID.
    public var terminate: @Sendable (_ pid: Int, _ force: Bool) async throws -> Void
}

extension NetworkService: DependencyKey {
    public static var liveValue: NetworkService {
        NetworkService(
            refresh: {
                // The engine performs quick local subprocess calls.
                return await NetworkLiveEngine().refresh()
            },
            terminate: { pid, force in
                try NetworkLiveEngine.terminate(pid: pid, force: force)
            }
        )
    }
}

extension DependencyValues {
    public var networkService: NetworkService {
        get { self[NetworkService.self] }
        set { self[NetworkService.self] = newValue }
    }
}

/// Typed errors reported by the network service.
public struct NetworkServiceError: Error, Equatable, Sendable {
    public enum Reason: Error, Equatable, Sendable {
        case discoveryFailed(String)
        case terminationFailed(pid: Int, detail: String)
    }
    public let reason: Reason

    public init(reason: Reason) {
        self.reason = reason
    }
}

extension NetworkServiceError: LocalizedError {
    public var errorDescription: String? {
        switch reason {
        case .discoveryFailed(let detail):
            "Port discovery failed: \(detail)"
        case .terminationFailed(let pid, let detail):
            "Could not terminate PID \(pid): \(detail)"
        }
    }
}
