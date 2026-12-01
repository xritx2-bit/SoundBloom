package app.soundbloom.soundbloom_mobile

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.charset.StandardCharsets

class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL_NAME = "app.soundbloom.mobile/audio"
        private const val REQ_AUDIO_PERMISSION = 4001
        private const val REQ_OPEN_DOCUMENT = 4002
        private const val REQ_CREATE_DOCUMENT = 4003
    }

    private var methodChannel: MethodChannel? = null
    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var mediaController: MediaController? = null
    private var pendingMediaStoreResult: MethodChannel.Result? = null
    private var pendingOpenFileResult: MethodChannel.Result? = null
    private var pendingSaveFileResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var audioDeviceCallback: AudioDeviceCallback? = null

    private val positionTicker = object : Runnable {
        override fun run() {
            val ctrl = mediaController
            if (ctrl != null && ctrl.isPlaying) {
                emitPlaybackState(ctrl)
                mainHandler.postDelayed(this, 250L)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        methodChannel = channel

        registerAudioDeviceMonitor()

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "initializeMedia3Session" -> {
                    ensureMediaController {
                        result.success(null)
                    }
                }
                "getStoragePaths" -> {
                    val filesPath = filesDir.absolutePath
                    val cachePath = cacheDir.absolutePath
                    val externalPath = getExternalFilesDir(null)?.absolutePath ?: filesPath
                    result.success(
                        mapOf(
                            "filesDir" to filesPath,
                            "cacheDir" to cachePath,
                            "documentsDir" to externalPath,
                        ),
                    )
                }
                "scanMediaStore" -> {
                    handleScanMediaStore(result)
                }
                "getAudioDevices" -> {
                    result.success(queryOutputAudioDevices())
                }
                "setQueueAndPlay" -> {
                    @Suppress("UNCHECKED_CAST")
                    val items = call.argument<List<Map<String, Any?>>>("items") ?: emptyList()
                    val startIndex = call.argument<Int>("startIndex") ?: 0
                    val startPosMs = (call.argument<Number>("positionMs") ?: 0).toLong()
                    val autoPlay = call.argument<Boolean>("autoPlay") ?: true
                    ensureMediaController { ctrl ->
                        val mediaItems = items.mapNotNull { buildMediaItem(it) }
                        if (mediaItems.isEmpty()) {
                            result.error("NO_ITEMS", "No valid media items to play.", null)
                            return@ensureMediaController
                        }
                        val safeIdx = startIndex.coerceIn(0, mediaItems.size - 1)
                        ctrl.setMediaItems(mediaItems, safeIdx, startPosMs.coerceAtLeast(0L))
                        ctrl.prepare()
                        ctrl.playWhenReady = autoPlay
                        if (autoPlay) ctrl.play()
                        emitPlaybackState(ctrl)
                        result.success(true)
                    }
                }
                "play" -> {
                    mediaController?.play()
                    result.success(null)
                }
                "pause" -> {
                    mediaController?.pause()
                    result.success(null)
                }
                "seekTo" -> {
                    val posMs = (call.argument<Number>("positionMs") ?: 0).toLong()
                    mediaController?.seekTo(posMs.coerceAtLeast(0L))
                    mediaController?.let { emitPlaybackState(it) }
                    result.success(null)
                }
                "next" -> {
                    mediaController?.seekToNextMediaItem()
                    result.success(null)
                }
                "previous" -> {
                    mediaController?.seekToPreviousMediaItem()
                    result.success(null)
                }
                "setVolume" -> {
                    val vol = (call.argument<Number>("volume") ?: 1.0).toFloat().coerceIn(0f, 1f)
                    mediaController?.volume = vol
                    result.success(null)
                }
                "updateMedia3Config" -> {
                    val pauseOnDisconnect =
                        call.argument<Boolean>("pauseOnHeadphonesDisconnected") ?: true
                    val bundle = Bundle().apply {
                        putBoolean("pauseOnHeadphonesDisconnected", pauseOnDisconnect)
                    }
                    mediaController?.sendCustomCommand(
                        SessionCommand(SoundBloomMediaService.CMD_SET_CONFIG, Bundle.EMPTY),
                        bundle,
                    )
                    result.success(null)
                }
                "setEqualizer" -> {
                    val bypass = call.argument<Boolean>("bypass") ?: false
                    val preampDb = (call.argument<Number>("preampDb") ?: 0.0).toDouble()
                    val gains = call.argument<List<Number>>("bandGainsDb")
                        ?.map { it.toDouble() }
                        ?.toDoubleArray() ?: DoubleArray(0)
                    val bundle = Bundle().apply {
                        putBoolean("bypass", bypass)
                        putDouble("preampDb", preampDb)
                        putDoubleArray("bandGainsDb", gains)
                    }
                    mediaController?.sendCustomCommand(
                        SessionCommand(SoundBloomMediaService.CMD_SET_EQ, Bundle.EMPTY),
                        bundle,
                    )
                    result.success(null)
                }
                "stopMedia3Service" -> {
                    mediaController?.sendCustomCommand(
                        SessionCommand(SoundBloomMediaService.CMD_STOP_SERVICE, Bundle.EMPTY),
                        Bundle.EMPTY,
                    )
                    result.success(null)
                }
                "updateMedia3Metadata", "clearMedia3Metadata", "releaseMedia3Session" -> {
                    result.success(null)
                }
                "pickOpenFile" -> {
                    pendingOpenFileResult?.success(null)
                    pendingOpenFileResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf("text/plain", "application/xml", "text/xml", "application/json", "application/octet-stream"),
                        )
                    }
                    startActivityForResult(intent, REQ_OPEN_DOCUMENT)
                }
                "pickSaveFile" -> {
                    val suggestedName = call.argument<String>("suggestedName") ?: "theme.sbtheme"
                    val content = call.argument<String>("content") ?: ""
                    pendingSaveFileResult?.success(false)
                    pendingSaveFileResult = result
                    pendingSaveContent = content
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, suggestedName)
                    }
                    startActivityForResult(intent, REQ_CREATE_DOCUMENT)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun buildMediaItem(map: Map<String, Any?>): MediaItem? {
        val rawUri = (map["sourceUri"] as? String)?.trim() ?: return null
        if (rawUri.isEmpty()) return null

        val uri = when {
            rawUri.startsWith("http://") ||
                rawUri.startsWith("https://") ||
                rawUri.startsWith("content://") ||
                rawUri.startsWith("file://") -> Uri.parse(rawUri)
            else -> Uri.fromFile(File(rawUri))
        }

        val metaBuilder = MediaMetadata.Builder()
            .setTitle(map["title"] as? String ?: "Untitled")
            .setArtist(map["artist"] as? String ?: "Unknown Artist")
            .setAlbumTitle(map["album"] as? String ?: "Unknown Album")

        val art = (map["artworkUri"] as? String)?.trim()
        if (!art.isNullOrEmpty()) {
            val artUri = if (art.contains("://")) Uri.parse(art) else Uri.fromFile(File(art))
            metaBuilder.setArtworkUri(artUri)
        }

        return MediaItem.Builder()
            .setMediaId(map["id"] as? String ?: rawUri)
            .setUri(uri)
            .setMediaMetadata(metaBuilder.build())
            .build()
    }

    private fun ensureMediaController(onReady: (MediaController) -> Unit) {
        val existing = mediaController
        if (existing != null) {
            onReady(existing)
            return
        }
        val token = SessionToken(this, ComponentName(this, SoundBloomMediaService::class.java))
        val future = MediaController.Builder(this, token).buildAsync()
        controllerFuture = future
        future.addListener({
            try {
                val ctrl = future.get()
                mediaController = ctrl
                ctrl.addListener(object : Player.Listener {
                    override fun onIsPlayingChanged(isPlaying: Boolean) {
                        emitPlaybackState(ctrl)
                        mainHandler.removeCallbacks(positionTicker)
                        if (isPlaying) {
                            mainHandler.post(positionTicker)
                        }
                    }

                    override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                        emitPlaybackState(ctrl)
                    }

                    override fun onPlaybackStateChanged(playbackState: Int) {
                        emitPlaybackState(ctrl)
                    }
                })
                onReady(ctrl)
            } catch (_: Throwable) {
            }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun emitPlaybackState(ctrl: MediaController) {
        methodChannel?.invokeMethod(
            "onPlaybackState",
            mapOf(
                "isPlaying" to ctrl.isPlaying,
                "positionMs" to ctrl.currentPosition.coerceAtLeast(0L),
                "durationMs" to ctrl.duration.coerceAtLeast(0L),
                "currentIndex" to ctrl.currentMediaItemIndex,
                "mediaId" to (ctrl.currentMediaItem?.mediaId ?: ""),
            ),
        )
    }

    private fun handleScanMediaStore(result: MethodChannel.Result) {
        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

        if (ContextCompat.checkSelfPermission(this, perm) != PackageManager.PERMISSION_GRANTED) {
            pendingMediaStoreResult = result
            val perms = mutableListOf(perm)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) {
                perms.add(Manifest.permission.POST_NOTIFICATIONS)
            }
            ActivityCompat.requestPermissions(this, perms.toTypedArray(), REQ_AUDIO_PERMISSION)
            return
        }
        result.success(queryMediaStoreAudio())
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_AUDIO_PERMISSION) {
            val res = pendingMediaStoreResult ?: return
            pendingMediaStoreResult = null
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                res.success(queryMediaStoreAudio())
            } else {
                res.error("PERMISSION_DENIED", "Audio library permission denied by user.", null)
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_OPEN_DOCUMENT) {
            val res = pendingOpenFileResult ?: return
            pendingOpenFileResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                res.success(null)
                return
            }
            val uri = data.data!!
            try {
                val bytes = contentResolver.openInputStream(uri)?.use { stream ->
                    stream.readNBytes(512 * 1024)
                }
                if (bytes == null) {
                    res.success(null)
                } else {
                    res.success(String(bytes, StandardCharsets.UTF_8))
                }
            } catch (e: Exception) {
                res.error("READ_FAILED", e.message, null)
            }
        } else if (requestCode == REQ_CREATE_DOCUMENT) {
            val res = pendingSaveFileResult ?: return
            val content = pendingSaveContent
            pendingSaveFileResult = null
            pendingSaveContent = null
            if (resultCode != Activity.RESULT_OK || data?.data == null || content == null) {
                res.success(false)
                return
            }
            try {
                contentResolver.openOutputStream(data.data!!)?.use { out ->
                    out.write(content.toByteArray(StandardCharsets.UTF_8))
                }
                res.success(true)
            } catch (e: Exception) {
                res.error("WRITE_FAILED", e.message, null)
            }
        }
    }

    private fun queryMediaStoreAudio(): List<Map<String, Any?>> {
        val tracks = mutableListOf<Map<String, Any?>>()
        val collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val projection = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.DATA,
        )
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0"
        val sortOrder = "${MediaStore.Audio.Media.TITLE} ASC"

        contentResolver.query(collection, projection.toTypedArray(), selection, null, sortOrder)?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val durCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val trackCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
            val mimeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
            val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)

            val albumArtBase = Uri.parse("content://media/external/audio/albumart")
            while (cursor.moveToNext()) {
                val id = cursor.getLong(idCol)
                val albumId = cursor.getLong(albumIdCol)
                val contentUri = ContentUris.withAppendedId(collection, id).toString()
                val artUri = ContentUris.withAppendedId(albumArtBase, albumId).toString()
                val filePath = cursor.getString(dataCol) ?: ""
                val mime = cursor.getString(mimeCol) ?: "audio/mpeg"
                tracks.add(
                    mapOf(
                        "id" to "mediastore:$id",
                        "title" to (cursor.getString(titleCol) ?: "Unknown Title"),
                        "artist" to (cursor.getString(artistCol) ?: "Unknown Artist"),
                        "album" to (cursor.getString(albumCol) ?: "Unknown Album"),
                        "durationMs" to cursor.getLong(durCol),
                        "trackNumber" to (cursor.getInt(trackCol) % 1000),
                        "mimeType" to mime,
                        "sourceUri" to contentUri,
                        "filePath" to filePath,
                        "artworkUri" to artUri,
                    ),
                )
            }
        }
        return tracks
    }

    private fun queryOutputAudioDevices(): List<Map<String, Any?>> {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return devices.map { d ->
            val transport = when (d.type) {
                AudioDeviceInfo.TYPE_USB_DEVICE,
                AudioDeviceInfo.TYPE_USB_HEADSET,
                AudioDeviceInfo.TYPE_USB_ACCESSORY -> "usbDac"
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                AudioDeviceInfo.TYPE_BLE_HEADSET,
                AudioDeviceInfo.TYPE_BLE_SPEAKER -> "bluetooth"
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> "wiredHeadphones"
                AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
                AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> "builtIn"
                else -> "other"
            }
            mapOf(
                "id" to d.id.toString(),
                "name" to (d.productName?.toString()?.ifBlank { transport } ?: transport),
                "transport" to transport,
                "sampleRatesHz" to d.sampleRates.toList(),
            )
        }
    }

    private fun registerAudioDeviceMonitor() {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val cb = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
                methodChannel?.invokeMethod("onAudioDevicesChanged", queryOutputAudioDevices())
            }

            override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
                methodChannel?.invokeMethod("onAudioDevicesChanged", queryOutputAudioDevices())
            }
        }
        audioDeviceCallback = cb
        am.registerAudioDeviceCallback(cb, mainHandler)
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(positionTicker)
        audioDeviceCallback?.let {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            am.unregisterAudioDeviceCallback(it)
        }
        controllerFuture?.let { MediaController.releaseFuture(it) }
        mediaController = null
        super.onDestroy()
    }
}
