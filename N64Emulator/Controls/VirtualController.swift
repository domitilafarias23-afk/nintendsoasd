import SwiftUI

struct VirtualController: View {
    @ObservedObject var emulator: EmulatorManager
    let profile: N64ControlProfile
    let onStartMenu: () -> Void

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
    private let z = N64Button(rawValue: 11)!
    private let l = N64Button(rawValue: 12)!
    private let r = N64Button(rawValue: 13)!

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // Large, separated touch zones keep the game visible.
                AnalogStick(title: profile.movementLabel) { x, y in
                    emulator.setAnalog(x: x, y: y)
                }
                .frame(width: 150, height: 150)
                .position(x: proxy.size.width * 0.16, y: proxy.size.height * 0.73)

                // The auxiliary D-pad is useful in games that rely on digital movement.
                VStack(spacing: 3) {
                    key("▲", up, diameter: 29)
                    HStack(spacing: 3) {
                        key("◀", left, diameter: 29)
                        key("▶", right, diameter: 29)
                    }
                    key("▼", down, diameter: 29)
                }
                .padding(8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 19))
                .overlay(RoundedRectangle(cornerRadius: 19).stroke(.white.opacity(0.22), lineWidth: 1))
                .opacity(0.78)
                .position(x: proxy.size.width * 0.09, y: proxy.size.height * 0.29)

                // N64 action buttons adapt their labels to the selected ROM.
                HStack(spacing: 12) {
                    key(profile.bLabel, buttonB, diameter: 62)
                    key(profile.aLabel, buttonA, diameter: 70)
                }
                .position(x: proxy.size.width * 0.85, y: proxy.size.height * 0.75)

                // C-buttons map to the N64 C-pad and right analog axes.
                VStack(spacing: 4) {
                    Text(profile.cameraLabel)
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(.white.opacity(0.88))
                    key("C▲", cUp, diameter: 39)
                    HStack(spacing: 4) {
                        key("C◀", cLeft, diameter: 39)
                        key("C▶", cRight, diameter: 39)
                    }
                    key("C▼", cDown, diameter: 39)
                }
                .padding(8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23))
                .overlay(RoundedRectangle(cornerRadius: 23).stroke(.white.opacity(0.25), lineWidth: 1))
                .position(x: proxy.size.width * 0.72, y: proxy.size.height * 0.30)

                key(profile.zLabel, z, diameter: 57)
                    .position(x: proxy.size.width * 0.49, y: proxy.size.height * 0.91)

                key("L", l, diameter: 43)
                    .position(x: proxy.size.width * 0.07, y: proxy.size.height * 0.09)

                key("R", r, diameter: 43)
                    .position(x: proxy.size.width * 0.80, y: proxy.size.height * 0.10)

                Button(action: onStartMenu) {
                    HStack(spacing: 5) {
                        Image(systemName: "square.grid.2x2.fill")
                        Text("START")
                    }
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: 39)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.45), lineWidth: 1))
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
                .position(x: proxy.size.width * 0.91, y: proxy.size.height * 0.12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(true)
    }

    private func key(_ title: String, _ button: N64Button, diameter: CGFloat) -> some View {
        TouchKey(title: title, diameter: diameter) { pressed in
            emulator.setButton(button, pressed: pressed)
        }
    }
}

private struct AnalogStick: View {
    let title: String
    let onChange: (Int16, Int16) -> Void

    @State private var knob = CGSize.zero
    @State private var isDragging = false

    private let travel: CGFloat = 43

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)

            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.19), Color.black.opacity(0.70)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(Circle().stroke(.white.opacity(0.48), lineWidth: 2))
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 5)

                Circle()
                    .fill(Color.black.opacity(0.34))
                    .frame(width: 100, height: 100)
                    .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 1))

                Circle()
                    .stroke(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                    .frame(width: 72, height: 72)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.cyan.opacity(0.98), Color.blue.opacity(0.74)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 54, height: 54)
                    .overlay(Circle().stroke(.white.opacity(0.82), lineWidth: 1.5))
                    .overlay(
                        Image(systemName: "dot.circle.and.hand.point.up.left.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                    )
                    .shadow(color: .cyan.opacity(0.28), radius: 8, y: 3)
                    .position(x: center.x + knob.width, y: center.y + knob.height)

                VStack {
                    Text(title)
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer()
                }
                .padding(.top, 9)
                .allowsHitTesting(false)
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        isDragging = true
                        let dx = value.location.x - center.x
                        let dy = value.location.y - center.y
                        let distance = hypot(dx, dy)
                        let scale = distance > travel ? travel / distance : 1
                        let x = dx * scale
                        let y = dy * scale

                        knob = CGSize(width: x, height: y)
                        let normalizedX = abs(x / travel) < 0.07 ? 0 : x / travel
                        let normalizedY = abs(y / travel) < 0.07 ? 0 : y / travel
                        onChange(
                            Int16(max(-32767, min(32767, normalizedX * 32767))),
                            Int16(max(-32767, min(32767, normalizedY * 32767)))
                        )
                    }
                    .onEnded { _ in
                        isDragging = false
                        withAnimation(.spring(response: 0.20, dampingFraction: 0.68)) {
                            knob = .zero
                        }
                        onChange(0, 0)
                    }
            )
            .overlay(
                Circle()
                    .stroke(isDragging ? Color.cyan.opacity(0.6) : .clear, lineWidth: 3)
                    .padding(3)
                    .allowsHitTesting(false)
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
            .font(.system(size: diameter < 48 ? 10 : 11, weight: .heavy, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.58)
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(
                Circle().fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.20, green: 0.65, blue: 0.95).opacity(isDown ? 0.98 : 0.78),
                            Color(red: 0.07, green: 0.20, blue: 0.43).opacity(isDown ? 0.96 : 0.82)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            )
            .overlay(Circle().stroke(.white.opacity(isDown ? 0.92 : 0.48), lineWidth: isDown ? 2 : 1))
            .shadow(color: .black.opacity(0.34), radius: isDown ? 2 : 7, y: isDown ? 1 : 4)
            .scaleEffect(isDown ? 0.93 : 1)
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
