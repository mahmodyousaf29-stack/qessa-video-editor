package com.editfast.free.editfast_free

import android.content.ContentValues
import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/**
 * Android's own media tools, exposed to Dart: MediaExtractor + MediaCodec to
 * decode the audio track (silence detection), and MediaExtractor + MediaMuxer
 * to cut the video without ffmpeg. Windows keeps using ffmpeg; this class is
 * only ever called when the app runs on Android.
 */
class QessaMediaPlugin(
    private val context: Context,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {

    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Long files are refused rather than eating the phone's memory. */
    private val maxAnalysisSeconds = 15 * 60

    fun register() {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "decodeAudioPcm" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("bad_args", "path is required", null)
                    return
                }
                executor.execute {
                    try {
                        val decoded = decodeAudio(path)
                        main.post { result.success(decoded) }
                    } catch (e: Exception) {
                        main.post { result.error("decode_failed", e.message ?: e.toString(), null) }
                    }
                }
            }

            "cutSegments" -> {
                val input = call.argument<String>("path")
                val segments = call.argument<List<Map<String, Any>>>("segments")
                val name = call.argument<String>("name") ?: "qessa-cut.mp4"
                if (input == null || segments == null || segments.isEmpty()) {
                    result.error("bad_args", "path and segments are required", null)
                    return
                }
                executor.execute {
                    try {
                        val written = cutSegments(input, segments, name)
                        main.post { result.success(written) }
                    } catch (e: Exception) {
                        main.post { result.error("cut_failed", e.message ?: e.toString(), null) }
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    // ---- Audio decoding ----------------------------------------------------

    private fun decodeAudio(path: String): Map<String, Any> {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            var trackIndex = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    trackIndex = i
                    format = f
                    break
                }
            }
            if (trackIndex < 0 || format == null) {
                throw IllegalStateException("الملف مالوش مسار صوت، فمفيش سكتات تتحلل.")
            }

            val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) {
                format.getLong(MediaFormat.KEY_DURATION)
            } else 0L
            if (durationUs > maxAnalysisSeconds * 1_000_000L) {
                throw IllegalStateException(
                    "الفيديو أطول من ${maxAnalysisSeconds / 60} دقيقة. قصّه لأجزاء أصغر وحلّل كل جزء."
                )
            }

            val mime = format.getString(MediaFormat.KEY_MIME)!!
            extractor.selectTrack(trackIndex)

            val codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()

            val out = ByteArrayOutputStream()
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false
            var sourceRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else 1
            var encoding = "pcm-16bit"

            while (!outputDone) {
                if (!inputDone) {
                    val inIndex = codec.dequeueInputBuffer(10_000)
                    if (inIndex >= 0) {
                        val buffer = codec.getInputBuffer(inIndex)!!
                        val size = extractor.readSampleData(buffer, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(
                                inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM
                            )
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }

                val outIndex = codec.dequeueOutputBuffer(info, 10_000)
                if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val outFormat = codec.outputFormat
                    if (outFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                        sourceRate = outFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    }
                    if (outFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                        channels = outFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    }
                    if (outFormat.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                        encoding = when (outFormat.getInteger(MediaFormat.KEY_PCM_ENCODING)) {
                            android.media.AudioFormat.ENCODING_PCM_FLOAT -> "pcm-float"
                            else -> "pcm-16bit"
                        }
                    }
                } else if (outIndex >= 0) {
                    val buffer = codec.getOutputBuffer(outIndex)!!
                    if (info.size > 0) {
                        buffer.position(info.offset)
                        buffer.limit(info.offset + info.size)
                        appendMono(buffer, channels, encoding, out)
                    }
                    codec.releaseOutputBuffer(outIndex, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                        outputDone = true
                    }
                }
            }

            codec.stop()
            codec.release()

            if (out.size() == 0) {
                throw IllegalStateException("الصوت اتفك بس مفيش عينات، يمكن الملف تالف.")
            }
            return mapOf(
                "bytes" to out.toByteArray(),
                "sampleRate" to sourceRate,
                "channels" to 1,
                "encoding" to "s16le",
            )
        } finally {
            extractor.release()
        }
    }

    /** Downmixes whatever the decoder produced into mono 16-bit PCM. */
    private fun appendMono(
        buffer: ByteBuffer,
        channels: Int,
        encoding: String,
        out: ByteArrayOutputStream,
    ) {
        val ch = if (channels < 1) 1 else channels
        if (encoding == "pcm-float") {
            val floats = buffer.order(ByteOrder.nativeOrder()).asFloatBuffer()
            val frames = floats.remaining() / ch
            val chunk = ByteBuffer.allocate(frames * 2).order(ByteOrder.LITTLE_ENDIAN)
            for (f in 0 until frames) {
                var sum = 0f
                for (c in 0 until ch) sum += floats.get()
                val mono = (sum / ch).coerceIn(-1f, 1f)
                chunk.putShort((mono * 32767f).toInt().toShort())
            }
            out.write(chunk.array(), 0, chunk.position())
        } else {
            val shorts = buffer.order(ByteOrder.nativeOrder()).asShortBuffer()
            val frames = shorts.remaining() / ch
            val chunk = ByteBuffer.allocate(frames * 2).order(ByteOrder.LITTLE_ENDIAN)
            for (f in 0 until frames) {
                var sum = 0
                for (c in 0 until ch) sum += shorts.get().toInt()
                chunk.putShort((sum / ch).toShort())
            }
            out.write(chunk.array(), 0, chunk.position())
        }
    }

    // ---- Cutting -----------------------------------------------------------

    private fun cutSegments(
        inputPath: String,
        segments: List<Map<String, Any>>,
        fileName: String,
    ): Map<String, Any> {
        val target = openOutput(fileName)
        val muxer = MediaMuxer(target.descriptor, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var muxerStarted = false
        try {
            videoExtractor.setDataSource(inputPath)
            audioExtractor.setDataSource(inputPath)

            val videoTrack = findTrack(videoExtractor, "video/")
            val audioTrack = findTrack(audioExtractor, "audio/")
            if (videoTrack < 0) {
                throw IllegalStateException("الملف مالوش مسار فيديو.")
            }

            videoExtractor.selectTrack(videoTrack)
            if (audioTrack >= 0) audioExtractor.selectTrack(audioTrack)

            val videoFormat = videoExtractor.getTrackFormat(videoTrack)
            val outVideoTrack = muxer.addTrack(videoFormat)
            var outAudioTrack = -1
            var audioFormat: MediaFormat? = null
            if (audioTrack >= 0) {
                audioFormat = audioExtractor.getTrackFormat(audioTrack)
                outAudioTrack = muxer.addTrack(audioFormat)
            }

            val videoMime = videoFormat.getString(MediaFormat.KEY_MIME) ?: ""
            if (!videoMime.equals("video/avc", true) && !videoMime.equals("video/hevc", true)) {
                throw IllegalStateException(
                    "التصدير على الموبايل بيشتغل مع فيديو MP4 (H.264 أو H.265). الملف ده $videoMime."
                )
            }

            muxer.start()
            muxerStarted = true

            val buffer = ByteBuffer.allocateDirect(2 * 1024 * 1024)
            val info = MediaCodec.BufferInfo()
            var offsetUs = 0L
            var writtenSamples = 0L

            for (segment in segments) {
                val startUs = ((segment["startMs"] as Number).toLong()) * 1000L
                val endUs = ((segment["endMs"] as Number).toLong()) * 1000L
                if (endUs <= startUs) continue

                // Video can only start on a keyframe: find it, and use its time
                // as this segment's zero so audio and video stay aligned.
                videoExtractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
                var originUs = -1L

                while (true) {
                    info.offset = 0
                    info.size = videoExtractor.readSampleData(buffer, 0)
                    if (info.size < 0) break
                    val pts = videoExtractor.sampleTime
                    if (pts >= endUs) break
                    if (originUs < 0) originUs = pts
                    info.presentationTimeUs = pts - originUs + offsetUs
                    info.flags = videoExtractor.sampleFlags
                    muxer.writeSampleData(outVideoTrack, buffer, info)
                    writtenSamples++
                    videoExtractor.advance()
                }

                if (originUs < 0) originUs = startUs

                if (outAudioTrack >= 0) {
                    audioExtractor.seekTo(originUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    while (true) {
                        info.offset = 0
                        info.size = audioExtractor.readSampleData(buffer, 0)
                        if (info.size < 0) break
                        val pts = audioExtractor.sampleTime
                        if (pts >= endUs) break
                        if (pts >= originUs) {
                            info.presentationTimeUs = pts - originUs + offsetUs
                            info.flags = audioExtractor.sampleFlags
                            muxer.writeSampleData(outAudioTrack, buffer, info)
                            writtenSamples++
                        }
                        audioExtractor.advance()
                    }
                }

                offsetUs += endUs - originUs
            }

            if (writtenSamples == 0L) {
                throw IllegalStateException("مفيش مقاطع اتكتبت — التايم لاين فاضي؟")
            }
        } finally {
            if (muxerStarted) {
                try {
                    muxer.stop()
                } catch (_: Exception) {
                }
            }
            try {
                muxer.release()
            } catch (_: Exception) {
            }
            videoExtractor.release()
            audioExtractor.release()
        }

        // The file is only visible in the gallery once the pending flag clears.
        try {
            target.closeable?.close()
        } catch (_: Exception) {
        }
        if (target.uri != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val done = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
            context.contentResolver.update(target.uri, done, null, null)
        }

        return mapOf(
            "path" to target.displayPath,
            "uri" to (target.uri?.toString() ?: ""),
            "fileName" to fileName,
        )
    }

    private fun findTrack(extractor: MediaExtractor, mimePrefix: String): Int {
        for (i in 0 until extractor.trackCount) {
            val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith(mimePrefix)) return i
        }
        return -1
    }

    private class OutputTarget(
        val descriptor: java.io.FileDescriptor,
        val displayPath: String,
        val uri: android.net.Uri?,
        val closeable: java.io.Closeable?,
    )

    /**
     * Android 10+ writes into Movies/Qessa through MediaStore, so the file shows
     * up in his gallery and file manager. Older versions use the app's own
     * Movies folder, which needs no permission.
     */
    private fun openOutput(fileName: String): OutputTarget {
        val relative = "Movies/Qessa"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, relative)
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val uri = context.contentResolver.insert(
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values
            )
            if (uri != null) {
                val pfd = context.contentResolver.openFileDescriptor(uri, "w")
                if (pfd != null) {
                    return OutputTarget(
                        pfd.fileDescriptor,
                        "$relative/$fileName",
                        uri,
                        pfd,
                    )
                }
            }
        }

        val dir = File(
            context.getExternalFilesDir(Environment.DIRECTORY_MOVIES) ?: context.filesDir,
            "Qessa",
        )
        dir.mkdirs()
        val file = File(dir, fileName)
        val stream = java.io.FileOutputStream(file)
        return OutputTarget(stream.fd, file.absolutePath, null, stream)
    }
}
