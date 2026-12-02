package app.soundbloom.soundbloom_mobile

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.os.Build
import android.os.Bundle
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes as Media3AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import kotlin.math.roundToInt

/**
 * Uninterrupted background playback foreground service for Android 8-15+.
 *
 * Responsibilities:
 * 1. Keeps native ExoPlayer playback running when screen is locked, screen off, or UI dismissed.
 * 2. Publishes lock-screen & notification media controls with album artwork, title, artist, and seek.
 * 3. Handles Bluetooth AVRCP media buttons, wired headset unplug, and USB DAC disconnect pause.
 * 4. Manages OS AudioFocus during incoming calls and navigation prompts.
 * 5. Drives hardware/OS Equalizer and preamp LoudnessEnhancer attached to ExoPlayer's audio session.
 */
@OptIn(UnstableApi::class)
class SoundBloomMediaService : MediaSessionService() {

    companion object {
        const val CMD_SET_CONFIG = "app.soundbloom.SET_CONFIG"
        const val CMD_SET_EQ = "app.soundbloom.SET_EQ"
        const val CMD_STOP_SERVICE = "app.soundbloom.STOP_SERVICE"
    }

    private var player: ExoPlayer? = null
    private var mediaSession: MediaSession? = null
    private var noisyReceiverRegistered = false
    private var equalizer: Equalizer? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null

    @Volatile
    var pauseOnHeadphonesDisconnected: Boolean = true

    @Volatile
    private var lastEqBypass: Boolean = true

    @Volatile
    private var lastPreampDb: Double = 0.0

    @Volatile
    private var lastBandGainsDb: DoubleArray = DoubleArray(0)

    private val becomingNoisyReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY &&
                pauseOnHeadphonesDisconnected
            ) {
                player?.pause()
            }
        }
    }

    override fun onCreate() {
        super.onCreate()

        val audioAttrs = Media3AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()

        val exoPlayer = ExoPlayer.Builder(this)
            .setAudioAttributes(audioAttrs, /* handleAudioFocus = */ true)
            .setHandleAudioBecomingNoisy(false)
            .setWakeMode(C.WAKE_MODE_NETWORK)
            .build()

        exoPlayer.addListener(object : Player.Listener {
            override fun onAudioSessionIdChanged(audioSessionId: Int) {
                attachAudioEffects(audioSessionId)
            }

            override fun onPlayerError(error: PlaybackException) {
                if (error.errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED ||
                    error.errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT
                ) {
                    exoPlayer.prepare()
                }
            }
        })

        player = exoPlayer
        attachAudioEffects(exoPlayer.audioSessionId)

        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val sessionActivity = if (launchIntent != null) {
            PendingIntent.getActivity(
                this,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        } else {
            null
        }

        val sessionCallback = object : MediaSession.Callback {
            override fun onConnect(
                session: MediaSession,
                controller: MediaSession.ControllerInfo,
            ): MediaSession.ConnectionResult {
                val base = super.onConnect(session, controller)
                val sessionCommands = base.availableSessionCommands.buildUpon()
                    .add(SessionCommand(CMD_SET_CONFIG, Bundle.EMPTY))
                    .add(SessionCommand(CMD_SET_EQ, Bundle.EMPTY))
                    .add(SessionCommand(CMD_STOP_SERVICE, Bundle.EMPTY))
                    .build()
                return MediaSession.ConnectionResult.AcceptedResultBuilder(session)
                    .setAvailableSessionCommands(sessionCommands)
                    .setAvailablePlayerCommands(base.availablePlayerCommands)
                    .build()
            }

            override fun onCustomCommand(
                session: MediaSession,
                controller: MediaSession.ControllerInfo,
                customCommand: SessionCommand,
                args: Bundle,
            ): ListenableFuture<SessionResult> {
                when (customCommand.customAction) {
                    CMD_SET_CONFIG -> {
                        pauseOnHeadphonesDisconnected =
                            args.getBoolean("pauseOnHeadphonesDisconnected", true)
                    }
                    CMD_SET_EQ -> {
                        lastEqBypass = args.getBoolean("bypass", false)
                        lastPreampDb = args.getDouble("preampDb", 0.0)
                        lastBandGainsDb = args.getDoubleArray("bandGainsDb") ?: DoubleArray(0)
                        applyAudioEffects()
                    }
                    CMD_STOP_SERVICE -> {
                        player?.stop()
                        player?.clearMediaItems()
                        stopForeground(STOP_FOREGROUND_REMOVE)
                        stopSelf()
                    }
                }
                return Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
            }
        }

        val sessionBuilder = MediaSession.Builder(this, exoPlayer)
            .setCallback(sessionCallback)
        if (sessionActivity != null) {
            sessionBuilder.setSessionActivity(sessionActivity)
        }
        mediaSession = sessionBuilder.build()

        setMediaNotificationProvider(DefaultMediaNotificationProvider(this))

        if (!noisyReceiverRegistered) {
            val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(becomingNoisyReceiver, filter, RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(becomingNoisyReceiver, filter)
            }
            noisyReceiverRegistered = true
        }
    }

    private fun attachAudioEffects(audioSessionId: Int) {
        if (audioSessionId == C.AUDIO_SESSION_ID_UNSET || audioSessionId == 0) return
        releaseAudioEffects()
        try {
            equalizer = Equalizer(0, audioSessionId)
        } catch (_: Throwable) {
            equalizer = null
        }
        try {
            loudnessEnhancer = LoudnessEnhancer(audioSessionId)
        } catch (_: Throwable) {
            loudnessEnhancer = null
        }
        applyAudioEffects()
    }

    private fun applyAudioEffects() {
        val eq = equalizer
        if (eq != null) {
            try {
                eq.enabled = !lastEqBypass
                if (!lastEqBypass && lastBandGainsDb.isNotEmpty()) {
                    val bands = eq.numberOfBands.toInt()
                    val levelRange = eq.bandLevelRange
                    val minLevel = levelRange[0].toInt()
                    val maxLevel = levelRange[1].toInt()
                    val preampOffsetDb = if (lastPreampDb < 0.0) lastPreampDb else 0.0
                    for (bandIdx in 0 until bands) {
                        val srcIdx = ((bandIdx.toDouble() / bands.coerceAtLeast(1)) *
                            lastBandGainsDb.size).toInt().coerceIn(0, lastBandGainsDb.size - 1)
                        val millibels = ((lastBandGainsDb[srcIdx] + preampOffsetDb) * 100.0)
                            .roundToInt()
                            .coerceIn(minLevel, maxLevel)
                        eq.setBandLevel(bandIdx.toShort(), millibels.toShort())
                    }
                }
            } catch (_: Throwable) {
            }
        }
        val enhancer = loudnessEnhancer
        if (enhancer != null) {
            try {
                val gainMb = (lastPreampDb * 100.0).roundToInt().coerceIn(0, 1200)
                enhancer.setTargetGain(gainMb)
                enhancer.enabled = !lastEqBypass && gainMb > 0
            } catch (_: Throwable) {
            }
        }
    }

    private fun releaseAudioEffects() {
        try {
            equalizer?.release()
        } catch (_: Throwable) {
        }
        equalizer = null
        try {
            loudnessEnhancer?.release()
        } catch (_: Throwable) {
        }
        loudnessEnhancer = null
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? {
        return mediaSession
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val currentPlayer = mediaSession?.player
        if (currentPlayer == null || !currentPlayer.playWhenReady || currentPlayer.mediaItemCount == 0) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        if (noisyReceiverRegistered) {
            unregisterReceiver(becomingNoisyReceiver)
            noisyReceiverRegistered = false
        }
        releaseAudioEffects()
        mediaSession?.run {
            player.release()
            release()
            mediaSession = null
        }
        player = null
        super.onDestroy()
    }
}
