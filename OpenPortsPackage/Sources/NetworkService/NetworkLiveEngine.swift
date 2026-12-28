//
//  NetworkLiveEngine.swift
//  OpenPortsPackage
//
//  Created by Ratnesh Jain on 26/12/26.
//

import Darwin
import Foundation
import Models

/// Collects listening ports by shelling out to `lsof` and `ps`.
/// The subprocesses are quick local calls.
actor NetworkLiveEngine {
    func refresh() async -> NetworkSnapshot {
        let tcpOutput = Self.lsofOutput(["-nP", "-iTCP", "-sTCP:LISTEN"])
        let udpOutput = Self.lsofOutput(["-nP", "-iUDP"])
        let entries = Self.parseLsofLines(tcpOutput) + Self.parseLsofLines(udpOutput)

        var ports: [PortEndpoint] = []
        var seenPorts: Set<Int> = []
        var services: [ServiceEndpoint] = []
        var seenServices: Set<Int> = []
        var pidNames: [Int: String] = [:]

        for entry in entries {
            if !seenPorts.contains(entry.port) {
                seenPorts.insert(entry.port)
                ports.append(PortEndpoint(port: entry.port, kind: entry.kind, address: entry.address))
            }
        }

        for entry in entries {
            guard let pid = entry.pid else { continue }
            if pidNames[pid] == nil {
                pidNames[pid] = await Self.processName(pid: pid)
            }
            if !seenServices.contains(entry.port) {
                seenServices.insert(entry.port)
                services.append(
                    ServiceEndpoint(
                        name: pidNames[pid] ?? "unknown",
                        pid: pid,
                        port: entry.port,
                        kind: entry.kind
                    )
                )
            }
        }

        return NetworkSnapshot(ports: ports, services: services)
    }
}

/// A parsed `lsof` data line: the listening port, its kind, and the pid of
/// the owning process (when lsof reported one).
struct ListeningEntry {
    let port: Int
    let kind: String
    let pid: Int?
    let address: String?
}

extension NetworkLiveEngine {
    /// Parses `lsof -iTCP -sTCP:LISTEN` style lines.
    static func parseLsofLines(_ output: String) -> [ListeningEntry] {
        var entries: [ListeningEntry] = []
        for line in output.components(separatedBy: "\n") {
            let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let protoIndex = fields.firstIndex(of: "TCP") ?? fields.firstIndex(of: "UDP") else {
                continue
            }
            guard fields.count > protoIndex + 1 else { continue }
            let name = fields[protoIndex + 1]
            // Skip connected UDP endpoints (e.g. `local:port->remote:port`).
            if name.contains("->") { continue }
            guard let colon = name.lastIndex(of: ":"),
                  let port = Int(name[name.index(after: colon)...]) else {
                continue
            }
            var pid: Int?
            if fields.count > 1 {
                pid = Int(fields[1])
            }
            let kind = fields[protoIndex] == "TCP" ? "TCP" : "UDP"
            entries.append(ListeningEntry(port: port, kind: kind, pid: pid, address: name))
        }
        return entries
    }

    /// Runs `lsof` with the given arguments and returns its stdout.
    static func lsofOutput(_ args: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = args
        let stdout = Pipe()
        process.standardOutput = stdout
        do {
            try process.run()
        } catch {
            return ""
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    /// Sends `SIGTERM` (or `SIGKILL` when `force` is true) to the given process ID.
    static func terminate(pid: Int, force: Bool) throws {
        guard let targetPID = pid_t(exactly: pid), targetPID > 0 else {
            throw NetworkServiceError(
                reason: .terminationFailed(pid: pid, detail: "Invalid process ID.")
            )
        }
        let signal = force ? SIGKILL : SIGTERM
        if Darwin.kill(targetPID, signal) != 0 {
            let detail = String(cString: strerror(errno))
            throw NetworkServiceError(
                reason: .terminationFailed(pid: pid, detail: detail)
            )
        }
    }

    /// Returns the process name (`comm`) for the given pid.
    static func processName(pid: Int) async -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", String(pid), "-o", "comm="]
        let stdout = Pipe()
        process.standardOutput = stdout
        do {
            try process.run()
        } catch {
            return ""
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
