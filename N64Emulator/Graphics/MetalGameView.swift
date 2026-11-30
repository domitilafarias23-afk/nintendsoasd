import SwiftUI
import UIKit

/// Displays the software-rendered XRGB8888 frames delivered by the Libretro core.
struct MetalGameView: View {
    let frame: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if let frame {
                    Image(uiImage: frame)
                        .resizable()
                        .interpolation(.none)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    ProgressView("Iniciando jogo…")
                        .tint(.white)
                        .foregroundStyle(.white)
                }
            }
        }
    }
}
