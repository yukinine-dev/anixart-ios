import AVFoundation
import SwiftUI
import UIKit

/// The looping silent film of an «Обзор» banner (`image_animation`). The still picture
/// stays underneath: the layer is clear until the first frame is ready.
struct BannerVideoView: UIViewRepresentable {
    let url: URL
    let isPlaying: Bool

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.load(url)
        view.setPlaying(isPlaying)
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.load(url)
        view.setPlaying(isPlaying)
    }

    static func dismantleUIView(_ view: PlayerView, coordinator: ()) { view.stop() }

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        private var player: AVQueuePlayer?
        private var looper: AVPlayerLooper?
        private var url: URL?

        func load(_ newURL: URL) {
            guard newURL != url else { return }
            stop()
            url = newURL
            let player = AVQueuePlayer()
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: newURL))
            self.player = player
            if let layer = layer as? AVPlayerLayer {
                layer.player = player
                layer.videoGravity = .resizeAspectFill
            }
            isUserInteractionEnabled = false
        }

        func setPlaying(_ isPlaying: Bool) {
            if isPlaying { player?.play() } else { player?.pause() }
        }

        func stop() {
            player?.pause()
            looper?.disableLooping()
            looper = nil
            (layer as? AVPlayerLayer)?.player = nil
            player = nil
            url = nil
        }
    }
}
