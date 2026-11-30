import SwiftUI

struct VirtualController: View {
    @ObservedObject var emulator: EmulatorManager

    private let up = N64Button(rawValue: 0)!
    private let down = N64Button(rawValue: 1)!
    private let left = N64Button(rawValue: 2)!
    private let right = N64Button(rawValue: 3)!
    private let buttonA = N64Button(rawValue: 4)!
    private let buttonB = N64Button(rawValue: 5)!
    private let cUp = N64Button(rawValue: 6)!
    private let cDown = N64Button(rawValue: 7)!
    private let cLeft = N64Button(rawValue: 8)!
    private let cRight = N64Button(rawValue: 9)!
    private let start = N64Button(rawValue: 10)!
    private let z = N64Button(rawValue: 11)!

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // Analógico esquerdo: movimento 360° do Mario.
                AnalogStick { x, y in emulator.setAnalog(x: x, y: y) }
                    .frame(width: 142, height: 142)
                    .position(x: proxy.size.width * 0.17, y: proxy.size.height * 0.73)

                // A e B: pulo, ataque e interações.
                HStack(spacing: 13) {
                    key("B", buttonB, diameter: 58)
                    key("A", buttonA, diameter: 64)
                }
                .position(x: proxy.size.width * 0.85, y: proxy.size.height * 0.75)

                // C-direcional: câmera do Super Mario 64 (analógico direito).
                VStack(spacing: 3) {
                    key("C▲", cUp, diameter: 38)
                    HStack(spacing: 3) {
                        key("C◀", cLeft, diameter: 38)
                        key("C▶", cRight, diameter: 38)
                    }
                    key("C▼", cDown, diameter: 38)
                }
                .position(x: proxy.size.width * 0.72, y: proxy.size.height * 0.31)

                // Z: agachar; combinado com A executa salto longo/salto para trás.
                key("Z", z, diameter: 54)
                    .position(x: proxy.size.width * 0.43, y: proxy.size.height * 0.91)

                key("START", start, diameter: 48)
                    .position(x: proxy.size.width * 0.91, y: proxy.size.height * 0.12)

                // D-pad N64 mantido como controle auxiliar.
                VStack(spacing: 2) {
                    key("▲", up, diameter: 29)
                    HStack(spacing: 2) {
                        key("◀", left, diameter: 29)
                        key("▶", right, diameter: 29)
                    }
                    key("▼", down, diameter: 29)
                }
                .opacity(0.72)
                .position(x: proxy.size.width * 0.10, y: proxy.size.height * 0.32)
            }
        }
        .allowsHitTesting(true)
    }

    private func key(_ title: String, _ button: N64Button, diameter: CGFloat = 48) -> some View {
        TouchKey(title: title, diameter: diameter) { pressed in
            emulator.setButton(button, pressed: pressed)
        }
    }
}

private struct AnalogStick: View {
    let onChange: (Int16, Int16) -> Void
    @State private var knob = CGSize.zero
    private let travel: CGFloat = 43

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            ZStack {
                Circle().fill(Color.black.opacity(0.48))
                    .overlay(Circle().stroke(.white.opacity(0.65), lineWidth: 2))
                Circle().fill(Color.white.opacity(0.10))
                    .frame(width: 82, height: 82)
                Circle().fill(Color.cyan.opacity(0.82))
                    .frame(width: 49, height: 49)
                    .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1.5))
                    .shadow(radius: 4)
                    .position(x: center.x + knob.width, y: center.y + knob.height)
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dx = value.location.x - center.x
                        let dy = value.location.y - center.y
                        let distance = hypot(dx, dy)
                        let scale = distance > travel ? travel / distance : 1
                        let x = dx * scale
                        let y = dy * scale
                        knob = CGSize(width: x, height: y)
                        onChange(Int16(max(-32767, min(32767, x / travel * 32767))),
                                 Int16(max(-32767, min(32767, y / travel * 32767))))
                    }
                    .onEnded { _ in
                        withAnimation(.spring(response: 0.18, dampingFraction: 0.65)) {
                            knob = .zero
                        }
                        onChange(0, 0)
                    }
            )
        }
    }
}

private struct TouchKey: View {
    let title: String
    let diameter: CGFloat
    let onChange: (Bool) -> Void
    @State private var isDown = false

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color.blue.opacity(isDown ? 0.95 : 0.55)))
            .overlay(Circle().stroke(.white.opacity(0.65), lineWidth: 1))
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isDown else { return }
                        isDown = true
                        onChange(true)
                    }
                    .onEnded { _ in
                        isDown = false
                        onChange(false)
                    }
            )
    }
}
