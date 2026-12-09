package com.carriez.flutter_hbb

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Channel `consent/actions`. Every action only opens an Android screen the
 * person confirms; nothing installs or uninstalls silently. The Dart side
 * (CommandRunner) has already validated and gated the arguments.
 */
class ConsentActions(private val ctx: Context) {
    companion object {
        const val CHANNEL = "consent/actions"
        private val SETTINGS = mapOf(
            "wifi" to Settings.ACTION_WIFI_SETTINGS,
            "bluetooth" to Settings.ACTION_BLUETOOTH_SETTINGS,
            "display" to Settings.ACTION_DISPLAY_SETTINGS,
            "sound" to Settings.ACTION_SOUND_SETTINGS,
            "notifications" to Settings.ACTION_APP_NOTIFICATION_SETTINGS,
            "app_details" to Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            "date" to Settings.ACTION_DATE_SETTINGS,
            "language" to Settings.ACTION_LOCALE_SETTINGS
        )
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                val pkg = call.argument<String>("package")
                when (call.method) {
                    "openPlayStore" -> result.success(openPlayStore(pkg!!))
                    "requestUninstall" -> result.success(
                        start(Intent(Intent.ACTION_DELETE, Uri.parse("package:$pkg"))))
                    "openSettings" -> result.success(
                        openSettings(call.argument<String>("key")!!, pkg))
                    "listLaunchableApps" -> result.success(listApps())
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.success(false)
            }
        }
    }

    private fun start(i: Intent): Boolean = try {
        ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    private fun openPlayStore(pkg: String): Boolean =
        start(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg"))) ||
            start(Intent(Intent.ACTION_VIEW,
                Uri.parse("https://play.google.com/store/apps/details?id=$pkg")))

    private fun openSettings(key: String, pkg: String?): Boolean {
        val action = SETTINGS[key] ?: return false
        val i = Intent(action)
        when (key) {
            "notifications" -> i.putExtra(Settings.EXTRA_APP_PACKAGE, pkg ?: return false)
            "app_details" -> i.data = Uri.parse("package:${pkg ?: return false}")
        }
        return start(i)
    }

    private fun listApps(): List<Map<String, String?>> {
        val pm = ctx.packageManager
        val q = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(q, 0)
            .map { it.activityInfo.packageName }
            .distinct()
            .map { p ->
                val info = pm.getApplicationInfo(p, 0)
                val ver = try { pm.getPackageInfo(p, 0).versionName } catch (e: Exception) { null }
                mapOf("package" to p, "label" to pm.getApplicationLabel(info).toString(), "version" to ver)
            }
    }
}
