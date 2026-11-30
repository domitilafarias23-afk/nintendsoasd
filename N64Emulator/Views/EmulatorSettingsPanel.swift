import SwiftUI

struct EmulatorSettingsPanel: View {
    @Binding var showPerformanceHUD: Bool
    @Binding var showFPS: Bool
    @Binding var showRAM: Bool
    @Binding var showCPU: Bool
    @Binding var showFrameTime: Bool
    @Binding var showThermal: Bool
    @Binding var showAnalog: Bool
    @Binding var performancePreset: Int

    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.70).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("CONFIGURAÇÕES")
                            .font(.system(size: 17, weight: .black, design: .rounded))
                            .tracking(1.1)
                        Text("DESEMPENHO E MONITORAMENTO")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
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
                    Image(systemName: "speedometer")
                        .foregroundStyle(.cyan)
                    Text("PERFIL GRÁFICO")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .tracking(1)
                }

                Picker("Perfil gráfico", selection: $performancePreset) {
                    Text("Máximo FPS").tag(0)
                    Text("Imagem filtrada").tag(1)
                }
                .pickerStyle(.segmented)
                .tint(.cyan)

                Text("O perfil usa o renderizador compatível com esta versão iOS. 'Máximo FPS' desliga o filtro de imagem; a alteração vale na próxima abertura do jogo.")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)

                Divider().overlay(.white.opacity(0.15))

                Toggle("Mostrar painel de desempenho", isOn: $showPerformanceHUD)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tint(.cyan)

                Text("ITENS DO PAINEL")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.58))

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                    settingToggle("FPS", isOn: $showFPS)
                    settingToggle("RAM usada e pico", isOn: $showRAM)
                    settingToggle("Uso de CPU", isOn: $showCPU)
                    settingToggle("Tempo por frame", isOn: $showFrameTime)
                    settingToggle("Temperatura", isOn: $showThermal)
                    settingToggle("Eixos do analógico", isOn: $showAnalog)
                }
                .font(.system(size: 10, weight: .semibold, design: .rounded))

                HStack {
                    Text("O FPS e a RAM são leituras do app em execução, não estimativas.")
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.53))
                    Spacer()
                    Button(action: onClose) {
                        Label("FECHAR", systemImage: "checkmark")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .foregroundStyle(.white)
            .padding(19)
            .frame(maxWidth: 560)
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(.regularMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.23), lineWidth: 1))
            )
            .shadow(color: .black.opacity(0.45), radius: 26, y: 12)
            .padding(.horizontal, 20)
        }
    }

    private func settingToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .tint(.cyan)
            .toggleStyle(.switch)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}
