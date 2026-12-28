package com.homebase.homebase.platform

import android.app.Notification
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import com.homebase.homebase.R

class HomeBaseAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val wakeLock = pm.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "HomeBase:AlarmWakeLock",
        ).apply {
            setReferenceCounted(false)
            acquire(5_000L)
        }

        try {
            HomeBaseNotificationManager.ensureChannels(context)
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            when (intent.action) {
                HomeBaseNotificationManager.ACTION_TODO_REMINDER -> {
                    val todoId =
                        intent.getStringExtra(HomeBaseNotificationManager.EXTRA_TODO_ID)
                            ?: return
                    val title =
                        intent.getStringExtra(HomeBaseNotificationManager.EXTRA_TITLE)
                            ?: "To-Do Reminder"
                    HomeBaseNotificationManager.removeFiredTodoRecord(context, todoId)

                    if (!HomeBaseNotificationManager.hasPermission(context)) return
                    val reqCode = HomeBaseNotificationManager.todoRequestCode(todoId)
                    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Notification.Builder(context, HomeBaseNotificationManager.CHANNEL_TODO)
                    } else {
                        @Suppress("DEPRECATION")
                        Notification.Builder(context).apply {
                            setDefaults(Notification.DEFAULT_ALL)
                            setPriority(Notification.PRIORITY_HIGH)
                        }
                    }
                    builder
                        .setSmallIcon(R.drawable.ic_stat_homebase)
                        .setContentTitle("To-Do Reminder")
                        .setContentText(title)
                        .setAutoCancel(true)
                        .setCategory(Notification.CATEGORY_REMINDER)
                        .setVisibility(Notification.VISIBILITY_PUBLIC)
                        .setContentIntent(
                            HomeBaseNotificationManager.buildLaunchPendingIntent(
                                context,
                                "myDay",
                                reqCode,
                            ),
                        )
                    nm.notify(reqCode, builder.build())
                }

                HomeBaseNotificationManager.ACTION_POMODORO_COMPLETE -> {
                    val title =
                        intent.getStringExtra(HomeBaseNotificationManager.EXTRA_TITLE)
                            ?: "Session Complete"
                    val body =
                        intent.getStringExtra(HomeBaseNotificationManager.EXTRA_BODY)
                            ?: "Ready for your next session."
                    val chime = intent.getBooleanExtra(HomeBaseNotificationManager.EXTRA_CHIME, true)
                    val chimeUri =
                        intent.getStringExtra(HomeBaseNotificationManager.EXTRA_CHIME_URI)
                    val restoreDnd =
                        intent.getBooleanExtra(HomeBaseNotificationManager.EXTRA_RESTORE_DND, false)

                    HomeBaseNotificationManager.clearStoredPomodoroAlarm(context)
                    if (restoreDnd) {
                        HomeBaseDndManager.restorePreviousDnd(context)
                    }
                    if (chime) {
                        HomeBaseChimePlayer.playChime(context, chimeUri)
                    }

                    if (!HomeBaseNotificationManager.hasPermission(context)) return
                    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Notification.Builder(
                            context,
                            HomeBaseNotificationManager.CHANNEL_POMODORO_COMPLETE,
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        Notification.Builder(context).apply {
                            setDefaults(Notification.DEFAULT_ALL)
                            setPriority(Notification.PRIORITY_HIGH)
                        }
                    }
                    builder
                        .setSmallIcon(R.drawable.ic_stat_homebase)
                        .setContentTitle(title)
                        .setContentText(body)
                        .setAutoCancel(true)
                        .setCategory(Notification.CATEGORY_ALARM)
                        .setVisibility(Notification.VISIBILITY_PUBLIC)
                        .setContentIntent(
                            HomeBaseNotificationManager.buildLaunchPendingIntent(
                                context,
                                "pomodoro",
                                HomeBaseNotificationManager.POMODORO_COMPLETE_ID,
                            ),
                        )
                    nm.notify(HomeBaseNotificationManager.POMODORO_COMPLETE_ID, builder.build())
                }
            }
        } finally {
            if (wakeLock.isHeld) {
                wakeLock.release()
            }
        }
    }
}
