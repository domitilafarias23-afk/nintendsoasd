import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var emulator = EmulatorManager()
    @State private var showingImporter = false
    @State private var importedROMName: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if emulator.isRunning {
                ZStack {
                    MetalGameView(frame: emulator.currentFrame).ignoresSafeArea()
                    VirtualController(emulator: emulator)
                    VStack {
                        HStack {
                            Button("SAIR") { emulator.stop() }
                            Spacer()
                            Button(emulator.isPaused ? "RETOMAR" : "PAUSAR") {
                                emulator.togglePause()
                            }
                        }
                        .font(.caption.bold())
                        .padding()
                        Spacer()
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
                        Text(importedROMName).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Formatos aceitos: .z64 · .n64 · .zip")
                        .font(.caption).foregroundStyle(.secondary)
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
                emulator.load(rom)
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
    }
}
