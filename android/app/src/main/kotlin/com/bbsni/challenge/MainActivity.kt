package com.bbsni.challenge

import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        registerPluginsIndividually(flutterEngine)

        val preferences = getSharedPreferences("bbsni_auth", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bbsni/native_storage")
            .setMethodCallHandler { call, result ->
                val key = call.argument<String>("key")
                if (key == null) {
                    result.error("missing-key", "Storage key is required", null)
                    return@setMethodCallHandler
                }

                when (call.method) {
                    "contains" -> result.success(preferences.contains(key))
                    "getString" -> result.success(preferences.getString(key, null))
                    "setString" -> {
                        val value = call.argument<String>("value")
                        if (value == null) {
                            result.error("missing-value", "Storage value is required", null)
                        } else {
                            preferences.edit().putString(key, value).apply()
                            result.success(null)
                        }
                    }
                    "remove" -> {
                        preferences.edit().remove(key).apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerPluginsIndividually(flutterEngine: FlutterEngine) {
        safeRegister("app_links") {
            flutterEngine.plugins.add(com.llfbandit.app_links.AppLinksPlugin())
        }
        safeRegister("device_info_plus") {
            flutterEngine.plugins.add(dev.fluttercommunity.plus.device_info.DeviceInfoPlusPlugin())
        }
        safeRegister("flutter_local_notifications") {
            flutterEngine.plugins.add(com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin())
        }
        safeRegister("flutter_plugin_android_lifecycle") {
            flutterEngine.plugins.add(io.flutter.plugins.flutter_plugin_android_lifecycle.FlutterAndroidLifecyclePlugin())
        }
        safeRegister("image_picker_android") {
            flutterEngine.plugins.add(io.flutter.plugins.imagepicker.ImagePickerPlugin())
        }
        safeRegister("package_info_plus") {
            flutterEngine.plugins.add(dev.fluttercommunity.plus.packageinfo.PackageInfoPlugin())
        }
        safeRegister("passkeys_android") {
            flutterEngine.plugins.add(com.corbado.passkeys_android.FlutterPasskeysPlugin())
        }
        safeRegister("passkeys_doctor") {
            flutterEngine.plugins.add(com.corbado.passkeys_doctor.PasskeysDoctorPlugin())
        }
        safeRegister("shared_preferences_android") {
            flutterEngine.plugins.add(io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin())
        }
        safeRegister("ua_client_hints") {
            flutterEngine.plugins.add(jp.wasabeef.ua.client_hints.UAClientHintsPlugin())
        }
        safeRegister("url_launcher_android") {
            flutterEngine.plugins.add(io.flutter.plugins.urllauncher.UrlLauncherPlugin())
        }
        safeRegister("webview_flutter_android") {
            flutterEngine.plugins.add(io.flutter.plugins.webviewflutter.WebViewFlutterPlugin())
        }

        // Health Connect is isolated so a device-specific health failure cannot
        // prevent unrelated plugins from starting.
        safeRegister("health") {
            flutterEngine.plugins.add(cachet.plugins.health.HealthPlugin())
        }
    }

    private inline fun safeRegister(name: String, register: () -> Unit) {
        try {
            register()
        } catch (error: Throwable) {
            Log.e("BBSNI_PLUGIN", "Could not register $name", error)
        }
    }
}
