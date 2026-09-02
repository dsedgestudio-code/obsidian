package com.merlin.obsidian

import android.Manifest
import android.content.BroadcastReceiver
import android.content.ComponentName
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
                    // Full package inventory, for the optimizer's triage list.
                    // Kept out of "collect" because that report is meant to be
                    // read by a human on a TV screen and 97 rows would bury it.
                    "inventory" -> try {
                        result.success(SystemProbe.inventory(applicationContext))
                    } catch (e: Throwable) {
                        result.success(listOf<Map<String, Any?>>())
                    }
                    // Cheap enough to poll: this is what before/after actually
                    // means when the optimizer claims it freed something.
                    "memory" -> try {
                        result.success(SystemProbe.memorySnapshot(applicationContext))
                    } catch (e: Throwable) {
                        result.success(mapOf<String, Any?>())
                    }
                    // Is there anything on this device that can answer a file
                    // pick? On a stripped TV image there often is not - this
                    // panel has no com.android.settings either - and an intent
                    // that resolves to nothing never returns a result, so the
                    // picker sits on "opening" forever with no error.
                    "canPickMedia" -> result.success(canPickMedia())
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

        // Launcher control. Everything here is about the HOME alias declared in
        // the manifest, which is the one component that decides whether this is
        // an app or an operating system.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "obsidian/launcher")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isHomeEnabled" -> result.success(homeAliasEnabled())
                    "setHomeEnabled" -> {
                        setHomeAlias(call.argument<Boolean>("enabled") ?: false)
                        result.success(homeAliasEnabled())
                    }
                    "currentHome" -> result.success(currentHome())
                    "isDefaultHome" -> result.success(currentHome() == packageName)
                    "otherHomeApps" -> result.success(otherHomeApps())
                    "openHomeSettings" -> result.success(openHomeSettings())
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Both intents file_picker can use. Either one resolving is enough; only
     * when NEITHER does is picking genuinely impossible.
     */
    private fun canPickMedia(): Boolean = try {
        val pm = packageManager
        val candidates = listOf(
            Intent(Intent.ACTION_GET_CONTENT).apply {
                type = "video/*"
                addCategory(Intent.CATEGORY_OPENABLE)
            },
            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                type = "video/*"
                addCategory(Intent.CATEGORY_OPENABLE)
            },
        )
        candidates.any {
            pm.queryIntentActivities(it, PackageManager.MATCH_DEFAULT_ONLY).isNotEmpty()
        }
    } catch (e: Throwable) {
        // Unknown is reported as "yes" so a probe failure never blocks a
        // feature that might work perfectly well.
        true
    }

    private fun homeAlias() = ComponentName(this, "$packageName.HomeActivity")

    private fun homeAliasEnabled(): Boolean =
        packageManager.getComponentEnabledSetting(homeAlias()) ==
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED

    /**
     * DONT_KILL_APP matters. Without it, changing our own component state
     * restarts the process - so the very act of switching HOME off during a
     * crash loop would kill the app before it could report that it had.
     */
    private fun setHomeAlias(enabled: Boolean) {
        packageManager.setComponentEnabledSetting(
            homeAlias(),
            if (enabled) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
    }

    private fun homeIntent() = Intent(Intent.ACTION_MAIN)
        .addCategory(Intent.CATEGORY_HOME)

    private fun currentHome(): String? = try {
        packageManager.resolveActivity(homeIntent(), PackageManager.MATCH_DEFAULT_ONLY)
            ?.activityInfo?.packageName
    } catch (e: Throwable) {
        null
    }

    /**
     * The safety assertion behind every launcher decision: if this ever returns
     * empty while we are HOME, there is nothing left to fall back to and
     * disabling ourselves would leave the TV with no launcher at all.
     */
    private fun otherHomeApps(): List<String> = try {
        packageManager
            .queryIntentActivities(homeIntent(), PackageManager.MATCH_DEFAULT_ONLY)
            .map { it.activityInfo.packageName }
            .filter { it != packageName }
            .distinct()
    } catch (e: Throwable) {
        emptyList()
    }

    /**
     * Best effort only. This panel has no com.android.settings, so the intent
     * can simply not resolve - which is fine, because the real escape is
     * disabling the alias, and that needs nobody's Settings app.
     */
    private fun openHomeSettings(): Boolean = try {
        startActivity(
            Intent(android.provider.Settings.ACTION_HOME_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Throwable) {
        false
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
