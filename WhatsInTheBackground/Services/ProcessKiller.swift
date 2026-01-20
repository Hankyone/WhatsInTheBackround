import Foundation
import Darwin

enum KillError: Error, LocalizedError {
    case permissionDenied
    case processNotFound
    case unknownError(Int32)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Cannot kill this process. It is owned by another user or requires elevated privileges."
        case .processNotFound:
            return "Process already terminated."
        case .unknownError(let code):
            return "Failed to kill process (error code: \(code))"
        }
    }
}

struct ProcessKiller {

    func kill(pid: Int32, force: Bool = false) throws {
        let signal: Int32 = force ? SIGKILL : SIGTERM
        let result = Darwin.kill(pid, signal)

        if result != 0 {
            let error = errno
            switch error {
            case EPERM:
                throw KillError.permissionDenied
            case ESRCH:
                throw KillError.processNotFound
            default:
                throw KillError.unknownError(error)
            }
        }
    }

    func isProcessRunning(pid: Int32) -> Bool {
        let result = Darwin.kill(pid, 0)
        return result == 0 || errno == EPERM
    }

    func forceKillAfterDelay(pid: Int32, delay: TimeInterval = 3.0) async throws {
        try kill(pid: pid, force: false)

        try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))

        if isProcessRunning(pid: pid) {
            try kill(pid: pid, force: true)
        }
    }
}
