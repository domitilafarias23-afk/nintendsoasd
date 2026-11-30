import SwiftUI

struct SaveStatePanel: View {
    @ObservedObject var emulator: EmulatorManager
    let onClose: () -> Void

    @State private var selectedSlot = 1

    private var selectedInfo: SaveStateSlot? {
        emulator.saveSlots.first(where: { $0.id == selectedSlot })
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.70).ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("MENU DO EMULADOR")
                            .font(.system(size: 17, weight: .black, design: .rounded))
                            .tracking(1.1)
                        Text(emulator.gameTitle)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.cyan)
                    }
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.13), in: Circle())
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .foregroundStyle(.cyan)
                    Text("SAVE STATES")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.4)
                    Spacer()
                    Text("5 SLOTS")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.56))
                }

                HStack(spacing: 9) {
                    ForEach(1...5, id: \.self) { slot in
                        slotCard(slot)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        emulator.saveState(to: selectedSlot)
                    } label: {
                        Label("SALVAR NO SLOT \(selectedSlot)", systemImage: "square.and.arrow.down.fill")
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(Color.cyan.gradient, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(.black)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                    }
                    .buttonStyle(.plain)

                    Button {
                        emulator.loadState(from: selectedSlot)
                    } label: {
                        Label("CARREGAR", systemImage: "arrow.uturn.backward")
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.20), lineWidth: 1))
                            .foregroundStyle(.white)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedInfo?.isAvailable != true)
                    .opacity(selectedInfo?.isAvailable == true ? 1 : 0.42)
                }

                HStack(spacing: 12) {
                    Text(emulator.saveStateNotice ?? "Selecione um slot. A imagem mostra o ponto em que o jogo foi salvo.")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(2)
                    Spacer(minLength: 4)

                    Button {
                        onClose()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) {
                            emulator.tapStartButton()
                        }
                    } label: {
                        Label("START NO JOGO", systemImage: "gamecontroller.fill")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.cyan)
                    }
                    .buttonStyle(.plain)

                    Button(action: onClose) {
                        Label("CONTINUAR", systemImage: "play.fill")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: 790)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(.regularMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(.white.opacity(0.24), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.45), radius: 28, y: 12)
            .padding(.horizontal, 22)
        }
        .onAppear { emulator.refreshSaveSlots() }
    }

    @ViewBuilder
    private func slotCard(_ slot: Int) -> some View {
        let info = emulator.saveSlots.first(where: { $0.id == slot })
        let selected = selectedSlot == slot

        Button {
            selectedSlot = slot
            emulator.saveStateNotice = nil
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("SLOT \(slot)")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.cyan)
                    }
                }

                Group {
                    if let thumbnail = info?.thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Color.black.opacity(0.28)
                            Image(systemName: info?.isAvailable == true ? "photo" : "gamecontroller")
                                .font(.system(size: 23, weight: .light))
                                .foregroundStyle(.white.opacity(0.42))
                        }
                    }
                }
                .frame(height: 66)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 9))

                if let date = info?.savedAt {
                    Text(date.formatted(date: .numeric, time: .shortened))
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.64))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text("VAZIO")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.48))
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13)
                    .fill(selected ? Color.cyan.opacity(0.16) : Color.black.opacity(0.22))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13)
                    .stroke(selected ? Color.cyan : Color.white.opacity(0.14), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}
