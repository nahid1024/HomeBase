package com.homebase.homebase.platform

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.provider.CalendarContract
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

object HomeBaseCalendarReader {
    private val videoDomains = listOf(
        "meet.google.com",
        "zoom.us",
        "teams.microsoft.com",
        "webex.com",
        "whereby.com",
        "hangouts.google.com",
    )

    fun hasPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return context.checkSelfPermission(Manifest.permission.READ_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED
    }

    fun listCalendars(context: Context): List<Map<String, Any?>> {
        if (!hasPermission(context)) return emptyList()

        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.IS_PRIMARY,
        )
        val selection = "${CalendarContract.Calendars.VISIBLE} = 1"
        val result = mutableListOf<Map<String, Any?>>()

        try {
            context.contentResolver.query(
                CalendarContract.Calendars.CONTENT_URI,
                projection,
                selection,
                null,
                "${CalendarContract.Calendars.IS_PRIMARY} DESC, ${CalendarContract.Calendars.CALENDAR_DISPLAY_NAME} ASC",
            )?.use { cursor ->
                val idIdx = cursor.getColumnIndex(CalendarContract.Calendars._ID)
                val nameIdx = cursor.getColumnIndex(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME)
                val accIdx = cursor.getColumnIndex(CalendarContract.Calendars.ACCOUNT_NAME)
                val colorIdx = cursor.getColumnIndex(CalendarContract.Calendars.CALENDAR_COLOR)
                val primaryIdx = cursor.getColumnIndex(CalendarContract.Calendars.IS_PRIMARY)

                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idIdx).toString()
                    val name = cursor.getString(nameIdx)?.takeIf { it.isNotBlank() } ?: "Calendar"
                    val accountName = cursor.getString(accIdx) ?: ""
                    val color = cursor.getInt(colorIdx)
                    val isPrimary = primaryIdx >= 0 && cursor.getInt(primaryIdx) == 1
                    result.add(
                        mapOf(
                            "id" to id,
                            "name" to name,
                            "accountName" to accountName,
                            "colorValue" to color,
                            "isPrimary" to isPrimary,
                        ),
                    )
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        }
        return result
    }

    fun fetchTodayEvents(
        context: Context,
        calendarIds: List<String>?,
        use24HourClock: Boolean,
    ): List<Map<String, Any?>> {
        if (!hasPermission(context)) return emptyList()
        if (calendarIds != null && calendarIds.isEmpty()) return emptyList()

        val startCal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val endCal = Calendar.getInstance().apply {
            timeInMillis = startCal.timeInMillis
            add(Calendar.DAY_OF_YEAR, 1)
            add(Calendar.MILLISECOND, -1)
        }

        // Expand query range by ±24h so UTC-aligned all-day events in non-UTC timezones
        // are included in the cursor and filtered accurately below.
        val queryStartMs = startCal.timeInMillis - 86_400_000L
        val queryEndMs = endCal.timeInMillis + 86_400_000L

        val todayUtcStartMs = Calendar.getInstance(TimeZone.getTimeZone("UTC")).run {
            clear()
            set(
                startCal.get(Calendar.YEAR),
                startCal.get(Calendar.MONTH),
                startCal.get(Calendar.DAY_OF_MONTH),
                0,
                0,
                0,
            )
            timeInMillis
        }

        val uriBuilder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(uriBuilder, queryStartMs)
        ContentUris.appendId(uriBuilder, queryEndMs)

        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.CALENDAR_ID,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.DESCRIPTION,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.STATUS,
            CalendarContract.Instances.SELF_ATTENDEE_STATUS,
            CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
        )

        val allowedIds = calendarIds?.toSet()
        val timeFmt = SimpleDateFormat(
            if (use24HourClock) "HH:mm" else "hh:mm a",
            Locale.getDefault(),
        )
        val seenKeys = HashSet<String>()
        val events = mutableListOf<Map<String, Any?>>()

        try {
            context.contentResolver.query(
                uriBuilder.build(),
                projection,
                null,
                null,
                "${CalendarContract.Instances.BEGIN} ASC",
            )?.use { cursor ->
                val eventIdIdx = cursor.getColumnIndex(CalendarContract.Instances.EVENT_ID)
                val calIdIdx = cursor.getColumnIndex(CalendarContract.Instances.CALENDAR_ID)
                val titleIdx = cursor.getColumnIndex(CalendarContract.Instances.TITLE)
                val locIdx = cursor.getColumnIndex(CalendarContract.Instances.EVENT_LOCATION)
                val descIdx = cursor.getColumnIndex(CalendarContract.Instances.DESCRIPTION)
                val beginIdx = cursor.getColumnIndex(CalendarContract.Instances.BEGIN)
                val endIdx = cursor.getColumnIndex(CalendarContract.Instances.END)
                val allDayIdx = cursor.getColumnIndex(CalendarContract.Instances.ALL_DAY)
                val statusIdx = cursor.getColumnIndex(CalendarContract.Instances.STATUS)
                val selfStatusIdx = cursor.getColumnIndex(CalendarContract.Instances.SELF_ATTENDEE_STATUS)
                val calNameIdx = cursor.getColumnIndex(CalendarContract.Instances.CALENDAR_DISPLAY_NAME)

                while (cursor.moveToNext()) {
                    val calId = cursor.getLong(calIdIdx).toString()
                    if (allowedIds != null && !allowedIds.contains(calId)) continue

                    val status = cursor.getInt(statusIdx)
                    if (status == CalendarContract.Events.STATUS_CANCELED) continue

                    val selfStatus = cursor.getInt(selfStatusIdx)
                    if (selfStatus == CalendarContract.Attendees.ATTENDEE_STATUS_DECLINED) continue

                    val eventId = cursor.getLong(eventIdIdx)
                    val begin = cursor.getLong(beginIdx)
                    val end = cursor.getLong(endIdx)
                    val allDay = cursor.getInt(allDayIdx) == 1

                    if (allDay) {
                        if (todayUtcStartMs < begin || todayUtcStartMs >= end) continue
                    } else {
                        if (end <= startCal.timeInMillis || begin > endCal.timeInMillis) continue
                    }

                    val dedupKey = "$eventId-$begin"
                    if (!seenKeys.add(dedupKey)) continue

                    val title = cursor.getString(titleIdx)?.takeIf { it.isNotBlank() } ?: "Untitled Event"
                    val calName = cursor.getString(calNameIdx)?.takeIf { it.isNotBlank() } ?: "Calendar"
                    val location = cursor.getString(locIdx) ?: ""
                    val description = cursor.getString(descIdx) ?: ""

                    val combinedText = "$location\n$description".lowercase(Locale.ROOT)
                    val isVideoCall = videoDomains.any { combinedText.contains(it) }

                    val timeText = if (allDay) "All day" else timeFmt.format(Date(begin))
                    val durationLabel = if (allDay) {
                        "All day"
                    } else {
                        val mins = ((end - begin) / 60000L).toInt().coerceAtLeast(0)
                        when {
                            mins <= 0 -> calName
                            mins < 60 -> "${mins}m"
                            mins % 60 == 0 -> "${mins / 60}h"
                            else -> "${mins / 60}h ${mins % 60}m"
                        }
                    }
                    val subtitle = if (durationLabel == calName) {
                        calName
                    } else {
                        "$durationLabel · $calName"
                    }

                    events.add(
                        mapOf(
                            "id" to "evt-$eventId-$begin",
                            "title" to title,
                            "subtitle" to subtitle,
                            "time" to timeText,
                            "isVideoCall" to isVideoCall,
                        ),
                    )
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        }

        return events
    }
}
