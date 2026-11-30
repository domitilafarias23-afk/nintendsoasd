import Foundation
import Combine
import UIKit

@MainActor
final class EmulatorManager: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false
    @Published private(set) var currentFrame: UIImage?
    @Published var errorMessage: String?

    private let bridge = MupenBridge()
    private let frameQueue = DispatchQueue(label: "N64Emulator.frame-loop", qos: .userInteractive)
    private var frameTimer: DispatchSourceTimer?

    init() {
        bridge.videoFrameHandler = { [weak self] frame in
            self?.currentFrame = frame
        }
    }

    func load(_ romURL: URL) {
        errorMessage = nil
        currentFrame = nil
        do {
            try bridge.loadROM(atPath: romURL.path)
            isRunning = bridge.isRunning
            isPaused = false
            if isRunning { startFrameLoop() }
        } catch {
            isRunning = false
            isPaused = false
            errorMessage = error.localizedDescription
        }
    }

    private func startFrameLoop() {
        frameTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: frameQueue)
        timer.schedule(deadline: .now(), repeating: .nanoseconds(16_666_667), leeway: .milliseconds(2))
        let core = bridge
        timer.setEventHandler { [weak core] in core?.runFrame() }
        frameTimer = timer
        timer.resume()
    }

    func setAnalog(x: Int16, y: Int16) {
        guard isRunning, !isPaused else { return }
        bridge.setAnalogX(x, y: y)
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
        frameTimer?.cancel()
        frameTimer = nil
        frameQueue.sync { bridge.stop() }
        isRunning = false
        isPaused = false
        currentFrame = nil
    }
}
