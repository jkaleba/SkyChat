package com.offlinegroupmessenger.offline_group_messenger

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaDataSource
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

internal class ChatMedia(private val activity: Activity) {
    companion object {
        const val PICK_IMAGE = 4102
        const val MIC_PERMISSION = 4103
        const val SAMPLE_RATE = 16_000
        const val WAV_HEADER = 44
        private const val MAX_PCM = SAMPLE_RATE * 2 * 20
        private const val MAX_IMAGE = 640_044
        private const val IMAGE_EDGE = 1280
    }

    private val speech = ChatSpeech(activity.applicationContext)
    private var imageResult: MethodChannel.Result? = null
    private var permissionResult: MethodChannel.Result? = null
    private var recording: Recording? = null
    private var playback: Playback? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickImage" -> pickImage(result)
            "startRecording" -> requestRecording(result)
            "stopRecording" -> stopRecording(result)
            "cancelVoiceWork" -> {
                cancelVoiceWork()
                result.success(null)
            }
            "transcribe" -> {
                val bytes = voiceBytes(call)
                if (bytes == null) {
                    result.error("voice", "Invalid recording.", null)
                } else {
                    speech.transcribe(bytes, result)
                }
            }
            "play" -> {
                val bytes = voiceBytes(call)
                val owner = call.argument<Number>("owner")?.toLong()
                if (bytes == null || owner == null) {
                    result.error("voice", "Invalid voice message.", null)
                } else {
                    play(bytes, owner, result)
                }
            }
            "stopPlayback" -> {
                playback?.takeIf { it.owner == call.argument<Number>("owner")?.toLong() }
                    ?.let { finishPlayback(it) }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun voiceBytes(call: MethodCall): ByteArray? =
        call.argument<ByteArray>("bytes")?.takeIf {
            it.size in (WAV_HEADER + 2)..(WAV_HEADER + MAX_PCM)
        }

    private fun pickImage(result: MethodChannel.Result) {
        if (imageResult != null) {
            result.error("image", "An image is already being selected.", null)
            return
        }
        try {
            imageResult = result
            activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
            }, PICK_IMAGE)
        } catch (_: RuntimeException) {
            imageResult = null
            result.error("image", "Could not open the image picker.", null)
        }
    }

    fun onImageResult(resultCode: Int, data: Intent?) {
        val result = imageResult ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            imageResult = null
            result.success(null)
            return
        }
        thread(name = "SkyChat image", isDaemon = true) {
            val bytes = runCatching { resizeImage(uri) }.getOrNull()
            activity.runOnUiThread {
                if (imageResult === result) {
                    imageResult = null
                    if (bytes == null) result.error("image", "Could not prepare this image.", null)
                    else result.success(bytes)
                }
            }
        }
    }

    private fun resizeImage(uri: Uri): ByteArray? {
        val resolver = activity.contentResolver
        val bitmap = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, uri)) { decoder, info, _ ->
                val width = info.size.width
                val height = info.size.height
                val edge = maxOf(width, height)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                if (edge > IMAGE_EDGE) {
                    decoder.setTargetSize(
                        (width.toLong() * IMAGE_EDGE / edge).toInt().coerceAtLeast(1),
                        (height.toLong() * IMAGE_EDGE / edge).toInt().coerceAtLeast(1),
                    )
                }
            }
        } else {
            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
            val edge = maxOf(options.outWidth, options.outHeight)
            if (edge <= 0) return null
            options.inSampleSize = 1
            while (edge / options.inSampleSize > IMAGE_EDGE) options.inSampleSize *= 2
            options.inJustDecodeBounds = false
            resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
                ?: return null
        }
        try {
            val output = ByteArrayOutputStream()
            for (quality in 85 downTo 35 step 10) {
                output.reset()
                if (bitmap.compress(Bitmap.CompressFormat.JPEG, quality, output) &&
                    output.size() <= MAX_IMAGE) return output.toByteArray()
            }
            return null
        } finally {
            bitmap.recycle()
        }
    }

    private fun requestRecording(result: MethodChannel.Result) {
        if (recording != null || permissionResult != null) {
            result.error("recording", "A recording is already in progress.", null)
        } else if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            startRecording(result)
        } else {
            permissionResult = result
            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MIC_PERMISSION)
        }
    }

    fun onMicrophonePermission(grantResults: IntArray) {
        val result = permissionResult ?: return
        permissionResult = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) startRecording(result)
        else result.error("mic_permission", "Allow microphone access to record a voice message.", null)
    }

    @Suppress("MissingPermission")
    private fun startRecording(result: MethodChannel.Result) {
        playback?.let { finishPlayback(it) }
        speech.cancel()
        val minBuffer = AudioRecord.getMinBufferSize(
            SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBuffer <= 0) {
            result.error("recording", "This phone could not open the microphone.", null)
            return
        }
        var source: AudioRecord? = null
        try {
            val recorder = AudioRecord(
                MediaRecorder.AudioSource.MIC, SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, maxOf(minBuffer, 4096),
            )
            source = recorder
            check(recorder.state == AudioRecord.STATE_INITIALIZED)
            recorder.startRecording()
            check(recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING)
            val capture = Recording()
            thread(name = "SkyChat microphone", isDaemon = true) {
                val bytes = try {
                    val pcm = ByteArray(MAX_PCM)
                    var size = 0
                    while (capture.running && size < pcm.size) {
                        val read = recorder.read(pcm, size, minOf(2048, pcm.size - size))
                        if (read <= 0) break
                        size += read
                    }
                    if (size >= 2) wav(pcm, size and -2) else null
                } catch (_: RuntimeException) {
                    null
                } finally {
                    runCatching { recorder.stop() }
                    recorder.release()
                }
                activity.runOnUiThread {
                    if (recording === capture) {
                        capture.done = true
                        capture.bytes = bytes
                        completeRecording(capture)
                    }
                }
            }
            recording = capture
            result.success(null)
        } catch (_: RuntimeException) {
            source?.release()
            result.error("recording", "This phone could not start recording.", null)
        }
    }

    private fun stopRecording(result: MethodChannel.Result) {
        val capture = recording
        if (capture == null || capture.result != null) {
            result.error("recording", "The recording ended. Try recording again.", null)
            return
        }
        capture.result = result
        capture.running = false
        completeRecording(capture)
    }

    private fun completeRecording(capture: Recording) {
        val result = capture.result ?: return
        if (!capture.done) return
        recording = null
        val bytes = capture.bytes
        if (bytes == null) result.error("recording", "No audio was recorded. Try again.", null)
        else result.success(bytes)
    }

    private fun wav(pcm: ByteArray, size: Int): ByteArray =
        ByteBuffer.allocate(WAV_HEADER + size).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray(Charsets.US_ASCII))
            putInt(size + 36)
            put("WAVEfmt ".toByteArray(Charsets.US_ASCII))
            putInt(16)
            putShort(1) // PCM
            putShort(1) // Mono
            putInt(SAMPLE_RATE)
            putInt(SAMPLE_RATE * 2)
            putShort(2)
            putShort(16)
            put("data".toByteArray(Charsets.US_ASCII))
            putInt(size)
            put(pcm, 0, size)
        }.array()

    private fun play(bytes: ByteArray, owner: Long, result: MethodChannel.Result) {
        if (recording != null) {
            result.error("playback", "Finish recording before playing audio.", null)
            return
        }
        playback?.let { finishPlayback(it) }
        val clip = Playback(owner, MediaPlayer(), result)
        playback = clip
        try {
            clip.player.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build())
            clip.player.setDataSource(object : MediaDataSource() {
                override fun getSize(): Long = bytes.size.toLong()
                override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
                    if (size == 0) return 0
                    if (position < 0 || position >= bytes.size) return -1
                    val start = position.toInt()
                    val count = minOf(size, bytes.size - start)
                    bytes.copyInto(buffer, offset, start, start + count)
                    return count
                }
                override fun close() = Unit
            })
            clip.player.setOnPreparedListener {
                if (playback === clip) it.start()
            }
            clip.player.setOnCompletionListener { finishPlayback(clip) }
            clip.player.setOnErrorListener { _, _, _ ->
                finishPlayback(clip, "Could not play this voice message.")
                true
            }
            clip.player.prepareAsync()
        } catch (_: Exception) {
            finishPlayback(clip, "Could not play this voice message.")
        }
    }

    private fun finishPlayback(clip: Playback, error: String? = null) {
        if (playback !== clip) return
        playback = null
        clip.player.release()
        if (error == null) clip.result.success(null)
        else clip.result.error("playback", error, null)
    }

    private fun cancelVoiceWork() {
        permissionResult?.error("recording", "Recording cancelled.", null)
        permissionResult = null
        val capture = recording
        recording = null
        capture?.running = false
        capture?.result?.error("recording", "Recording cancelled.", null)
        speech.cancel()
    }

    fun onStop() {
        cancelVoiceWork()
        playback?.let { finishPlayback(it) }
    }

    fun close() {
        onStop()
        imageResult?.success(null)
        imageResult = null
    }

    private class Recording {
        @Volatile var running = true
        var done = false
        var bytes: ByteArray? = null
        var result: MethodChannel.Result? = null
    }

    private data class Playback(
        val owner: Long,
        val player: MediaPlayer,
        val result: MethodChannel.Result,
    )
}
