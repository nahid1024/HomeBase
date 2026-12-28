package com.homebase.homebase.platform

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import com.homebase.homebase.MainActivity
import com.homebase.homebase.R
import org.json.JSONObject

object HomeBaseNotificationManager {
    const val CHANNEL_TODO = "homebase_todo_reminders"
    const val CHANNEL_POMODORO_ONGOING = "homebase_pomodoro_ongoing"
    const val CHANNEL_POMODORO_COMPLETE = "homebase_pomodoro_complete_silent"

    const val ACTION_TODO_REMINDER = "com.homebase.homebase.ACTION_TODO_REMINDER"
    const val ACTION_POMODORO_COMPLETE = "com.homebase.homebase.ACTION_POMODORO_COMPLETE"

    const val EXTRA_DESTINATION = "homebase_destination"
    const val EXTRA_TODO_ID = "todo_id"
    const val EXTRA_TITLE = "title"
    const val EXTRA_BODY = "body"
    const val EXTRA_CHIME = "chime"
    const val EXTRA_CHIME_URI = "chime_uri"
    const val EXTRA_RESTORE_DND = "restore_dnd"

    const val POMODORO_ONGOING_ID = 9001
    const val POMODORO_COMPLETE_ID = 9002

    private const val PREFS_ALARMS = "homebase_alarms_prefs"
    private const val KEY_TODOS_JSON = "scheduled_todos_json"
    private const val KEY_POMODORO_JSON = "scheduled_pomodoro_json"

    fun hasPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    fun canScheduleExactAlarms(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return am.canScheduleExactAlarms()
    }

    fun isIgnoringBatteryOptimizations(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(context.packageName)
    }

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val todoChannel = NotificationChannel(
            CHANNEL_TODO,
            "To-Do Reminders",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Scheduled reminders for MyDay to-dos"
            enableVibration(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }

        val ongoingChannel = NotificationChannel(
            CHANNEL_POMODORO_ONGOING,
            "Active Focus Timer",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Ongoing countdown for active Pomodoro sessions"
            setSound(null, null)
            enableVibration(false)
        }

        val completeChannel = NotificationChannel(
            CHANNEL_POMODORO_COMPLETE,
            "Timer Complete",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Pomodoro completion alerts (chime plays via device tone)"
            setSound(null, null)
        }

        nm.createNotificationChannel(todoChannel)
        nm.createNotificationChannel(ongoingChannel)
        nm.createNotificationChannel(completeChannel)
    }

    fun todoRequestCode(todoId: String): Int {
        return 10000 + ((todoId.hashCode() and 0x7FFFFFFF) % 800000)
    }

    fun scheduleTodoReminder(
        context: Context,
        id: String,
        title: String,
        triggerAtMillis: Long,
    ): Boolean {
        ensureChannels(context)
        if (triggerAtMillis <= System.currentTimeMillis()) {
            cancelTodoReminder(context, id)
            return true
        }

        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val map = JSONObject(prefs.getString(KEY_TODOS_JSON, "{}") ?: "{}")
        map.put(
            id,
            JSONObject().apply {
                put("title", title)
                put("triggerAtMillis", triggerAtMillis)
            },
        )
        prefs.edit().putString(KEY_TODOS_JSON, map.toString()).commit()

        return scheduleAlarm(
            context = context,
            requestCode = todoRequestCode(id),
            triggerAtMillis = triggerAtMillis,
            showDestination = "myDay",
            intent = Intent(context, HomeBaseAlarmReceiver::class.java).apply {
                action = ACTION_TODO_REMINDER
                putExtra(EXTRA_TODO_ID, id)
                putExtra(EXTRA_TITLE, title)
            },
        )
    }

    fun cancelTodoReminder(context: Context, id: String) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val map = JSONObject(prefs.getString(KEY_TODOS_JSON, "{}") ?: "{}")
        if (map.has(id)) {
            map.remove(id)
            prefs.edit().putString(KEY_TODOS_JSON, map.toString()).commit()
        }

        val reqCode = todoRequestCode(id)
        val intent = Intent(context, HomeBaseAlarmReceiver::class.java).apply {
            action = ACTION_TODO_REMINDER
        }
        val pi = PendingIntent.getBroadcast(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pi != null) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.cancel(pi)
            pi.cancel()
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(reqCode)
    }

    fun removeFiredTodoRecord(context: Context, id: String) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val map = JSONObject(prefs.getString(KEY_TODOS_JSON, "{}") ?: "{}")
        if (map.has(id)) {
            map.remove(id)
            prefs.edit().putString(KEY_TODOS_JSON, map.toString()).commit()
        }
    }

    fun startPomodoroNotifications(
        context: Context,
        ongoingTitle: String,
        ongoingSubtitle: String,
        completeTitle: String,
        completeBody: String,
        targetEndMillis: Long,
        chimeEnabled: Boolean,
        chimeSoundUri: String?,
        restoreDnd: Boolean,
    ) {
        ensureChannels(context)
        if (targetEndMillis <= System.currentTimeMillis()) {
            cancelPomodoroNotifications(context)
            return
        }

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (hasPermission(context)) {
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_POMODORO_ONGOING)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            builder
                .setSmallIcon(R.drawable.ic_stat_homebase)
                .setContentTitle(ongoingTitle)
                .setContentText(ongoingSubtitle)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setWhen(targetEndMillis)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setContentIntent(buildLaunchPendingIntent(context, "pomodoro", POMODORO_ONGOING_ID))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                builder.setChronometerCountDown(true)
            }
            nm.notify(POMODORO_ONGOING_ID, builder.build())
        }

        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val payload = JSONObject().apply {
            put("ongoingTitle", ongoingTitle)
            put("ongoingSubtitle", ongoingSubtitle)
            put("completeTitle", completeTitle)
            put("completeBody", completeBody)
            put("targetEndMillis", targetEndMillis)
            put("chimeEnabled", chimeEnabled)
            if (chimeSoundUri != null) {
                put("chimeSoundUri", chimeSoundUri)
            }
            put("restoreDnd", restoreDnd)
        }
        prefs.edit().putString(KEY_POMODORO_JSON, payload.toString()).commit()

        scheduleAlarm(
            context = context,
            requestCode = POMODORO_COMPLETE_ID,
            triggerAtMillis = targetEndMillis,
            showDestination = "pomodoro",
            intent = Intent(context, HomeBaseAlarmReceiver::class.java).apply {
                action = ACTION_POMODORO_COMPLETE
                putExtra(EXTRA_TITLE, completeTitle)
                putExtra(EXTRA_BODY, completeBody)
                putExtra(EXTRA_CHIME, chimeEnabled)
                if (chimeSoundUri != null) {
                    putExtra(EXTRA_CHIME_URI, chimeSoundUri)
                }
                putExtra(EXTRA_RESTORE_DND, restoreDnd)
            },
        )
    }

    fun cancelPomodoroNotifications(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        prefs.edit().remove(KEY_POMODORO_JSON).commit()

        val intent = Intent(context, HomeBaseAlarmReceiver::class.java).apply {
            action = ACTION_POMODORO_COMPLETE
        }
        val pi = PendingIntent.getBroadcast(
            context,
            POMODORO_COMPLETE_ID,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pi != null) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.cancel(pi)
            pi.cancel()
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(POMODORO_ONGOING_ID)
    }

    fun clearStoredPomodoroAlarm(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        prefs.edit().remove(KEY_POMODORO_JSON).commit()
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(POMODORO_ONGOING_ID)
    }

    fun cancelAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val map = JSONObject(prefs.getString(KEY_TODOS_JSON, "{}") ?: "{}")
        val ids = mutableListOf<String>()
        val keys = map.keys()
        while (keys.hasNext()) {
            ids.add(keys.next())
        }
        for (id in ids) {
            cancelTodoReminder(context, id)
        }
        cancelPomodoroNotifications(context)
        prefs.edit().clear().commit()
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancelAll()
    }

    fun rescheduleAllAfterBoot(context: Context) {
        ensureChannels(context)
        val now = System.currentTimeMillis()
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)

        val map = JSONObject(prefs.getString(KEY_TODOS_JSON, "{}") ?: "{}")
        val updated = JSONObject()
        val keys = map.keys()
        while (keys.hasNext()) {
            val id = keys.next()
            val entry = map.optJSONObject(id) ?: continue
            val triggerAt = entry.optLong("triggerAtMillis", 0L)
            val title = entry.optString("title", "")
            if (triggerAt > now && title.isNotEmpty()) {
                updated.put(id, entry)
                scheduleAlarm(
                    context = context,
                    requestCode = todoRequestCode(id),
                    triggerAtMillis = triggerAt,
                    showDestination = "myDay",
                    intent = Intent(context, HomeBaseAlarmReceiver::class.java).apply {
                        action = ACTION_TODO_REMINDER
                        putExtra(EXTRA_TODO_ID, id)
                        putExtra(EXTRA_TITLE, title)
                    },
                )
            }
        }
        prefs.edit().putString(KEY_TODOS_JSON, updated.toString()).commit()

        val pomoRaw = prefs.getString(KEY_POMODORO_JSON, null)
        if (pomoRaw != null) {
            try {
                val p = JSONObject(pomoRaw)
                val targetEnd = p.optLong("targetEndMillis", 0L)
                if (targetEnd > now) {
                    val uri = p.optString("chimeSoundUri", "").takeIf { it.isNotEmpty() }
                    startPomodoroNotifications(
                        context = context,
                        ongoingTitle = p.optString("ongoingTitle", "HomeBase Focus"),
                        ongoingSubtitle = p.optString("ongoingSubtitle", "Focus session running"),
                        completeTitle = p.optString("completeTitle", "Session Complete"),
                        completeBody = p.optString("completeBody", "Ready for your next session."),
                        targetEndMillis = targetEnd,
                        chimeEnabled = p.optBoolean("chimeEnabled", true),
                        chimeSoundUri = uri,
                        restoreDnd = p.optBoolean("restoreDnd", false),
                    )
                } else {
                    prefs.edit().remove(KEY_POMODORO_JSON).commit()
                    if (p.optBoolean("restoreDnd", false)) {
                        HomeBaseDndManager.restorePreviousDnd(context)
                    }
                }
            } catch (_: Exception) {
                prefs.edit().remove(KEY_POMODORO_JSON).commit()
            }
        }
    }

    fun buildLaunchPendingIntent(
        context: Context,
        destination: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_DESTINATION, destination)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun scheduleAlarm(
        context: Context,
        requestCode: Int,
        triggerAtMillis: Long,
        showDestination: String,
        intent: Intent,
    ): Boolean {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (canScheduleExactAlarms(context)) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                try {
                    val showIntent = buildLaunchPendingIntent(
                        context = context,
                        destination = showDestination,
                        requestCode = requestCode + 500000,
                    )
                    am.setAlarmClock(
                        AlarmManager.AlarmClockInfo(triggerAtMillis, showIntent),
                        pi,
                    )
                    return true
                } catch (_: SecurityException) {
                    // Fall through to setExactAndAllowWhileIdle.
                }
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
                } else {
                    am.setExact(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
                }
                return true
            } catch (_: SecurityException) {
                // Fall through to inexact allow-while-idle.
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
        } else {
            am.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pi)
        }
        return false
    }
}
