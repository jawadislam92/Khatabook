package com.sparkingasia.duebook

import android.Manifest
import android.os.Build
import android.os.Bundle
import android.content.Intent
import android.speech.*
import android.media.AudioRecord
import android.media.AudioFormat
import android.media.MediaRecorder
import java.io.ByteArrayOutputStream
import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class VoiceInput(private val activity: MainActivity, engine: FlutterEngine) :
    RecognitionListener, DefaultLifecycleObserver {
    private var pending: MethodChannel.Result? = null
    private var speech: SpeechRecognizer? = null
    private var language = "ur-PK"
    private var offline = true
    private var recording = false

    // Hold mode: keep listening through pauses until Stop is tapped. Each
    // stretch of speech Google returns is kept and joined at the end.
    private var hold = false
    private var stopping = false
    private val heard = mutableListOf<String>()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    @Volatile private var session: Any? = null
    private val permission = activity.registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        if (!it) finish(null, "permission") else if (recording) record() else listen()
    }

    init {
        activity.lifecycle.addObserver(this)
        MethodChannel(engine.dartExecutor.binaryMessenger, "rozbook/speech").setMethodCallHandler { call, reply ->
            when {
                call.method == "cancel" -> { finish(null, "cancel"); reply.success(null) }
                call.method == "stop" -> {
                    session = null
                    if (hold && pending != null) {
                        stopping = true
                        speech?.stopListening()
                        // If Google is between stretches, finish with what we have.
                        main.postDelayed({ if (stopping) finishHeld() }, 2500)
                    }
                    reply.success(null)
                }
                call.method != "listen" && call.method != "record" -> reply.notImplemented()
                pending != null -> reply.error("busy", null, null)
                else -> {
                    language = call.argument<String>("locale") ?: "ur-PK"
                    offline = call.argument<Boolean>("offline") != false
                    hold = call.argument<Boolean>("hold") == true
                    stopping = false
                    heard.clear()
                    pending = reply
                    recording = call.method == "record"
                    permission.launch(Manifest.permission.RECORD_AUDIO)
                }
            }
        }
    }

    // 16 kHz mono PCM, kept in RAM only. Discard cancelled or stale sessions.
    @android.annotation.SuppressLint("MissingPermission")
    private fun record() {
        val reply = pending ?: return
        val token = Any()
        session = token
        Thread {
            val out = ByteArrayOutputStream()
            var mic: AudioRecord? = null
            val audio = runCatching {
                val mono = AudioFormat.CHANNEL_IN_MONO
                val pcm = AudioFormat.ENCODING_PCM_16BIT
                val source = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION,
                    16000, mono, pcm, maxOf(8192, AudioRecord.getMinBufferSize(16000,mono,pcm)))
                mic = source
                source.startRecording()
                val block = ByteArray(3200)
                while (session === token && out.size() < 384000) {
                    val n = source.read(block, 0, minOf(block.size,384000-out.size()))
                    check(n > 0)
                    out.write(block,0,n)
                }
                out.toByteArray()
            }.getOrNull()
            mic?.release()
            activity.runOnUiThread {
                if (pending === reply) {
                    session = null
                    pending = null
                    if (audio == null || audio.size < 8000) reply.error("retry",null,null)
                    else reply.success(audio)
                }
            }
        }.start()
    }

    private fun listen() {
        if (pending == null) return
        try {
            val recognizer = if (offline) {
                if (Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity))
                    return finish(null, "offline")
                SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
            } else SpeechRecognizer.createSpeechRecognizer(activity)
            speech = recognizer
            recognizer.setRecognitionListener(this)
            recognizer.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, offline)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 4)
            })
        } catch (_: Exception) { finish(null, "unavailable") }
    }

    private fun finishHeld() {
        val reply = pending ?: return
        stopping = false
        pending = null
        speech?.destroy()
        speech = null
        if (heard.isEmpty()) reply.error("empty", null, null)
        else reply.success(listOf(heard.joinToString(" ")))
    }

    // Start the next stretch on a fresh recognizer; reusing one at once fails.
    private fun again() {
        speech?.destroy()
        speech = null
        main.postDelayed({ if (pending != null && !stopping) listen() }, 150)
    }

    private fun finish(text: String?, code: String) {
        val reply = pending ?: return
        stopping = false
        pending = null
        session = null
        speech?.destroy()
        speech = null
        if (text.isNullOrBlank()) reply.error(code, null, null) else reply.success(text)
    }
    override fun onStop(owner: LifecycleOwner) { if (speech != null || session != null) finish(null,"cancel") }
    override fun onDestroy(owner: LifecycleOwner) = finish(null,"cancel")
    override fun onResults(results: Bundle) {
        val choices = results.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
        if (hold) {
            choices?.firstOrNull()?.takeIf { it.isNotBlank() }?.let { heard.add(it) }
            return if (stopping || heard.size >= 20) finishHeld() else again()
        }
        if (choices.isNullOrEmpty()) return finish(null, "empty")
        val reply = pending ?: return
        pending = null
        speech?.destroy()
        speech = null
        reply.success(choices.distinct().take(4))
    }
    override fun onError(error: Int) {
        val offlineError = error == 12 || error == 13
        // 6 no speech yet, 7 nothing matched: the person is thinking. Keep going.
        if (hold && !offlineError) {
            return if (stopping) finishHeld()
            else if (error == 6 || error == 7 || error == 5 || error == 8) again()
            else if (heard.isNotEmpty()) finishHeld()
            else finish(null, "retry")
        }
        finish(null, if (offlineError) "offline" else "retry")
    }
    override fun onReadyForSpeech(params: Bundle?) {}
    override fun onBeginningOfSpeech() {}
    override fun onRmsChanged(rmsdB: Float) {}
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onEndOfSpeech() {}
    override fun onPartialResults(partialResults: Bundle?) {}
    override fun onEvent(eventType: Int, params: Bundle?) {}
}
