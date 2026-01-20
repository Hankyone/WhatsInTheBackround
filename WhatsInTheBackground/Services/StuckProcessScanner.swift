import Foundation

actor StuckProcessScanner {

    func scan() async throws -> [ListeningProcess] {
        let psOutput = try await runPs()
        let processes = parseStuckProcesses(psOutput)
        return processes
    }

    private func runPs() async throws -> String {
        try await runCommand("/bin/ps", arguments: ["aux"])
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
                continuation.resume(throwing: error)
                return
            }

            // Read data BEFORE waitUntilExit to avoid pipe buffer deadlock
            // (ps aux can produce >64KB output, exceeding pipe buffer capacity)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else {
                continuation.resume(throwing: NSError(domain: "StuckProcessScanner", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not decode output"]))
                return
            }

            continuation.resume(returning: output)
        }
    }

    private func parseStuckProcesses(_ output: String) -> [ListeningProcess] {
        var processes: [ListeningProcess] = []
        let lines = output.components(separatedBy: "\n")
        let currentUser = NSUserName()

        // Skip header line
        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            // ps aux columns: USER PID %CPU %MEM VSZ RSS TT STAT STARTED TIME COMMAND
            let components = trimmed.split(separator: " ", omittingEmptySubsequences: true)
            guard components.count >= 11 else { continue }

            let user = String(components[0])
            guard let pid = Int32(components[1]) else { continue }
            let state = String(components[7])
            let startTime = String(components[8])

            // Only include processes in uninterruptible (U) or zombie (Z) state
            // State column starts with the main state letter
            let isStuck = state.hasPrefix("U") || state.hasPrefix("Z")
            guard isStuck else { continue }

            // Only include current user's processes (we can't kill others anyway)
            guard user == currentUser else { continue }

            // Get command (everything from column 10 onwards)
            let commandParts = components.dropFirst(10)
            let commandLine = commandParts.joined(separator: " ")
            let processName = URL(fileURLWithPath: String(commandParts.first ?? "unknown")).lastPathComponent

            // Get executable path from command
            let executablePath = commandParts.first.map(String.init)

            // Skip slow operations (cwd, parent) for stuck processes
            // The essential info is already in ps aux output

            let process = ListeningProcess(
                pid: pid,
                name: processName,
                user: user,
                executablePath: executablePath,
                commandLine: commandLine,
                workingDirectory: nil,
                parentProcess: nil,
                ports: [],
                processType: .stuck,
                state: state,
                startTime: startTime
            )
            processes.append(process)
        }

        return processes.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }
}
