import SwiftUI

struct VirtualController: View {
    @ObservedObject var emulator: EmulatorManager

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                VStack(spacing: 5) {
                    key("▲", .up)
                    HStack(spacing: 18) {
                        key("◀", .left)
                        key("▶", .right)
                    }
                    key("▼", .down)
                }
                .position(x: proxy.size.width * 0.13, y: proxy.size.height * 0.67)

                HStack(spacing: 12) {
                    key("B", N64Button(rawValue: 5)!, diameter: 58)
                    key("A", .a, diameter: 58)
                }
                .position(x: proxy.size.width * 0.86, y: proxy.size.height * 0.70)

                VStack(spacing: 4) {
                    key("C▲", .cUp, diameter: 39)
                    HStack(spacing: 4) {
                        key("C◀", .cLeft, diameter: 39)
                        key("C▶", .cRight, diameter: 39)
                    }
                    key("C▼", .cDown, diameter: 39)
                }
                .position(x: proxy.size.width * 0.70, y: proxy.size.height * 0.30)

                HStack(spacing: 34) {
                    key("Z", .z, diameter: 45)
                    key("START", .start, diameter: 55)
                }
                .position(x: proxy.size.width * 0.48, y: proxy.size.height * 0.91)
            }
        }
        .allowsHitTesting(true)
    }

    private func key(_ title: String, _ button: N64Button, diameter: CGFloat = 48) -> some View {
        TouchKey(title: title, diameter: diameter) { down in
            emulator.setButton(button, pressed: down)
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
            .background(Circle().fill(Color.blue.opacity(isDown ? 0.9 : 0.48)))
            .overlay(Circle().stroke(.white.opacity(0.55), lineWidth: 1))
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
