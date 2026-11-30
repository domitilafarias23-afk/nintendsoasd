import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var emulator = EmulatorManager()
    @State private var showingImporter = false
    @State private var showingSaveStates = false
    @State private var showingSettings = false
    @State private var pausedByMenu = false
    @State private var importedROMName: String?

    @AppStorage("n64.performanceHUD.enabled") private var showPerformanceHUD = true
    @AppStorage("n64.performanceHUD.fps") private var showFPS = true
    @AppStorage("n64.performanceHUD.ram") private var showRAM = true
    @AppStorage("n64.performanceHUD.cpu") private var showCPU = true
    @AppStorage("n64.performanceHUD.frameTime") private var showFrameTime = true
    @AppStorage("n64.performanceHUD.thermal") private var showThermal = true
    @AppStorage("n64.performanceHUD.analog") private var showAnalog = false
    @AppStorage("n64.performancePreset") private var performancePreset = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if emulator.isRunning {
                ZStack {
                    MetalGameView(frame: emulator.currentFrame).ignoresSafeArea()

                    VirtualController(
                        emulator: emulator,
                        profile: emulator.controlProfile,
                        onStartMenu: presentSaveMenu
                    )

                    if showPerformanceHUD && !showSaveAndSettings {
                        VStack {
                            Spacer()
                            HStack {
                                PerformanceHUD(
                                    metrics: emulator.performance,
                                    analogX: emulator.analogInputX,
                                    analogY: emulator.analogInputY,
                                    showFPS: showFPS,
                                    showRAM: showRAM,
                                    showCPU: showCPU,
                                    showFrameTime: showFrameTime,
                                    showThermal: showThermal,
                                    showAnalog: showAnalog
                                )
                                .padding(.leading, 13)
                                .padding(.bottom, 12)
                                Spacer()
                            }
                        }
                        .allowsHitTesting(false)
                        .zIndex(1)
                    }

                    VStack {
                        HStack(spacing: 8) {
                            Button {
                                emulator.stop()
                                showingSaveStates = false
                                showingSettings = false
                            } label: {
                                toolbarButton("SAIR", icon: "xmark")
                            }

                            Spacer(minLength: 4)

                            VStack(spacing: 2) {
                                Text(emulator.gameTitle)
                                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                                    .tracking(1.0)
                                    .lineLimit(1)
                                Text(emulator.isPaused ? "PAUSADO" : "EM EXECUÇÃO")
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundStyle(emulator.isPaused ? .yellow : .green)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())

                            Spacer(minLength: 4)

                            Button {
                                presentSaveMenu()
                            } label: {
                                toolbarButton("SAVES", icon: "square.stack.3d.up.fill")
                            }

                            Button {
                                presentSettings()
                            } label: {
                                toolbarButton("CONFIG", icon: "gearshape.fill")
                            }

                            Button {
                                emulator.togglePause()
                            } label: {
                                toolbarButton(emulator.isPaused ? "PLAY" : "PAUSAR",
                                              icon: emulator.isPaused ? "play.fill" : "pause.fill")
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.top, 10)

                        Spacer()
                    }
                    .zIndex(2)

                    if showingSaveStates {
                        SaveStatePanel(emulator: emulator) {
                            dismissSaveMenu()
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        .zIndex(5)
                    }

                    if showingSettings {
                        EmulatorSettingsPanel(
                            showPerformanceHUD: $showPerformanceHUD,
                            showFPS: $showFPS,
                            showRAM: $showRAM,
                            showCPU: $showCPU,
                            showFrameTime: $showFrameTime,
                            showThermal: $showThermal,
                            showAnalog: $showAnalog,
                            performancePreset: $performancePreset
                        ) {
                            showingSettings = false
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        .zIndex(6)
                    }
                }
            } else {
                VStack(spacing: 18) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.cyan)

                    Text("N64 EMULATOR")
                        .font(.largeTitle.bold())

                    Text("iOS 18 · Mupen64Plus-Next")
                        .foregroundStyle(.cyan)

                    Button { showingImporter = true } label: {
                        Label("IMPORTAR ROM", systemImage: "folder.badge.plus")
                            .font(.headline)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 14)
                            .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 14))
                    }

                    if let importedROMName {
                        Text(importedROMName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text("Formatos aceitos: .z64 · .n64 · .zip")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text("Os saves ficam em Arquivos › No Meu iPhone › N64 Emulator.")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .padding()
            }
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.zip, .data],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let source = try result.get().first else { return }
                let rom = try ROMImporter.importFile(from: source)
                importedROMName = rom.lastPathComponent
                emulator.load(rom, performancePreset: performancePreset)
            } catch {
                emulator.errorMessage = error.localizedDescription
            }
        }
        .alert("N64 Emulator", isPresented: Binding(
            get: { emulator.errorMessage != nil },
            set: { if !$0 { emulator.errorMessage = nil } }
        )) {
            Button("OK") { emulator.errorMessage = nil }
        } message: {
            Text(emulator.errorMessage ?? "")
        }
        .animation(.easeInOut(duration: 0.18), value: showingSaveStates)
        .animation(.easeInOut(duration: 0.18), value: showingSettings)
    }

    private var showSaveAndSettings: Bool {
        showingSaveStates || showingSettings
    }

    private func presentSaveMenu() {
        if showingSettings { showingSettings = false }
        if !emulator.isPaused {
            pausedByMenu = true
            emulator.togglePause()
        } else {
            pausedByMenu = false
        }
        emulator.refreshSaveSlots()
        showingSaveStates = true
    }

    private func presentSettings() {
        if showingSaveStates { dismissSaveMenu() }
        showingSettings = true
    }

    private func dismissSaveMenu() {
        showingSaveStates = false
        if pausedByMenu && emulator.isPaused {
            emulator.togglePause()
        }
        pausedByMenu = false
    }

    private func toolbarButton(_ title: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.system(size: 9, weight: .heavy, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(height: 31)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.36), lineWidth: 1))
    }
}
