package com.example.calendar_frontend

import android.content.ComponentName
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val iconAliases = mapOf(
        "classic" to "ClassicIcon",
        "white" to "WhiteIcon",
        "black" to "BlackIcon",
        "slate" to "SlateIcon",
        "sand" to "SandIcon",
        "green" to "GreenIcon",
        "red" to "RedIcon",
        "pink" to "PinkIcon",
        "yellow" to "YellowIcon",
        "purple" to "PurpleIcon",
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "schedule_calendar/app_icon",
        ).setMethodCallHandler { call, result ->
            if (call.method != "setAppIcon") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val style = call.argument<String>("icon")
            val selectedAlias = style?.let(iconAliases::get)
            if (selectedAlias == null) {
                result.error("invalid_icon", "Unsupported app icon style.", null)
                return@setMethodCallHandler
            }

            try {
                val packageManager = packageManager
                val selectedComponent = ComponentName(
                    this,
                    "$packageName.$selectedAlias",
                )
                packageManager.setComponentEnabledSetting(
                    selectedComponent,
                    android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    android.content.pm.PackageManager.DONT_KILL_APP,
                )
                iconAliases.values
                    .filter { it != selectedAlias }
                    .forEach { alias ->
                        packageManager.setComponentEnabledSetting(
                            ComponentName(this, "$packageName.$alias"),
                            android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                            android.content.pm.PackageManager.DONT_KILL_APP,
                        )
                    }
                result.success(true)
            } catch (error: Exception) {
                result.error("icon_change_failed", error.localizedMessage, null)
            }
        }
    }
}
