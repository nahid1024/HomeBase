package com.homebase.homebase.platform

import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings

object HomeBaseDndManager {
    private const val PREFS_NAME = "homebase_platform_prefs"
    private const val KEY_ACTIVE_BY_HOMEBASE = "dnd_active_by_homebase"
    private const val KEY_PRIOR_FILTER = "dnd_prior_filter"

    fun hasPolicyAccess(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.isNotificationPolicyAccessGranted
    }

    fun openPolicyAccessSettings(activity: Activity) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
            activity.startActivity(intent)
        }
    }

    fun enableFocusDnd(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.isNotificationPolicyAccessGranted) return false

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ACTIVE_BY_HOMEBASE, false)) {
            val currentFilter = nm.currentInterruptionFilter
            prefs.edit()
                .putInt(KEY_PRIOR_FILTER, currentFilter)
                .putBoolean(KEY_ACTIVE_BY_HOMEBASE, true)
                .apply()
        }
        return try {
            nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
            true
        } catch (_: SecurityException) {
            false
        }
    }

    fun restorePreviousDnd(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ACTIVE_BY_HOMEBASE, false)) return

        val priorFilter = prefs.getInt(
            KEY_PRIOR_FILTER,
            NotificationManager.INTERRUPTION_FILTER_ALL,
        )
        prefs.edit()
            .putBoolean(KEY_ACTIVE_BY_HOMEBASE, false)
            .remove(KEY_PRIOR_FILTER)
            .apply()

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.isNotificationPolicyAccessGranted) return
        try {
            nm.setInterruptionFilter(priorFilter)
        } catch (_: SecurityException) {
            // Ignore if access was revoked while running.
        }
    }
}
