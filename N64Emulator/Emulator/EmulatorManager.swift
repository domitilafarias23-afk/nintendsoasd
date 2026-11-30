import Foundation
import Combine
import UIKit

struct SaveStateSlot: Identifiable {
    let id: Int
    let savedAt: Date?
    let thumbnail: UIImage?

    var isAvailable: Bool { savedAt != nil }
}

@MainActor
final class EmulatorManager: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false
    @Published private(set) var currentFrame: UIImage?
    @Published private(set) var gameTitle = "NINTENDO 64"
    @Published private(set) var controlProfile = N64ControlProfile(
        gameTitle: "NINTENDO 64",
        movementLabel: "MOVER",
        aLabel: "A",
        bLabel: "B",
        zLabel: "Z",
        cameraLabel: "C"
    )
    @Published private(set) var saveSlots: [SaveStateSlot] = []
    @Published private(set) var performance = EmulatorPerformance()
    @Published private(set) var analogInputX: Int16 = 0
    @Published private(set) var analogInputY: Int16 = 0
    @Published var errorMessage: String?
    @Published var saveStateNotice: String?

    private let bridge = MupenBridge()
    private let frameQueue = DispatchQueue(label: "N64Emulator.frame-loop", qos: .userInteractive)
    private var frameTimer: DispatchSourceTimer?
    private var performanceTimer: Timer?
    private var currentROMURL: URL?
    private var gameStateDirectory: URL?
    private var framesSinceLastSample = 0
    private var lastPerformanceSampleTime = ProcessInfo.processInfo.systemUptime
    private var lastProcessCPUTime = ProcessPerformanceMetrics.processCPUTimeSeconds()
    private var peakMemoryMB = 0.0

    init() {
        bridge.videoFrameHandler = { [weak self] frame in
            guard let self else { return }
            self.framesSinceLastSample += 1
            self.currentFrame = frame
        }
    }

    func load(_ romURL: URL, performancePreset: Int = 0) {
        errorMessage = nil
        saveStateNotice = nil
        currentFrame = nil
        currentROMURL = romURL
        controlProfile = N64ControlProfile.detect(for: romURL)
        gameTitle = controlProfile.gameTitle
        gameStateDirectory = makeStateDirectory(for: romURL)
        bridge.setPerformancePreset(NSInteger(performancePreset))

        do {
            if let directory = gameStateDirectory {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            try bridge.loadROM(atPath: romURL.path)
            isRunning = bridge.isRunning
            isPaused = false
            refreshSaveSlots()
            if isRunning {
                startFrameLoop()
                startPerformanceSampler()
            }
        } catch {
            isRunning = false
            isPaused = false
            errorMessage = error.localizedDescription
        }
    }

    private func makeStateDirectory(for romURL: URL) -> URL? {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let rawName = romURL.deletingPathExtension().lastPathComponent
        let safeName = rawName.replacingOccurrences(
            of: "[^A-Za-z0-9._-]+",
            with: "_",
            options: .regularExpression
        )
        return documents?
            .appendingPathComponent("Save States", isDirectory: true)
            .appendingPathComponent(safeName.isEmpty ? "Nintendo-64" : safeName, isDirectory: true)
    }

    private func slotURL(_ slot: Int, extension fileExtension: String) -> URL? {
        guard (1...5).contains(slot), let directory = gameStateDirectory else { return nil }
        return directory.appendingPathComponent("Slot-\(slot).\(fileExtension)")
    }

    private func startFrameLoop() {
        frameTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: frameQueue)
        timer.schedule(
            deadline: .now(),
            repeating: .nanoseconds(16_666_667),
            leeway: .microseconds(250)
        )
        let core = bridge
        timer.setEventHandler { [weak core] in core?.runFrame() }
        frameTimer = timer
        timer.resume()
    }

    private func startPerformanceSampler() {
        performanceTimer?.invalidate()
        framesSinceLastSample = 0
        lastPerformanceSampleTime = ProcessInfo.processInfo.systemUptime
        lastProcessCPUTime = ProcessPerformanceMetrics.processCPUTimeSeconds()
        peakMemoryMB = ProcessPerformanceMetrics.residentMemoryMB()

        performanceTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.samplePerformance()
        }
        samplePerformance()
    }

    private func samplePerformance() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(0.25, now - lastPerformanceSampleTime)
        let fps = Double(framesSinceLastSample) / elapsed
        framesSinceLastSample = 0
        lastPerformanceSampleTime = now

        let cpuTime = ProcessPerformanceMetrics.processCPUTimeSeconds()
        let cpuPercent = max(0, (cpuTime - lastProcessCPUTime) / elapsed * 100.0)
        lastProcessCPUTime = cpuTime

        let resident = ProcessPerformanceMetrics.residentMemoryMB()
        peakMemoryMB = max(peakMemoryMB, resident)

        performance = EmulatorPerformance(
            fps: fps,
            cpuPercent: cpuPercent,
            frameTimeMilliseconds: bridge.lastFrameTimeMilliseconds(),
            residentMemoryMB: resident,
            peakMemoryMB: peakMemoryMB,
            deviceMemoryMB: Double(ProcessInfo.processInfo.physicalMemory) / 1_048_576.0,
            thermalState: ProcessPerformanceMetrics.thermalDescription()
        )
    }

    func setAnalog(x: Int16, y: Int16) {
        analogInputX = x
        analogInputY = y
        guard isRunning, !isPaused else { return }
        bridge.setAnalogX(x, y: y)
    }

    func setButton(_ button: N64Button, pressed: Bool) {
        guard isRunning, !isPaused else { return }
        bridge.setButton(button, pressed: pressed)
    }

    func tapStartButton() {
        guard isRunning else { return }
        let wasPaused = isPaused
        if wasPaused {
            isPaused = false
            bridge.setPaused(false)
        }
        let start = N64Button(rawValue: 10)!
        bridge.setButton(start, pressed: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            guard let self, self.isRunning else { return }
            self.bridge.setButton(start, pressed: false)
            if wasPaused {
                self.isPaused = true
                self.bridge.setPaused(true)
            }
        }
    }

    func refreshSaveSlots() {
        let fileManager = FileManager.default
        saveSlots = (1...5).map { slot in
            guard let stateURL = slotURL(slot, extension: "state") else {
                return SaveStateSlot(id: slot, savedAt: nil, thumbnail: nil)
            }

            let attributes = try? fileManager.attributesOfItem(atPath: stateURL.path)
            let date = attributes?[.modificationDate] as? Date
            let image = UIImage(contentsOfFile: slotURL(slot, extension: "jpg")?.path ?? "")
            return SaveStateSlot(id: slot, savedAt: date, thumbnail: image)
        }
    }

    func saveState(to slot: Int) {
        guard isRunning, (1...5).contains(slot), let directory = gameStateDirectory,
              let stateURL = slotURL(slot, extension: "state") else {
            saveStateNotice = "Abra um jogo e escolha um slot entre 1 e 5."
            return
        }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try frameQueue.sync {
                try bridge.saveState(toPath: stateURL.path)
            }

            if let frame = currentFrame,
               let imageData = frame.jpegData(compressionQuality: 0.72),
               let imageURL = slotURL(slot, extension: "jpg") {
                try imageData.write(to: imageURL, options: .atomic)
            }

            refreshSaveSlots()
            saveStateNotice = "Estado salvo no Slot \(slot)."
        } catch {
            saveStateNotice = "Não foi possível salvar: \(error.localizedDescription)"
        }
    }

    func loadState(from slot: Int) {
        guard isRunning, (1...5).contains(slot),
              let stateURL = slotURL(slot, extension: "state"),
              FileManager.default.fileExists(atPath: stateURL.path) else {
            saveStateNotice = "Este slot ainda está vazio."
            return
        }

        do {
            try frameQueue.sync {
                try bridge.loadState(fromPath: stateURL.path)
            }
            saveStateNotice = "Estado do Slot \(slot) carregado."
        } catch {
            saveStateNotice = "Não foi possível carregar: \(error.localizedDescription)"
        }
    }

    func togglePause() {
        guard isRunning else { return }
        isPaused.toggle()
        bridge.setPaused(isPaused)
    }

    func stop() {
        performanceTimer?.invalidate()
        performanceTimer = nil
        frameTimer?.cancel()
        frameTimer = nil
        frameQueue.sync { bridge.stop() }
        isRunning = false
        isPaused = false
        analogInputX = 0
        analogInputY = 0
        currentFrame = nil
    }
}
