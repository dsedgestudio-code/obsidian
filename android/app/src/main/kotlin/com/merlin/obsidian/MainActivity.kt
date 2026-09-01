package com.merlin.obsidian

import android.media.audiofx.LoudnessEnhancer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "obsidian/audio"

    /**
     * Held as a field on purpose, NOT a local.
     *
     * AudioEffect is finalized when it becomes unreachable, and a garbage
     * collected LoudnessEnhancer silently stops boosting. This is the single
     * most common reason people report "setTargetGain does nothing".
     */
    private var enhancer: LoudnessEnhancer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setBoost" -> result.success(setBoost(call.argument<Int>("millibels") ?: 0))
                    "release" -> {
                        releaseEnhancer()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        // Read-only capability probe. Separate channel so it stays independent
        // of the audio one and can be lifted out later.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidian/probe")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Cheap enough to be its own call: WebSettings answers from a
                    // static, so this avoids spinning up a throwaway WebView
                    // just to read navigator.userAgent.
                    "userAgent" -> result.success(
                        android.webkit.WebSettings.getDefaultUserAgent(applicationContext))
                    "collect" -> try {
                        result.success(SystemProbe.collect(applicationContext))
                    } catch (e: Throwable) {
                        // A probe that crashes the app it is diagnosing is
                        // worthless — report the failure as data instead.
                        result.success(mapOf("probeError" to e.toString()))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Attaches to audio session 0 — the global output mix — because
     * video_player does not expose the ExoPlayer session id. That works on
     * stock Android but is not guaranteed on every vendor ROM, and this TV is a
     * whitelabel AOSP build, so failure here is expected rather than exceptional.
     *
     * Returns false instead of throwing when the effect cannot be created or
     * enabled, so the UI can say "boost unavailable on this device" rather than
     * showing a control that does nothing.
     */
    private fun setBoost(millibels: Int): Boolean {
        return try {
            if (millibels <= 0) {
                releaseEnhancer()
                return true
            }
            if (enhancer == null) {
                enhancer = LoudnessEnhancer(0)
            }
            enhancer?.setTargetGain(millibels)
            enhancer?.enabled = true
            enhancer?.enabled == true
        } catch (e: Throwable) {
            // UnsupportedOperationException / IllegalStateException / RuntimeException
            // are all realistic here on an off-brand ROM.
            releaseEnhancer()
            false
        }
    }

    private fun releaseEnhancer() {
        try {
            enhancer?.enabled = false
            enhancer?.release()
        } catch (_: Throwable) {
            // Releasing a dead effect is not worth reporting.
        }
        enhancer = null
    }

    override fun onDestroy() {
        releaseEnhancer()
        super.onDestroy()
    }
}
