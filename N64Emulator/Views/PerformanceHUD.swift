import SwiftUI

struct PerformanceHUD: View {
    let metrics: EmulatorPerformance
    let analogX: Int16
    let analogY: Int16
    let showFPS: Bool
    let showRAM: Bool
    let showCPU: Bool
    let showFrameTime: Bool
    let showThermal: Bool
    let showAnalog: Bool

    private var hasRows: Bool {
        showFPS || showRAM || showCPU || showFrameTime || showThermal || showAnalog
    }

    var body: some View {
        if hasRows {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(metrics.fps >= 59 ? Color.green : (metrics.fps >= 45 ? Color.yellow : Color.orange))
                        .frame(width: 6, height: 6)
                    Text("DESEMPENHO")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .tracking(1.0)
                    Spacer(minLength: 6)
                    Text("ALVO 60")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                }

                if showFPS {
                    metricRow("FPS", value: String(format: "%.1f", metrics.fps))
                }
                if showFrameTime {
                    metricRow("FRAME", value: String(format: "%.2f ms", metrics.frameTimeMilliseconds))
                }
                if showCPU {
                    metricRow("CPU APP", value: String(format: "%.0f%%", metrics.cpuPercent))
                }
                if showRAM {
                    metricRow(
                        "RAM",
                        value: String(
                            format: "%.0f / %.0f MB",
                            metrics.residentMemoryMB,
                            metrics.deviceMemoryMB
                        )
                    )
                    metricRow("PICO RAM", value: String(format: "%.0f MB", metrics.peakMemoryMB))
                }
                if showThermal {
                    metricRow("TEMPERATURA", value: metrics.thermalState)
                }
                if showAnalog {
                    metricRow("STICK X", value: String(analogX))
                    metricRow("STICK Y", value: String(analogY))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(minWidth: 145, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.20), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 9, y: 4)
        }
    }

    private func metricRow(_ title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundStyle(.white.opacity(0.61))
            Spacer(minLength: 8)
            Text(value)
                .monospacedDigit()
                .fontWeight(.bold)
        }
        .font(.system(size: 9, weight: .medium, design: .rounded))
    }
}
