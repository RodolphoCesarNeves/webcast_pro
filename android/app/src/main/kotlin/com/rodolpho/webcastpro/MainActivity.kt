package com.rodolpho.webcastpro

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "webcast_pro/media_remux")
            .setMethodCallHandler { call, result ->
                if (call.method != "remuxMseTracks") { result.notImplemented(); return@setMethodCallHandler }
                val paths = call.argument<List<String>>("trackPaths")
                val outputPath = call.argument<String>("outputPath")
                if (paths.isNullOrEmpty() || outputPath.isNullOrBlank()) {
                    result.error("INVALID_ARGUMENT", "Trilhas e destino são obrigatórios.", null); return@setMethodCallHandler
                }
                Thread { try { val value = remuxTracks(paths, outputPath); runOnUiThread { result.success(value) } }
                    catch (e: Exception) { runOnUiThread { result.error("REMUX_FAILED", e.message ?: "Falha ao reconstruir mídia.", null) } }
                }.start()
            }
    }

    private data class Cursor(val extractor: MediaExtractor, val muxTrack: Int, val buffer: ByteBuffer,
        var size: Int = -1, var timeUs: Long = -1L, var flags: Int = 0)

    private fun remuxTracks(paths: List<String>, outputPath: String): Map<String, Any> {
        require(paths.size in 1..8) { "Quantidade de trilhas fora do limite." }
        paths.forEach { val f = File(it); require(f.isFile && f.length() in 1..(128L * 1024L * 1024L)) { "Arquivo de trilha ausente, vazio ou acima de 128 MiB." } }
        val output = File(outputPath); output.parentFile?.mkdirs(); if (output.exists()) output.delete()
        val muxer = MediaMuxer(output.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val cursors = mutableListOf<Cursor>(); var started = false; var samples = 0L
        try {
            val kinds = mutableSetOf<String>()
            paths.forEach { path ->
                val extractor = MediaExtractor()
                try {
                    extractor.setDataSource(path)
                    var selectedAny = false
                    for (i in 0 until extractor.trackCount) {
                        val format = extractor.getTrackFormat(i)
                        val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                        val kind = when {
                            mime.startsWith("video/") -> "video"
                            mime.startsWith("audio/") -> "audio"
                            else -> continue
                        }
                        // A single SourceBuffer file can itself contain both audio
                        // and video. Keep scanning its tracks instead of stopping
                        // after the first supported track.
                        if (kind in kinds) continue
                        val capacity = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE))
                            format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceIn(65536, 8 * 1024 * 1024)
                        else 2 * 1024 * 1024
                        val muxTrack = muxer.addTrack(format)
                        extractor.selectTrack(i)
                        cursors.add(Cursor(extractor, muxTrack, ByteBuffer.allocateDirect(capacity)))
                        kinds.add(kind)
                        selectedAny = true
                    }
                    if (!selectedAny) extractor.release()
                } catch (e: Exception) { extractor.release(); throw e }
            }
            require(cursors.isNotEmpty()) { "Nenhuma trilha de áudio/vídeo compatível foi encontrada." }
            muxer.start(); started = true; cursors.forEach { readNext(it) }
            while (true) {
                val cursor = cursors.filter { it.size >= 0 }.minByOrNull { it.timeUs } ?: break
                val info = MediaCodec.BufferInfo(); info.set(0, cursor.size, cursor.timeUs, cursor.flags)
                cursor.buffer.position(0); cursor.buffer.limit(cursor.size)
                muxer.writeSampleData(cursor.muxTrack, cursor.buffer, info); samples++; readNext(cursor)
            }
            require(samples > 0) { "As trilhas não contêm amostras legíveis." }
            muxer.stop(); started = false
        } finally {
            if (started) try { muxer.stop() } catch (_: Exception) { }
            cursors.forEach { try { it.extractor.release() } catch (_: Exception) { } }; muxer.release()
        }
        require(output.isFile && output.length() > 0L) { "O MP4 reconstruído está vazio." }
        val verifier = MediaExtractor()
        try { verifier.setDataSource(output.absolutePath); require(verifier.trackCount > 0) { "MP4 sem trilhas reconhecidas." } }
        finally { verifier.release() }
        return mapOf("path" to output.absolutePath, "bytes" to output.length(), "samples" to samples, "tracks" to cursors.size)
    }

    private fun readNext(c: Cursor) {
        c.buffer.clear(); val size = c.extractor.readSampleData(c.buffer, 0)
        if (size < 0) { c.size = -1; c.timeUs = -1L; return }
        require(size <= c.buffer.capacity()) { "Amostra excede o buffer máximo suportado." }
        c.size = size; c.timeUs = c.extractor.sampleTime; c.flags = c.extractor.sampleFlags; c.extractor.advance()
    }
}
