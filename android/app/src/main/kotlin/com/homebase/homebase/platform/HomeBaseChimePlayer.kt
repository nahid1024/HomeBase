package com.homebase.homebase.platform

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper

object HomeBaseChimePlayer {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeRingtone: Ringtone? = null
    private var activePlayer: MediaPlayer? = null
    private var stopRunnable: Runnable? = null

    fun resolveUri(soundUriString: String?): Uri? {
        if (!soundUriString.isNullOrBlank()) {
            return try {
                Uri.parse(soundUriString)
            } catch (_: Exception) {
                null
            }
        }
        return RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
    }

    fun getSoundTitle(context: Context, soundUriString: String?): String {
        if (soundUriString.isNullOrBlank()) {
            return "Default device chime"
        }
        val uri = resolveUri(soundUriString) ?: return "Default device chime"
        return try {
            RingtoneManager.getRingtone(context, uri)?.getTitle(context)?.takeIf {
                it.isNotBlank()
            } ?: "Device sound"
        } catch (_: Exception) {
            "Device sound"
        }
    }

    fun playChime(context: Context, soundUriString: String? = null) {
        val appContext = context.applicationContext
        val uri = resolveUri(soundUriString) ?: return

        mainHandler.post {
            stopActive()

            var started = false
            try {
                val ringtone = RingtoneManager.getRingtone(appContext, uri)
                if (ringtone != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        ringtone.audioAttributes = AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                        ringtone.isLooping = false
                    } else {
                        @Suppress("DEPRECATION")
                        ringtone.streamType = AudioManager.STREAM_ALARM
                    }
                    activeRingtone = ringtone
                    ringtone.play()
                    started = true
                }
            } catch (_: Exception) {
                stopActive()
            }

            if (!started) {
                try {
                    val player = MediaPlayer().apply {
                        setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build(),
                        )
                        setDataSource(appContext, uri)
                        setOnCompletionListener { mp ->
                            mp.release()
                            if (activePlayer === mp) activePlayer = null
                        }
                        setOnErrorListener { mp, _, _ ->
                            mp.release()
                            if (activePlayer === mp) activePlayer = null
                            true
                        }
                        prepare()
                        start()
                    }
                    activePlayer = player
                    started = true
                } catch (_: Exception) {
                    stopActive()
                }
            }

            if (started) {
                val runnable = Runnable { stopActive() }
                stopRunnable = runnable
                mainHandler.postDelayed(runnable, 3000L)
            }
        }
    }

    private fun stopActive() {
        stopRunnable?.let { mainHandler.removeCallbacks(it) }
        stopRunnable = null
        try {
            if (activeRingtone?.isPlaying == true) {
                activeRingtone?.stop()
            }
        } catch (_: Exception) {
            // Ignore ringtone stop errors.
        } finally {
            activeRingtone = null
        }

        try {
            activePlayer?.release()
        } catch (_: Exception) {
            // Ignore release errors.
        } finally {
            activePlayer = null
        }
    }
}
