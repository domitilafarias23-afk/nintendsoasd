import SwiftUI
import MetalKit

/// Metal presentation surface. A real Mupen video plugin must publish
/// completed frame textures to this view; MTKView alone does not render N64.
struct MetalGameView: UIViewRepresentable {
    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 60
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}
}
