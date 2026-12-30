import Foundation
import SyntheticConductor

guard CommandLine.arguments.count == 2 else {
    print("Usage: maestra-synth <output.mp4>\nWrites a SIMULATED conductor clip for testing.")
    exit(1)
}
do {
    try await SyntheticConductor().write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
} catch {
    print("Error: \(error.localizedDescription)")
    exit(1)
}
