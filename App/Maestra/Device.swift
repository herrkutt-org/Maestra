import AVFoundation
import SwiftUI
import UIKit

/// The few things that need UIKit, kept in one place.
@MainActor
enum Device {
    static func keepAwake(_ on: Bool) { UIApplication.shared.isIdleTimerDisabled = on }

    /// Lets the video be heard even when the ring switch is off, as video apps normally do.
    static func playSoundWhenSilenced() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }
}

/// Shows an AVPlayer's picture without any controls.
struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        (view.layer as? AVPlayerLayer)?.player = player
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }
}
