import Foundation
import Combine

@MainActor
final class EmulatorManager: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false
    @Published var errorMessage: String?

    private let bridge = MupenBridge()

    func load(_ romURL: URL) {
        errorMessage = nil

        do {
            // Objective-C imports NSError ** as Swift throwing API.
            try bridge.loadROM(atPath: romURL.path)
            isRunning = true
            isPaused = false
        } catch {
            isRunning = false
            isPaused = false
            errorMessage = error.localizedDescription
        }
    }

    func setButton(_ button: N64Button, pressed: Bool) {
        guard isRunning, !isPaused else { return }
        bridge.setButton(button, pressed: pressed)
    }

    func togglePause() {
        guard isRunning else { return }
        isPaused.toggle()
        bridge.setPaused(isPaused)
    }

    func stop() {
        bridge.stop()
        isRunning = false
        isPaused = false
    }
}
