//
//  NetworkServiceTests.swift
//  AppFeatureTests
//
//  Created by Ratnesh Jain on 26/12/26.
//

import Testing
@testable import NetworkService

struct NetworkServiceTests {
    /// `lsof` data lines are parsed into port entries with pids.
    @Test
    func parseLsofLinesExtractsPortsAndPids() {
        let output = """
        COMMAND     PID        USER   FD   TYPE             DEVICE SIZE/OFF NODE NAME
        Safari       1   user   11u  IPv4   0x1  0t0  TCP *:8080 (LISTEN)
        Safari       1   user   12u  IPv4   0x2  0t0  TCP *:8080 (LISTEN)
        node      6142   user   19u  IPv4   0x4  0t0  TCP 127.0.0.1:5173 (LISTEN)
        ControlCe    2   user   9u  IPv4   0x3  0t0  UDP *:5353 (LISTEN)
        """

        let entries = NetworkLiveEngine.parseLsofLines(output)

        #expect(entries.count == 4)
        #expect(entries[0].port == 8080)
        #expect(entries[0].kind == "TCP")
        #expect(entries[0].pid == 1)
        #expect(entries[0].address == "*:8080")
        #expect(entries.contains { $0.port == 5173 && $0.kind == "TCP" && $0.pid == 6142 && $0.address == "127.0.0.1:5173" })
        #expect(entries.contains { $0.port == 5353 && $0.kind == "UDP" && $0.pid == 2 && $0.address == "*:5353" })
    }

    /// Invalid PIDs are rejected before calling `Darwin.kill`.
    @Test
    func terminateRejectsInvalidPIDs() {
        #expect(throws: NetworkServiceError(reason: .terminationFailed(pid: 0, detail: "Invalid process ID."))) {
            try NetworkLiveEngine.terminate(pid: 0, force: false)
        }
        #expect(throws: NetworkServiceError(reason: .terminationFailed(pid: -1, detail: "Invalid process ID."))) {
            try NetworkLiveEngine.terminate(pid: -1, force: true)
        }
    }
}
