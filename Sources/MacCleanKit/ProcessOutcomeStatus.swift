import Foundation

public extension BoundedProcess.Outcome {
    func statusLine(name: String, success: String) -> String {
        switch self {
        case .exited(0, _, _):
            return "\(name): \(success)"
        case .timedOut:
            return "\(name): Timed out and was stopped"
        case .cancelled:
            return "\(name): Stopped"
        case .exited, .launchFailed:
            return failureDetail.isEmpty ? "\(name): Failed" : "\(name): Failed (\(failureDetail))"
        }
    }
}
