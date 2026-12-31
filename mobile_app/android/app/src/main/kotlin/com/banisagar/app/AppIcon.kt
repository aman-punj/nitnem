package com.banisagar.app

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.util.Log

/** Stores the requested launcher icon and applies it via activity aliases. */
object AppIcon {
    private const val TAG = "AppIcon"
    private const val PREFS_NAME = "app_icon_prefs"
    private const val KEY_ICON = "requested_icon"
    private const val DEFAULT_ICON = "default"

    private val ALIASES = linkedMapOf(
        DEFAULT_ICON to "com.banisagar.app.MainActivity",
        "light" to "com.banisagar.app.IconLight",
        "green" to "com.banisagar.app.IconGreen",
        "purple" to "com.banisagar.app.IconPurple",
    )

    fun request(context: Context, name: String): Boolean {
        if (!ALIASES.containsKey(name)) return false
        return try {
            context.applicationContext
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_ICON, name)
                .apply()
            true
        } catch (e: Exception) {
            Log.e(TAG, "Failed to save requested icon: $name", e)
            false
        }
    }

    fun apply(context: Context) {
        try {
            val appContext = context.applicationContext
            val wanted = appContext
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(KEY_ICON, null)
                ?: return
            if (!ALIASES.containsKey(wanted)) return

            val pm = appContext.packageManager
            val states = ALIASES.mapValues { (name, className) ->
                val component = ComponentName(appContext.packageName, className)
                val enabledByDefault = name == DEFAULT_ICON
                isEffectivelyEnabled(pm, component, enabledByDefault)
            }

            val alreadyMatched = states.all { (name, enabled) ->
                enabled == (name == wanted)
            }
            if (alreadyMatched) return

            // Enable the target alias first so there is never zero enabled launcher entries.
            val wantedComponent = ComponentName(appContext.packageName, ALIASES.getValue(wanted))
            if (states[wanted] != true) {
                pm.setComponentEnabledSetting(
                    wantedComponent,
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }

            for ((name, className) in ALIASES) {
                if (name == wanted || states[name] != true) continue
                val component = ComponentName(appContext.packageName, className)
                pm.setComponentEnabledSetting(
                    component,
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to apply app icon", e)
        }
    }

    private fun isEffectivelyEnabled(
        pm: PackageManager,
        component: ComponentName,
        enabledByDefault: Boolean,
    ): Boolean {
        return when (pm.getComponentEnabledSetting(component)) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> enabledByDefault
            else -> enabledByDefault
        }
    }
}
