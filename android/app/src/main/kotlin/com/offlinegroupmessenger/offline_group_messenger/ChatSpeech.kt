package com.offlinegroupmessenger.offline_group_messenger

import android.content.Context
import android.content.Intent
import android.media.AudioFormat
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Feeds a finished recording to Android's on-device recognizer on API 33+. */
internal class ChatSpeech(private val context: Context) {
    private val handler = Handler(Looper.getMainLooper())
    private var active: Recognition? = null

    fun transcribe(wav: ByteArray, result: MethodChannel.Result) {
        cancel()
        if (Build.VERSION.SDK_INT < 33 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(context)) {
            result.success(null)
            return
        }
        val recognizer = try {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        } catch (_: RuntimeException) {
            result.success(null)
            return
        }
        val pipe = try {
            ParcelFileDescriptor.createPipe()
        } catch (_: Exception) {
            recognizer.destroy()
            result.success(null)
            return
        }
        val recognition = Recognition(recognizer, pipe, result)
        active = recognition
        try {
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-US")
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pipe[0])
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, ChatMedia.SAMPLE_RATE)
                putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
            }
            recognizer.setRecognitionListener(recognition)
            recognizer.startListening(intent)
            handler.postDelayed(recognition.timeout, 25_000)
            thread(name = "SkyChat speech input", isDaemon = true) {
                runCatching {
                    ParcelFileDescriptor.AutoCloseOutputStream(pipe[1]).use {
                        it.write(wav, ChatMedia.WAV_HEADER, wav.size - ChatMedia.WAV_HEADER)
                    }
                }
            }
        } catch (_: RuntimeException) {
            finish(recognition, null)
        }
    }

    fun cancel() {
        active?.let { finish(it, null) }
    }

    private fun finish(recognition: Recognition, transcript: String?) {
        if (active !== recognition) return
        active = null
        handler.removeCallbacks(recognition.timeout)
        runCatching { recognition.recognizer.destroy() }
        recognition.pipe.forEach { runCatching { it.close() } }
        recognition.result.success(transcript)
    }

    private inner class Recognition(
        val recognizer: SpeechRecognizer,
        val pipe: Array<ParcelFileDescriptor>,
        val result: MethodChannel.Result,
    ) : RecognitionListener {
        private val segments = StringBuilder()
        val timeout = Runnable { finish(this, null) }

        override fun onSegmentResults(segmentResults: Bundle) {
            if (active !== this || segments.length >= 2000) return
            val text = segmentResults.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                ?.firstOrNull()?.trim()
            if (!text.isNullOrEmpty()) {
                if (segments.isNotEmpty()) segments.append(' ')
                segments.append(text.take(2000 - segments.length))
            }
        }

        override fun onEndOfSegmentedSession() {
            finish(this, segments.toString().takeIf { it.isNotBlank() })
        }

        override fun onResults(results: Bundle?) {
            // A provider can ignore the injected recording and open the microphone.
            // Accept only results from the requested segmented audio-source mode.
            finish(this, segments.toString().takeIf { it.isNotBlank() })
        }

        override fun onError(error: Int) = finish(this, null)
        override fun onReadyForSpeech(params: Bundle?) = Unit
        override fun onBeginningOfSpeech() = Unit
        override fun onRmsChanged(rmsdB: Float) = Unit
        override fun onBufferReceived(buffer: ByteArray?) = Unit
        override fun onEndOfSpeech() = Unit
        override fun onPartialResults(partialResults: Bundle?) = Unit
        override fun onEvent(eventType: Int, params: Bundle?) = Unit
    }
}
