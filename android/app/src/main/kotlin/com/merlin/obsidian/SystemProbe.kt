package com.merlin.obsidian

import android.app.ActivityManager
import android.app.admin.DevicePolicyManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaCodecList
import android.os.Build
import android.provider.Settings
import android.view.Display
import android.webkit.WebSettings

/**
 * Capability probe.
 *
 * Answers, from the device itself, the questions the OS plan currently assumes:
 * can this app become Device Owner, what actually decodes video in hardware,
 * which launcher owns HOME, what is really installed. Everything here is a READ.
 * Nothing changes device state.
 *
 * Lives in Kotlin because these are all platform APIs with no Dart equivalent —
 * `getprop` and /proc cover the rest from the Dart side.
 */
object SystemProbe {

    fun collect(ctx: Context): Map<String, Any?> = mapOf(
        "identity" to identity(),
        "display" to display(ctx),
        "memory" to memory(ctx),
        "deviceOwner" to deviceOwner(ctx),
        "launcher" to launcher(ctx),
        "packages" to packages(ctx),
        "codecs" to codecs(),
        "webview" to webview(ctx),
        "features" to features(ctx),
        "drm" to drm(),
        "googleServices" to googleServices(ctx)
    )

    /**
     * Widevine DRM. This is the usual reason Netflix does not work at all on a
     * whitelabel panel.
     *
     * Netflix requires Widevine AND a device certification Google issues per
     * model. If Widevine is missing, or the security level is L3 where the
     * service demands L1, Netflix refuses — and no amount of app-side work
     * changes that. Knowing the level turns "Netflix is broken" into either a
     * fixable config problem or a permanent hardware verdict.
     */
    private fun drm(): Map<String, Any?> {
        val widevine = java.util.UUID(-0x121074568629b532L, -0x5c37d8232ae2de13L)
        return try {
            if (!android.media.MediaDrm.isCryptoSchemeSupported(widevine)) {
                return mapOf("widevine" to "NOT SUPPORTED")
            }
            val drm = android.media.MediaDrm(widevine)
            fun prop(name: String) = try {
                drm.getPropertyString(name)
            } catch (e: Throwable) { "?" }

            val info = mapOf(
                "widevine" to "supported",
                "securityLevel" to prop("securityLevel"),
                "vendor" to prop("vendor"),
                "version" to prop("version"),
                "systemId" to prop("systemId"),
                "hdcpLevel" to try {
                    if (Build.VERSION.SDK_INT >= 28)
                        drm.connectedHdcpLevel.toString() else "n/a"
                } catch (e: Throwable) { "?" }
            )
            if (Build.VERSION.SDK_INT >= 28) drm.close() else @Suppress("DEPRECATION") drm.release()
            info
        } catch (e: Throwable) {
            mapOf("widevine" to "error: $e")
        }
    }

    /**
     * The official YouTube app is a GMS client. An absent or badly outdated
     * Play Services is a leading cause of it starting, running briefly, then
     * dying — the exact symptom described.
     */
    private fun googleServices(ctx: Context): Map<String, Any?> {
        val pm = ctx.packageManager
        fun info(pkg: String): Map<String, Any?> = try {
            val p = pm.getPackageInfo(pkg, 0)
            val ai = pm.getApplicationInfo(pkg, 0)
            mapOf(
                "installed" to true,
                "enabled" to ai.enabled,
                "versionName" to p.versionName,
                "versionCode" to if (Build.VERSION.SDK_INT >= 28)
                    p.longVersionCode else @Suppress("DEPRECATION") p.versionCode.toLong(),
                "lastUpdate" to p.lastUpdateTime
            )
        } catch (e: Throwable) {
            mapOf("installed" to false)
        }

        return mapOf(
            "playServices" to info("com.google.android.gms"),
            "playStore" to info("com.android.vending"),
            "youtube" to info("com.google.android.youtube"),
            "youtubeTv" to info("com.google.android.youtube.tv"),
            "netflix" to info("com.netflix.ninja"),
            "netflixPhone" to info("com.netflix.mediaclient")
        )
    }

    private fun identity(): Map<String, Any?> = mapOf(
        "brand" to Build.BRAND,
        "manufacturer" to Build.MANUFACTURER,
        "model" to Build.MODEL,
        "device" to Build.DEVICE,
        "product" to Build.PRODUCT,
        "board" to Build.BOARD,
        "hardware" to Build.HARDWARE,
        "bootloader" to Build.BOOTLOADER,
        "fingerprint" to Build.FINGERPRINT,
        "sdkInt" to Build.VERSION.SDK_INT,
        "release" to Build.VERSION.RELEASE,
        "securityPatch" to if (Build.VERSION.SDK_INT >= 23)
            Build.VERSION.SECURITY_PATCH else null,
        "abis" to Build.SUPPORTED_ABIS.toList(),
        "is64Bit" to Build.SUPPORTED_64_BIT_ABIS.isNotEmpty()
    )

    private fun display(ctx: Context): Map<String, Any?> {
        val wm = ctx.getSystemService(Context.WINDOW_SERVICE)
                as android.view.WindowManager
        val d: Display = wm.defaultDisplay
        val metrics = android.util.DisplayMetrics()
        @Suppress("DEPRECATION")
        d.getRealMetrics(metrics)

        // Supported modes tell us whether the panel can do 60Hz at 1080p, which
        // decides whether 60fps is even reachable.
        val modes = if (Build.VERSION.SDK_INT >= 23) {
            d.supportedModes.map {
                "${it.physicalWidth}x${it.physicalHeight}@${"%.1f".format(it.refreshRate)}"
            }
        } else emptyList()

        return mapOf(
            "widthPx" to metrics.widthPixels,
            "heightPx" to metrics.heightPixels,
            "densityDpi" to metrics.densityDpi,
            "density" to metrics.density,
            "refreshRate" to d.refreshRate,
            "supportedModes" to modes
        )
    }

    /** Public alias so the optimizer can re-read memory without a full collect. */
    fun memorySnapshot(ctx: Context): Map<String, Any?> = memory(ctx)

    /**
     * Every installed package, for the optimizer's triage list.
     *
     * Note what is deliberately NOT here: per-app memory. Since API 26,
     * getRunningAppProcesses and getRunningServices return only the caller's
     * own processes, and getPackageSizeInfo is gone. An app on this platform
     * simply cannot measure what another app is costing, and inventing a
     * number would be worse than admitting the gap - so the optimizer ranks by
     * evidence about what a package IS, and measures the result as free RAM
     * before and after.
     */
    fun inventory(ctx: Context): List<Map<String, Any?>> {
        val pm = ctx.packageManager
        val all = try {
            pm.getInstalledApplications(0)
        } catch (e: Throwable) {
            return emptyList()
        }

        return all.map { ai ->
            val pkg = ai.packageName
            mapOf(
                "packageName" to pkg,
                "label" to try {
                    pm.getApplicationLabel(ai).toString()
                } catch (e: Throwable) { pkg },
                "system" to
                    ((ai.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0),
                // An updated system app has had its APK replaced from the Play
                // Store, so disabling it reverts to the factory version rather
                // than removing it - worth telling the user apart from the rest.
                "updatedSystem" to
                    ((ai.flags and
                        android.content.pm.ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0),
                "enabled" to ai.enabled,
                "hasLauncher" to try {
                    pm.getLaunchIntentForPackage(pkg) != null
                } catch (e: Throwable) { false },
                "versionName" to try {
                    pm.getPackageInfo(pkg, 0).versionName
                } catch (e: Throwable) { null },
            )
        }.sortedBy { it["packageName"] as? String ?: "" }
    }

    private fun memory(ctx: Context): Map<String, Any?> {
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mi = ActivityManager.MemoryInfo()
        am.getMemoryInfo(mi)
        return mapOf(
            "totalBytes" to mi.totalMem,
            "availBytes" to mi.availMem,
            "lowMemory" to mi.lowMemory,
            "thresholdBytes" to mi.threshold,
            // The per-app heap cap. Exceeding this is an OOM even with free RAM,
            // which is the limit that actually bites a Flutter app.
            "appHeapMb" to am.memoryClass,
            "largeHeapMb" to am.largeMemoryClass,
            "isLowRamDevice" to if (Build.VERSION.SDK_INT >= 19)
                am.isLowRamDevice else null
        )
    }

    /**
     * The decisive section for the OS plan.
     *
     * `dpm set-device-owner` refuses if the device is already provisioned with
     * accounts or already has an owner. Reading those here says in advance
     * whether provisioning will succeed or whether a factory reset is required.
     */
    private fun deviceOwner(ctx: Context): Map<String, Any?> {
        val dpm = ctx.getSystemService(Context.DEVICE_POLICY_SERVICE)
                as DevicePolicyManager

        val accounts = try {
            android.accounts.AccountManager.get(ctx).accounts.size
        } catch (e: Throwable) {
            -1 // needs GET_ACCOUNTS; -1 means "could not read"
        }

        val provisioned = try {
            Settings.Global.getInt(ctx.contentResolver, "device_provisioned", -1)
        } catch (e: Throwable) { -1 }

        val ourPkg = ctx.packageName

        return mapOf(
            "alreadyDeviceOwner" to dpm.isDeviceOwnerApp(ourPkg),
            "anyDeviceOwnerSet" to (Build.VERSION.SDK_INT >= 21 &&
                    dpm.isDeviceOwnerApp(ourPkg)),
            "accountCount" to accounts,
            "deviceProvisioned" to provisioned,
            "adminActive" to dpm.activeAdmins?.size,
            // Provisioning is refused outright once accounts exist.
            "likelyProvisionable" to (accounts == 0)
        )
    }

    private fun launcher(ctx: Context): Map<String, Any?> {
        val pm = ctx.packageManager
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val current = pm.resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)
        val all = pm.queryIntentActivities(home, 0).map {
            it.activityInfo.packageName
        }
        return mapOf(
            "currentHome" to current?.activityInfo?.packageName,
            "allHomeApps" to all,
            "homeAppCount" to all.size
        )
    }

    private fun packages(ctx: Context): Map<String, Any?> {
        val pm = ctx.packageManager
        val all = try {
            pm.getInstalledApplications(0)
        } catch (e: Throwable) { emptyList() }

        val user = all.filter {
            (it.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) == 0
        }.map { it.packageName }

        // The hand-off plan lives or dies on whether these exist and are enabled.
        val interesting = listOf(
            "com.google.android.youtube", "com.google.android.youtube.tv",
            "com.netflix.ninja", "com.netflix.mediaclient",
            "com.amazon.amazonvideo.livingroom", "com.disney.disneyplus",
            "in.startv.hotstar", "com.google.android.videos",
            "org.videolan.vlc", "com.mxtech.videoplayer.ad",
            "com.google.android.gms", "com.android.vending",
            "com.google.android.webview", "com.android.webview",
            "com.android.settings"
        )

        val present = mutableMapOf<String, String>()
        for (p in interesting) {
            present[p] = try {
                val ai = pm.getApplicationInfo(p, 0)
                if (ai.enabled) "installed" else "DISABLED"
            } catch (e: PackageManager.NameNotFoundException) {
                "absent"
            }
        }

        return mapOf(
            "totalInstalled" to all.size,
            "userInstalledCount" to user.size,
            "userInstalled" to user.take(60),
            "notable" to present
        )
    }

    /**
     * Hardware decoders. This is what decides whether a stream plays smoothly
     * or software-decodes into a slideshow, and it is not knowable from Dart.
     */
    private fun codecs(): Map<String, Any?> {
        val wanted = listOf(
            "video/avc", "video/hevc", "video/x-vnd.on2.vp9",
            "video/av01", "video/mp4v-es"
        )
        val hw = mutableMapOf<String, MutableList<String>>()
        try {
            val list = MediaCodecList(MediaCodecList.REGULAR_CODECS)
            for (info in list.codecInfos) {
                if (info.isEncoder) continue
                val name = info.name
                // Google's software decoders are named OMX.google / c2.android.
                val isHardware = !name.startsWith("OMX.google", true) &&
                        !name.startsWith("c2.android", true)
                if (!isHardware) continue
                for (type in info.supportedTypes) {
                    if (wanted.any { it.equals(type, true) }) {
                        hw.getOrPut(type.lowercase()) { mutableListOf() }.add(name)
                    }
                }
            }
        } catch (e: Throwable) {
            return mapOf("error" to e.toString())
        }
        return mapOf(
            "hardwareDecoders" to hw,
            "h264" to hw.containsKey("video/avc"),
            "hevc" to hw.containsKey("video/hevc"),
            "vp9" to hw.containsKey("video/x-vnd.on2.vp9"),
            "av1" to hw.containsKey("video/av01")
        )
    }

    private fun webview(ctx: Context): Map<String, Any?> {
        val ua = try {
            WebSettings.getDefaultUserAgent(ctx)
        } catch (e: Throwable) { null }

        val pkg = if (Build.VERSION.SDK_INT >= 26) {
            try {
                val p = android.webkit.WebView.getCurrentWebViewPackage()
                mapOf("package" to p?.packageName, "version" to p?.versionName)
            } catch (e: Throwable) { mapOf("error" to e.toString()) }
        } else null

        return mapOf("defaultUserAgent" to ua, "provider" to pkg)
    }

    private fun features(ctx: Context): Map<String, Any?> {
        val pm = ctx.packageManager
        fun has(f: String) = pm.hasSystemFeature(f)
        return mapOf(
            "leanback" to has(PackageManager.FEATURE_LEANBACK),
            "television" to has("android.hardware.type.television"),
            "touchscreen" to has(PackageManager.FEATURE_TOUCHSCREEN),
            "ethernet" to has("android.hardware.ethernet"),
            "wifi" to has(PackageManager.FEATURE_WIFI),
            "bluetooth" to has(PackageManager.FEATURE_BLUETOOTH),
            "usbHost" to has(PackageManager.FEATURE_USB_HOST),
            "vulkan" to has("android.hardware.vulkan.version"),
            "deviceAdmin" to has(PackageManager.FEATURE_DEVICE_ADMIN),
            "managedUsers" to has("android.software.managed_users")
        )
    }
}
