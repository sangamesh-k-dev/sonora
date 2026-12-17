package com.sonora.sonora

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.Visualizer
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

class MainActivity : AudioServiceActivity() {
    private val methodChannelName = "com.sonora.sonora/audio_visualizer"
    private val eventChannelName = "com.sonora.sonora/audio_visualizer_stream"
    private val torchChannelName = "com.sonora.sonora/torch"

    private var visualizer: Visualizer? = null
    private var audioRecord: AudioRecord? = null
    @Volatile
    private var isMicRunning = false
    private var micThread: Thread? = null

    private var eventSink: EventChannel.EventSink? = null
    private var currentSessionId: Int? = null
    private var zeroFrameStreak = 0
    private var triedGlobalFallback = false
    private var torchCameraId: String? = null
    private var maxTorchStrength = 1
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, torchChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setTorch" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setTorchLevel(if (enabled) 1.0 else 0.0)
                        result.success(true)
                    }
                    "setTorchLevel" -> {
                        val level = call.argument<Double>("level") ?: 0.0
                        setTorchLevel(level)
                        result.success(true)
                    }
                    "supportsVariableTorch" -> {
                        ensureTorchCamera()
                        result.success(maxTorchStrength > 1)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    stopAllAnalyzers()
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val sessionId = call.argument<Int>("sessionId") ?: 0
                        val mode = call.argument<String>("mode") ?: "auto"
                        triedGlobalFallback = false
                        val started = startAnalyzer(sessionId, mode)
                        result.success(started)
                    }
                    "stop" -> {
                        stopAllAnalyzers()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasRecordPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun startAnalyzer(sessionId: Int, mode: String): Boolean {
        if (!hasRecordPermission()) return false

        if (mode == "mic") {
            if (isMicRunning) return true
            stopAllAnalyzers()
            return startMicPcmFft()
        }

        val targetId = if (sessionId > 0) sessionId else 0
        if (currentSessionId == targetId && visualizer?.enabled == true) {
            return true
        }

        stopAllAnalyzers()
        if (tryAttachVisualizer(targetId)) {
            return true
        }
        if (targetId != 0 && !triedGlobalFallback) {
            triedGlobalFallback = true
            if (tryAttachVisualizer(0)) {
                return true
            }
        }
        return startMicPcmFft()
    }

    private fun tryAttachVisualizer(sessionId: Int): Boolean {
        return try {
            val sizeRange = Visualizer.getCaptureSizeRange()
            val targetCaptureSize = min(512, sizeRange[1]).coerceAtLeast(sizeRange[0])
            zeroFrameStreak = 0
            val vis = Visualizer(sessionId).apply {
                captureSize = targetCaptureSize
                try {
                    scalingMode = Visualizer.SCALING_MODE_NORMALIZED
                } catch (_: Throwable) {
                }
                setDataCaptureListener(
                    object : Visualizer.OnDataCaptureListener {
                        override fun onWaveFormDataCapture(
                            visualizer: Visualizer?,
                            waveform: ByteArray?,
                            samplingRate: Int,
                        ) {}

                        override fun onFftDataCapture(
                            visualizer: Visualizer?,
                            fft: ByteArray?,
                            samplingRate: Int,
                        ) {
                            if (fft == null || fft.size < 16) return
                            val bands = computeVisualizerBands(fft)
                            val overall = bands[3]
                            if (overall < 0.005) {
                                zeroFrameStreak++
                                if (sessionId != 0 && !triedGlobalFallback && zeroFrameStreak > 18) {
                                    triedGlobalFallback = true
                                    mainHandler.post {
                                        stopVisualizerOnly()
                                        if (!tryAttachVisualizer(0)) {
                                            startMicPcmFft()
                                        }
                                    }
                                    return
                                } else if (sessionId == 0 && zeroFrameStreak > 24) {
                                    // Bluetooth / audio offload active: switch seamlessly to live Mic PCM FFT
                                    mainHandler.post {
                                        stopVisualizerOnly()
                                        startMicPcmFft()
                                    }
                                    return
                                }
                            } else {
                                zeroFrameStreak = 0
                            }
                            mainHandler.post {
                                eventSink?.success(bands)
                            }
                        }
                    },
                    Visualizer.getMaxCaptureRate() / 2,
                    false,
                    true,
                )
                enabled = true
            }
            visualizer = vis
            currentSessionId = sessionId
            true
        } catch (_: Throwable) {
            stopVisualizerOnly()
            false
        }
    }

    private fun startMicPcmFft(): Boolean {
        if (!hasRecordPermission() || isMicRunning) return isMicRunning
        val sampleRate = 22050
        val fftSize = 1024
        val minBuf = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBuf <= 0) return false

        return try {
            val recorder = AudioRecord(
                MediaRecorder.AudioSource.MIC,
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(minBuf, fftSize * 2),
            )
            if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                recorder.release()
                return false
            }

            audioRecord = recorder
            isMicRunning = true
            recorder.startRecording()

            micThread = thread(start = true, isDaemon = true, name = "sonora-mic-fft") {
                val pcm = ShortArray(fftSize)
                val real = DoubleArray(fftSize)
                val imag = DoubleArray(fftSize)
                val hann = DoubleArray(fftSize) { i ->
                    0.5 * (1.0 - cos(2.0 * PI * i / (fftSize - 1)))
                }

                while (isMicRunning) {
                    val read = recorder.read(pcm, 0, fftSize)
                    if (read <= 0) continue
                    for (i in 0 until fftSize) {
                        real[i] = if (i < read) (pcm[i] / 32768.0) * hann[i] else 0.0
                        imag[i] = 0.0
                    }
                    fftRadix2(real, imag)
                    val bands = computeMicBands(real, imag, fftSize)
                    mainHandler.post {
                        if (isMicRunning) {
                            eventSink?.success(bands)
                        }
                    }
                }
            }
            true
        } catch (_: SecurityException) {
            stopMicOnly()
            false
        } catch (_: Throwable) {
            stopMicOnly()
            false
        }
    }

    private fun fftRadix2(real: DoubleArray, imag: DoubleArray) {
        val n = real.size
        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while (j and bit != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j xor bit
            if (i < j) {
                val tr = real[i]
                real[i] = real[j]
                real[j] = tr
                val ti = imag[i]
                imag[i] = imag[j]
                imag[j] = ti
            }
        }

        var len = 2
        while (len <= n) {
            val angle = -2.0 * PI / len
            val wlenRe = cos(angle)
            val wlenIm = sin(angle)
            var i = 0
            while (i < n) {
                var wRe = 1.0
                var wIm = 0.0
                for (k in 0 until len / 2) {
                    val uRe = real[i + k]
                    val uIm = imag[i + k]
                    val idx = i + k + len / 2
                    val vRe = real[idx] * wRe - imag[idx] * wIm
                    val vIm = real[idx] * wIm + imag[idx] * wRe
                    real[i + k] = uRe + vRe
                    imag[i + k] = uIm + vIm
                    real[idx] = uRe - vRe
                    imag[idx] = uIm - vIm
                    val nextWRe = wRe * wlenRe - wIm * wlenIm
                    wIm = wRe * wlenIm + wIm * wlenRe
                    wRe = nextWRe
                }
                i += len
            }
            len = len shl 1
        }
    }

    private fun computeMicBands(real: DoubleArray, imag: DoubleArray, fftSize: Int): List<Double> {
        val half = fftSize / 2
        fun bandEnergy(startBin: Int, endBin: Int): Double {
            val s = startBin.coerceIn(1, half - 1)
            val e = endBin.coerceIn(s, half - 1)
            var sum = 0.0
            var peak = 0.0
            var count = 0
            for (k in s..e) {
                val mag = hypot(real[k], imag[k])
                sum += mag
                if (mag > peak) peak = mag
                count++
            }
            if (count == 0) return 0.0
            val avg = sum / count
            val raw = (avg * 0.65 + peak * 0.35) / 14.0
            // Soft noise gate so room silence remains calm
            val gated = (raw - 0.025).coerceAtLeast(0.0)
            return sqrt(gated).coerceIn(0.0, 1.0)
        }

        val bass = bandEnergy(2, 9)
        val mid = bandEnergy(10, 74)
        val treble = bandEnergy(75, 280)
        val overall = ((bass * 0.50) + (mid * 0.35) + (treble * 0.15)).coerceIn(0.0, 1.0)

        val result = ArrayList<Double>(20)
        result.add(bass)
        result.add(mid)
        result.add(treble)
        result.add(overall)
        for (i in 0 until 16) {
            val t0 = i / 16.0
            val t1 = (i + 1) / 16.0
            val b0 = 2 + ((t0 * t0) * 260).toInt()
            val b1 = (2 + ((t1 * t1) * 260).toInt()).coerceAtLeast(b0)
            result.add(bandEnergy(b0, b1))
        }
        return result
    }

    private fun computeVisualizerBands(fft: ByteArray): List<Double> {
        val binCount = fft.size / 2
        if (binCount <= 4) return List(20) { 0.0 }

        fun avgBand(startBin: Int, endBin: Int): Double {
            val s = startBin.coerceIn(1, binCount - 1)
            val e = endBin.coerceIn(s, binCount - 1)
            var peak = 0.0
            var sum = 0.0
            var count = 0
            for (k in s..e) {
                val re = fft[2 * k].toDouble()
                val im = fft[2 * k + 1].toDouble()
                val mag = hypot(re, im)
                sum += mag
                if (mag > peak) peak = mag
                count++
            }
            if (count == 0) return 0.0
            val avg = sum / count
            val blended = (avg * 0.6 + peak * 0.4) / 48.0
            return sqrt(blended.coerceAtLeast(0.0)).coerceIn(0.0, 1.0)
        }

        val bass = avgBand(1, 5)
        val mid = avgBand(6, 20)
        val treble = avgBand(21, min(64, binCount - 1))
        val overall = ((bass * 0.5) + (mid * 0.35) + (treble * 0.15)).coerceIn(0.0, 1.0)

        val result = ArrayList<Double>(20)
        result.add(bass)
        result.add(mid)
        result.add(treble)
        result.add(overall)

        val maxBin = min(80, binCount - 1)
        for (i in 0 until 16) {
            val t0 = i / 16.0
            val t1 = (i + 1) / 16.0
            val b0 = 1 + ((t0 * t0) * (maxBin - 1)).toInt()
            val b1 = (1 + ((t1 * t1) * (maxBin - 1)).toInt()).coerceAtLeast(b0)
            result.add(avgBand(b0, b1))
        }
        return result
    }

    private fun stopVisualizerOnly() {
        currentSessionId = null
        zeroFrameStreak = 0
        try {
            visualizer?.enabled = false
            visualizer?.release()
        } catch (_: Throwable) {
        }
        visualizer = null
    }

    private fun stopMicOnly() {
        isMicRunning = false
        try {
            audioRecord?.stop()
        } catch (_: Throwable) {
        }
        try {
            audioRecord?.release()
        } catch (_: Throwable) {
        }
        audioRecord = null
        micThread = null
    }

    private fun ensureTorchCamera(): Pair<CameraManager, String>? {
        val cm = getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return null
        if (torchCameraId == null) {
            for (id in cm.cameraIdList) {
                val chars = cm.getCameraCharacteristics(id)
                val hasFlash = chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                val facingBack = chars.get(CameraCharacteristics.LENS_FACING) ==
                    CameraCharacteristics.LENS_FACING_BACK
                if (hasFlash && facingBack) {
                    torchCameraId = id
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        maxTorchStrength = chars.get(
                            CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL,
                        ) ?: 1
                    }
                    break
                }
            }
        }
        val camId = torchCameraId ?: return null
        return Pair(cm, camId)
    }

    private fun setTorchLevel(level: Double) {
        try {
            val (cm, camId) = ensureTorchCamera() ?: return
            val clamped = level.coerceIn(0.0, 1.0)
            if (clamped <= 0.04) {
                cm.setTorchMode(camId, false)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && maxTorchStrength > 1) {
                try {
                    val strength = (clamped * maxTorchStrength).roundToInt().coerceIn(1, maxTorchStrength)
                    cm.turnOnTorchWithStrengthLevel(camId, strength)
                } catch (_: Throwable) {
                    cm.setTorchMode(camId, true)
                }
            } else {
                cm.setTorchMode(camId, true)
            }
        } catch (_: Throwable) {
        }
    }

    private fun stopAllAnalyzers() {
        stopVisualizerOnly()
        stopMicOnly()
    }

    override fun onPause() {
        setTorchLevel(0.0)
        super.onPause()
    }

    override fun onDestroy() {
        setTorchLevel(0.0)
        stopAllAnalyzers()
        super.onDestroy()
    }
}
