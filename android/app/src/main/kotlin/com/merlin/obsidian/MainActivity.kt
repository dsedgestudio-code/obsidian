package com.merlin.obsidian

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.audiofx.LoudnessEnhancer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "obsidian/audio"

    private var usbChannel: MethodChannel? = null
    private var mountReceiver: BroadcastReceiver? = null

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

        // The USB courier. Obsidian is meant to be HOME, so when a stick goes
        // in we are already on screen and in the foreground — which is the only
        // reason a dynamically registered receiver is enough here. A manifest
        // receiver would also fire when we are not running, but on API 28 it
        // could not then start an activity anyway (background activity limits),
        // so it would buy nothing for the case that actually matters.
        usbChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidian/usb")
        usbChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasStoragePermission" -> result.success(hasStorage())
                "requestStoragePermission" -> {
                    if (!hasStorage()) {
                        requestPermissions(
                            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE), 4711)
                    }
                    result.success(hasStorage())
                }
                else -> result.notImplemented()
            }
        }
        registerMountReceiver()
    }

    private fun hasStorage(): Boolean =
        checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED

    /**
     * MEDIA_MOUNTED carries a `file:` URI, so the filter needs the data scheme
     * declared. Without it the filter silently never matches — the receiver
     * registers fine and simply never fires, which is a miserable thing to
     * debug on a TV in another house.
     */
    private fun registerMountReceiver() {
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_MEDIA_MOUNTED)
            addDataScheme("file")
        }
        mountReceiver = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context?, intent: Intent?) {
                usbChannel?.invokeMethod("mediaMounted", intent?.data?.path)
            }
        }
        registerReceiver(mountReceiver, filter)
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
        try {
            mountReceiver?.let { unregisterReceiver(it) }
        } catch (_: Throwable) {
            // Already unregistered, or never registered. Not worth reporting.
        }
        mountReceiver = null
        usbChannel = null
        super.onDestroy()
    }
}
