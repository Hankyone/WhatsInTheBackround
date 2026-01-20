import Foundation

enum PortScannerError: Error, LocalizedError {
    case commandFailed(String)
    case parseError(String)

    var errorDescription: String? {
        switch self {
        case .commandFailed(let message):
            return "Command failed: \(message)"
        case .parseError(let message):
            return "Parse error: \(message)"
        }
    }
}

actor PortScanner {

    func scan() async throws -> [ListeningProcess] {
        let lsofOutput = try await runLsof()
        let rawEntries = parseLsofOutput(lsofOutput)
        let processes = await groupAndEnrich(rawEntries)
        return processes
    }

    private func runLsof() async throws -> String {
        try await runCommand("/usr/sbin/lsof", arguments: ["-iTCP", "-sTCP:LISTEN", "-P", "-n"])
    }

    private func runCommand(_ path: String, arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let pipe = Pipe()

            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: PortScannerError.commandFailed(error.localizedDescription))
                return
            }

            // Read data BEFORE waitUntilExit to avoid pipe buffer deadlock
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            guard let output = String(data: data, encoding: .utf8) else {
                continuation.resume(throwing: PortScannerError.parseError("Could not decode output"))
                return
            }

            continuation.resume(returning: output)
        }
    }

    private func runCommandSync(_ path: String, arguments: [String]) -> String? {
        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        // Read data BEFORE waitUntilExit to avoid pipe buffer deadlock
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct RawEntry {
        let pid: Int32
        let name: String
        let user: String
        let port: ListeningPort
    }

    private func parseLsofOutput(_ output: String) -> [RawEntry] {
        var entries: [RawEntry] = []
        let lines = output.components(separatedBy: "\n")

        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            let components = trimmed.split(separator: " ", omittingEmptySubsequences: true)
            guard components.count >= 9 else { continue }

            let name = String(components[0])
            guard let pid = Int32(components[1]) else { continue }
            let user = String(components[2])

            let nameColumn = String(components[8])
            guard let portInfo = parsePortInfo(nameColumn) else { continue }

            entries.append(RawEntry(pid: pid, name: name, user: user, port: portInfo))
        }

        return entries
    }

    private func parsePortInfo(_ nameColumn: String) -> ListeningPort? {
        let isIPv6 = nameColumn.contains("[")

        let parts = nameColumn.split(separator: ":")
        guard let lastPart = parts.last,
              let port = Int(lastPart) else {
            return nil
        }

        var address = "*"
        if parts.count > 1 {
            let addrPart = parts.dropLast().joined(separator: ":")
            if addrPart != "*" && !addrPart.isEmpty {
                address = addrPart
                    .replacingOccurrences(of: "[", with: "")
                    .replacingOccurrences(of: "]", with: "")
            }
        }

        return ListeningPort(port: port, address: address, isIPv6: isIPv6)
    }

    private func groupAndEnrich(_ entries: [RawEntry]) async -> [ListeningProcess] {
        var grouped: [Int32: (name: String, user: String, ports: [ListeningPort])] = [:]

        for entry in entries {
            if var existing = grouped[entry.pid] {
                existing.ports.append(entry.port)
                grouped[entry.pid] = existing
            } else {
                grouped[entry.pid] = (name: entry.name, user: entry.user, ports: [entry.port])
            }
        }

        var processes: [ListeningProcess] = []
        for (pid, info) in grouped {
            let details = getProcessDetails(for: pid)
            let parentInfo = getParentProcess(ppid: details.ppid)

            let process = ListeningProcess(
                pid: pid,
                name: info.name,
                user: info.user,
                executablePath: details.path,
                commandLine: details.commandLine,
                workingDirectory: details.cwd,
                parentProcess: parentInfo,
                ports: info.ports
            )
            processes.append(process)
        }

        return processes.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    private struct ProcessDetails {
        let path: String?
        let commandLine: String?
        let cwd: String?
        let ppid: Int32?
    }

    private func getProcessDetails(for pid: Int32) -> ProcessDetails {
        let psOutput = runCommandSync("/bin/ps", arguments: ["-p", "\(pid)", "-o", "ppid=,args="])

        var ppid: Int32?
        var commandLine: String?
        var path: String?

        if let output = psOutput, !output.isEmpty {
            let trimmed = output.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            if parts.count >= 1 {
                ppid = Int32(parts[0])
            }
            if parts.count >= 2 {
                commandLine = String(parts[1])
                path = commandLine?.components(separatedBy: " ").first
            }
        }

        let cwd = getWorkingDirectory(for: pid)

        return ProcessDetails(path: path, commandLine: commandLine, cwd: cwd, ppid: ppid)
    }

    private func getWorkingDirectory(for pid: Int32) -> String? {
        let output = runCommandSync("/usr/sbin/lsof", arguments: ["-a", "-p", "\(pid)", "-d", "cwd", "-Fn"])

        guard let output = output else { return nil }

        for line in output.components(separatedBy: "\n") {
            if line.hasPrefix("n") && line.count > 1 {
                return String(line.dropFirst())
            }
        }

        return nil
    }

    private func getParentProcess(ppid: Int32?) -> ParentProcess? {
        guard let ppid = ppid, ppid > 1 else { return nil }

        let output = runCommandSync("/bin/ps", arguments: ["-p", "\(ppid)", "-o", "comm=,args="])

        guard let output = output, !output.isEmpty else { return nil }

        let lines = output.components(separatedBy: "\n")
        guard let firstLine = lines.first, !firstLine.isEmpty else { return nil }

        let parts = firstLine.trimmingCharacters(in: .whitespaces)
            .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)

        let name = parts.first.map(String.init) ?? "Unknown"
        let path = parts.count > 1 ? parts[1].components(separatedBy: " ").first : nil

        return ParentProcess(pid: ppid, name: name, path: path)
    }
}
