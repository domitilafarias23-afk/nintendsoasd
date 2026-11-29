import Foundation
import Combine

@MainActor
final class EmulatorManager: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false
    @Published var errorMessage: String?

    private let bridge = MupenBridge()

    func load(_ romURL: URL) {
        var error: NSError?
        guard bridge.loadROM(atPath: romURL.path, error: &error) else {
            errorMessage = error?.localizedDescription ?? "Falha ao iniciar o core."
            return
        }
        isRunning = true
        isPaused = false
    }

    func setButton(_ button: N64Button, pressed: Bool) {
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
