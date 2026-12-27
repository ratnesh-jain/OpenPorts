//
//  PortModels.swift
//  OpenPortsPackage
//
//  Created by Ratnesh Jain on 26/12/26.
//

import Foundation

/// A TCP or UDP port that is currently listening.
public struct PortEndpoint: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var port: Int
    public var kind: String
    public var address: String?

    public init(
        id: UUID = UUID(),
        port: Int,
        kind: String,
        address: String? = nil
    ) {
        self.id = id
        self.port = port
        self.kind = kind
        self.address = address
    }
}

/// A running process that owns a listening port.
public struct ServiceEndpoint: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var pid: Int?
    public var port: Int?
    public var kind: String?

    public init(
        id: UUID = UUID(),
        name: String,
        pid: Int? = nil,
        port: Int? = nil,
        kind: String? = nil
    ) {
        self.id = id
        self.name = name
        self.pid = pid
        self.port = port
        self.kind = kind
    }
}

/// One refresh of the network listener state: the listening ports plus the
/// services bound to those ports.
public struct NetworkSnapshot: Codable, Equatable, Sendable {
    public let ports: [PortEndpoint]
    public let services: [ServiceEndpoint]

    public init(ports: [PortEndpoint], services: [ServiceEndpoint]) {
        self.ports = ports
        self.services = services
    }
}
