// SoundBloom Future iOS Reference Implementation (AVAudioSession + MPNowPlayingInfoCenter)
// Status: Architecture contract for future iOS phase.

import AVFoundation
import MediaPlayer

final class SoundBloomAudioSessionHandler {
    func configureForAudiophileBackgroundPlayback(
        onRemoteCommand: @escaping (String, Double?) -> Void
    ) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, policy: .longFormAudio)
        try session.setActive(true)

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { _ in onRemoteCommand("play", nil); return .success }
        center.pauseCommand.addTarget { _ in onRemoteCommand("pause", nil); return .success }
        center.togglePlayPauseCommand.addTarget { _ in onRemoteCommand("togglePlayPause", nil); return .success }
        center.nextTrackCommand.addTarget { _ in onRemoteCommand("next", nil); return .success }
        center.previousTrackCommand.addTarget { _ in onRemoteCommand("previous", nil); return .success }
        center.changePlaybackPositionCommand.addTarget { event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            onRemoteCommand("seek", posEvent.positionTime)
            return .success
        }
    }
}
