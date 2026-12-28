package com.homebase.homebase

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import android.view.animation.PathInterpolator
import com.homebase.homebase.platform.HomeBaseCalendarReader
import com.homebase.homebase.platform.HomeBaseChimePlayer
import com.homebase.homebase.platform.HomeBaseDndManager
import com.homebase.homebase.platform.HomeBaseNotificationManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQUEST_CREATE_BACKUP = 4101
        private const val REQUEST_OPEN_BACKUP = 4102
        private const val REQUEST_POST_NOTIFICATIONS = 4201
        private const val REQUEST_READ_CALENDAR = 4202
        private const val REQUEST_PICK_CHIME_SOUND = 4203
    }

    private var pendingBackupResult: MethodChannel.Result? = null
    private var pendingBackupContent: String? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var pendingCalendarPermissionResult: MethodChannel.Result? = null
    private var pendingChimePickerResult: MethodChannel.Result? = null

    private var notificationsChannel: MethodChannel? = null
    private var pendingLaunchDestination: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.animate()
                    .alpha(0f)
                    .scaleX(1.04f)
                    .scaleY(1.04f)
                    .setDuration(300L)
                    .setInterpolator(PathInterpolator(0.2f, 0f, 0f, 1f))
                    .withEndAction { splashScreenView.remove() }
                    .start()
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        HomeBaseNotificationManager.ensureChannels(this)
        pendingLaunchDestination = intent?.getStringExtra(HomeBaseNotificationManager.EXTRA_DESTINATION)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.homebase.homebase/display",
        ).setMethodCallHandler { call, result ->
            if (call.method == "setKeepScreenOn") {
                val enabled = call.argument<Boolean>("enabled") ?: false
                if (enabled) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.homebase.homebase/backup",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveBackupFile" -> {
                    val fileName = call.argument<String>("fileName") ?: "homebase_backup.json"
                    val content = call.argument<String>("content")
                    if (content == null) {
                        result.error("INVALID_ARGS", "Missing backup content", null)
                        return@setMethodCallHandler
                    }
                    if (pendingBackupResult != null) {
                        result.error("BUSY", "Another file operation is in progress", null)
                        return@setMethodCallHandler
                    }
                    pendingBackupResult = result
                    pendingBackupContent = content
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    startActivityForResult(intent, REQUEST_CREATE_BACKUP)
                }

                "pickBackupFile" -> {
                    if (pendingBackupResult != null) {
                        result.error("BUSY", "Another file operation is in progress", null)
                        return@setMethodCallHandler
                    }
                    pendingBackupResult = result
                    pendingBackupContent = null
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    startActivityForResult(intent, REQUEST_OPEN_BACKUP)
                }

                else -> result.notImplemented()
            }
        }

        notificationsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.homebase.homebase/notifications",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> {
                        result.success(HomeBaseNotificationManager.hasPermission(this@MainActivity))
                    }

                    "requestPermission" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                            HomeBaseNotificationManager.hasPermission(this@MainActivity)
                        ) {
                            result.success(true)
                        } else if (pendingNotificationPermissionResult != null) {
                            result.success(false)
                        } else {
                            pendingNotificationPermissionResult = result
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQUEST_POST_NOTIFICATIONS,
                            )
                        }
                    }

                    "scheduleTodoReminder" -> {
                        val id = call.argument<String>("id")
                        val title = call.argument<String>("title")
                        val triggerAtMillis = call.argument<Number>("triggerAtMillis")?.toLong()
                        if (id == null || title == null || triggerAtMillis == null) {
                            result.error("INVALID_ARGS", "Missing todo reminder fields", null)
                        } else {
                            HomeBaseNotificationManager.scheduleTodoReminder(
                                this@MainActivity,
                                id,
                                title,
                                triggerAtMillis,
                            )
                            result.success(null)
                        }
                    }

                    "cancelTodoReminder" -> {
                        val id = call.argument<String>("id")
                        if (id != null) {
                            HomeBaseNotificationManager.cancelTodoReminder(this@MainActivity, id)
                        }
                        result.success(null)
                    }

                    "startPomodoroNotifications" -> {
                        val ongoingTitle = call.argument<String>("ongoingTitle") ?: "HomeBase Focus"
                        val ongoingSubtitle = call.argument<String>("ongoingSubtitle") ?: "Focus session running"
                        val completeTitle = call.argument<String>("completeTitle") ?: "Session Complete"
                        val completeBody = call.argument<String>("completeBody") ?: "Ready for your next session."
                        val targetEndMillis = call.argument<Number>("targetEndMillis")?.toLong() ?: 0L
                        val chimeEnabled = call.argument<Boolean>("chimeEnabled") ?: true
                        val chimeSoundUri = call.argument<String>("chimeSoundUri")
                        val restoreDnd = call.argument<Boolean>("restoreDnd") ?: false
                        HomeBaseNotificationManager.startPomodoroNotifications(
                            context = this@MainActivity,
                            ongoingTitle = ongoingTitle,
                            ongoingSubtitle = ongoingSubtitle,
                            completeTitle = completeTitle,
                            completeBody = completeBody,
                            targetEndMillis = targetEndMillis,
                            chimeEnabled = chimeEnabled,
                            chimeSoundUri = chimeSoundUri,
                            restoreDnd = restoreDnd,
                        )
                        result.success(null)
                    }

                    "cancelPomodoroNotifications" -> {
                        HomeBaseNotificationManager.cancelPomodoroNotifications(this@MainActivity)
                        result.success(null)
                    }

                    "cancelAll" -> {
                        HomeBaseNotificationManager.cancelAll(this@MainActivity)
                        result.success(null)
                    }

                    "getInitialDestination" -> {
                        val dest = pendingLaunchDestination
                        pendingLaunchDestination = null
                        result.success(dest)
                    }

                    "canScheduleExactAlarms" -> {
                        result.success(HomeBaseNotificationManager.canScheduleExactAlarms(this@MainActivity))
                    }

                    "openExactAlarmSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            val intent = Intent(
                                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                Uri.parse("package:$packageName"),
                            )
                            try {
                                startActivity(intent)
                            } catch (_: Exception) {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                        Uri.parse("package:$packageName"),
                                    ),
                                )
                            }
                        }
                        result.success(null)
                    }

                    "isIgnoringBatteryOptimizations" -> {
                        result.success(
                            HomeBaseNotificationManager.isIgnoringBatteryOptimizations(this@MainActivity),
                        )
                    }

                    "requestIgnoreBatteryOptimizations" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                            !HomeBaseNotificationManager.isIgnoringBatteryOptimizations(this@MainActivity)
                        ) {
                            val directIntent = Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName"),
                            )
                            try {
                                startActivity(directIntent)
                            } catch (_: Exception) {
                                try {
                                    startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                                } catch (_: Exception) {
                                    startActivity(
                                        Intent(
                                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                            Uri.parse("package:$packageName"),
                                        ),
                                    )
                                }
                            }
                        }
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.homebase.homebase/dnd",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPolicyAccess" -> {
                    result.success(HomeBaseDndManager.hasPolicyAccess(this@MainActivity))
                }

                "openPolicyAccessSettings" -> {
                    HomeBaseDndManager.openPolicyAccessSettings(this@MainActivity)
                    result.success(null)
                }

                "enableFocusDnd" -> {
                    result.success(HomeBaseDndManager.enableFocusDnd(this@MainActivity))
                }

                "restorePreviousDnd" -> {
                    HomeBaseDndManager.restorePreviousDnd(this@MainActivity)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.homebase.homebase/chime",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "playChime" -> {
                    val soundUri = call.argument<String>("soundUri")
                    HomeBaseChimePlayer.playChime(this@MainActivity, soundUri)
                    result.success(null)
                }

                "pickChimeSound" -> {
                    if (pendingChimePickerResult != null) {
                        result.error("BUSY", "Sound picker is already open", null)
                        return@setMethodCallHandler
                    }
                    pendingChimePickerResult = result
                    val currentUri = call.argument<String>("currentUri")
                    val existingUri = if (!currentUri.isNullOrBlank()) {
                        Uri.parse(currentUri)
                    } else {
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    }
                    val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                        putExtra(
                            RingtoneManager.EXTRA_RINGTONE_TYPE,
                            RingtoneManager.TYPE_NOTIFICATION or RingtoneManager.TYPE_ALARM,
                        )
                        putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Timer Chime Sound")
                        putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                        putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                        putExtra(
                            RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI,
                            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                        )
                        putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, existingUri)
                    }
                    startActivityForResult(intent, REQUEST_PICK_CHIME_SOUND)
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.homebase.homebase/calendar",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> {
                    result.success(HomeBaseCalendarReader.hasPermission(this@MainActivity))
                }

                "requestPermission" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                        HomeBaseCalendarReader.hasPermission(this@MainActivity)
                    ) {
                        result.success(true)
                    } else if (pendingCalendarPermissionResult != null) {
                        result.success(false)
                    } else {
                        pendingCalendarPermissionResult = result
                        requestPermissions(
                            arrayOf(Manifest.permission.READ_CALENDAR),
                            REQUEST_READ_CALENDAR,
                        )
                    }
                }

                "listCalendars" -> {
                    result.success(HomeBaseCalendarReader.listCalendars(this@MainActivity))
                }

                "fetchTodayEvents" -> {
                    val calendarIds = call.argument<List<String>>("calendarIds")
                    val use24HourClock = call.argument<Boolean>("use24HourClock") ?: false
                    result.success(
                        HomeBaseCalendarReader.fetchTodayEvents(
                            context = this@MainActivity,
                            calendarIds = calendarIds,
                            use24HourClock = use24HourClock,
                        ),
                    )
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val dest = intent.getStringExtra(HomeBaseNotificationManager.EXTRA_DESTINATION)
        if (dest != null) {
            pendingLaunchDestination = null
            notificationsChannel?.invokeMethod("onNotificationTap", dest)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        when (requestCode) {
            REQUEST_POST_NOTIFICATIONS -> {
                val res = pendingNotificationPermissionResult
                pendingNotificationPermissionResult = null
                res?.success(granted)
            }

            REQUEST_READ_CALENDAR -> {
                val res = pendingCalendarPermissionResult
                pendingCalendarPermissionResult = null
                res?.success(granted)
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQUEST_PICK_CHIME_SOUND) {
            val chimeRes = pendingChimePickerResult
            pendingChimePickerResult = null
            if (chimeRes == null) return
            if (resultCode != Activity.RESULT_OK || data == null) {
                chimeRes.success(null)
                return
            }
            val pickedUri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
            }
            val uriStr = pickedUri?.toString()
            val title = HomeBaseChimePlayer.getSoundTitle(this, uriStr)
            chimeRes.success(
                mapOf(
                    "uri" to uriStr,
                    "title" to title,
                ),
            )
            return
        }

        if (requestCode != REQUEST_CREATE_BACKUP && requestCode != REQUEST_OPEN_BACKUP) {
            return
        }

        val result = pendingBackupResult
        val contentToWrite = pendingBackupContent
        pendingBackupResult = null
        pendingBackupContent = null

        if (result == null) return

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(if (requestCode == REQUEST_CREATE_BACKUP) false else null)
            return
        }

        try {
            if (requestCode == REQUEST_CREATE_BACKUP) {
                (contentResolver.openOutputStream(uri, "wt")
                    ?: contentResolver.openOutputStream(uri))?.use { out ->
                    out.write((contentToWrite ?: "").toByteArray(Charsets.UTF_8))
                } ?: throw IllegalStateException("Unable to open output stream")
                result.success(true)
            } else {
                val text = contentResolver.openInputStream(uri)?.use { input ->
                    input.bufferedReader(Charsets.UTF_8).readText()
                } ?: throw IllegalStateException("Unable to open input stream")
                result.success(text)
            }
        } catch (e: Exception) {
            result.error("IO_ERROR", e.message ?: "File operation failed", null)
        }
    }
}
