package com.enspeak.en_speak

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import kotlin.math.abs

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "enspeak/audio")
            .setMethodCallHandler { call, result ->
                if (call.method == "trimMp3") {
                    val input = call.argument<String>("input")
                    val output = call.argument<String>("output")
                    val marginMs = call.argument<Int>("marginMs") ?: 30
                    if (input == null || output == null) {
                        result.error("args", "missing input/output", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            trimMp3ToWav(input, output, marginMs)
                            runOnUiThread { result.success(output) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("trim_failed", e.message ?: e.toString(), null) }
                        }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }
    }

    /** 把 edge-tts 的 MP3 解码为 PCM，裁掉首尾静音（保留 marginMs 余量），写成 WAV（PCM16）。 */
    private fun trimMp3ToWav(inputPath: String, outputPath: String, marginMs: Int) {
        val extractor = MediaExtractor()
        extractor.setDataSource(inputPath)
        var trackIndex = -1
        var mime = ""
        for (i in 0 until extractor.trackCount) {
            val fmt = extractor.getTrackFormat(i)
            val m = fmt.getString(MediaFormat.KEY_MIME) ?: continue
            if (m.startsWith("audio/")) {
                trackIndex = i
                mime = m
                break
            }
        }
        if (trackIndex < 0) {
            extractor.release()
            throw IllegalStateException("no audio track")
        }
        extractor.selectTrack(trackIndex)
        val format = extractor.getTrackFormat(trackIndex)
        val sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        val codec = MediaCodec.createDecoderByType(mime)
        codec.configure(format, null, null, 0)
        codec.start()
        val outPcm = ByteArrayOutputStream()
        val info = MediaCodec.BufferInfo()
        var inputDone = false
        var outputDone = false
        val timeoutUs = 10_000L
        while (!outputDone) {
            if (!inputDone) {
                val inIdx = codec.dequeueInputBuffer(timeoutUs)
                if (inIdx >= 0) {
                    val inBuf = codec.getInputBuffer(inIdx)!!
                    val size = extractor.readSampleData(inBuf, 0)
                    if (size < 0) {
                        codec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        codec.queueInputBuffer(inIdx, 0, size, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }
            val outIdx = codec.dequeueOutputBuffer(info, timeoutUs)
            if (outIdx >= 0) {
                if (info.size > 0) {
                    val outBuf = codec.getOutputBuffer(outIdx)!!
                    outBuf.position(info.offset)
                    outBuf.limit(info.offset + info.size)
                    val chunk = ByteArray(info.size)
                    outBuf.get(chunk)
                    outPcm.write(chunk)
                }
                codec.releaseOutputBuffer(outIdx, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
            }
        }
        codec.stop()
        codec.release()
        extractor.release()

        val bytes = outPcm.toByteArray()
        val totalSamples = bytes.size / 2
        val totalFrames = totalSamples / channels
        val shorts = ShortArray(totalSamples)
        for (i in shorts.indices) {
            val lo = bytes[i * 2].toInt() and 0xFF
            val hi = bytes[i * 2 + 1].toInt()
            shorts[i] = ((hi shl 8) or lo).toShort()
        }
        // 找首尾有声音的帧（阈值 ≈ -42dBFS）
        val threshold = 260
        var first = -1
        var last = -1
        for (f in 0 until totalFrames) {
            var peak = 0
            for (c in 0 until channels) {
                val v = abs(shorts[f * channels + c].toInt())
                if (v > peak) peak = v
            }
            if (peak > threshold) {
                if (first < 0) first = f
                last = f
            }
        }
        if (first < 0) {
            first = 0
            last = totalFrames - 1
        }
        val margin = sampleRate * marginMs / 1000
        val startFrame = maxOf(0, first - margin)
        val endFrame = minOf(totalFrames - 1, last + margin)
        val outFrames = endFrame - startFrame + 1
        val dataSize = outFrames * channels * 2

        val out = ByteArrayOutputStream(dataSize + 44)
        fun wInt(v: Int) {
            out.write(v and 0xFF)
            out.write((v shr 8) and 0xFF)
            out.write((v shr 16) and 0xFF)
            out.write((v shr 24) and 0xFF)
        }
        fun wShort(v: Int) {
            out.write(v and 0xFF)
            out.write((v shr 8) and 0xFF)
        }
        out.write("RIFF".toByteArray())
        wInt(36 + dataSize)
        out.write("WAVE".toByteArray())
        out.write("fmt ".toByteArray())
        wInt(16)
        wShort(1) // PCM
        wShort(channels)
        wInt(sampleRate)
        wInt(sampleRate * channels * 2)
        wShort(channels * 2)
        wShort(16)
        out.write("data".toByteArray())
        wInt(dataSize)
        for (f in startFrame..endFrame) {
            for (c in 0 until channels) {
                wShort(shorts[f * channels + c].toInt())
            }
        }
        val file = File(outputPath)
        file.parentFile?.mkdirs()
        FileOutputStream(file).use { it.write(out.toByteArray()) }
    }
}
