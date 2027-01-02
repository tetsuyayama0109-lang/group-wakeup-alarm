package com.groupwakeup.group_wakeup

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * アラームを鳴らす。「止める」「あと5分」（通知かアプリ）を押すまで、選んだ目覚まし音をくり返す。
 * ロック中は画面いっぱいに WAKE を開き、アプリの「起きた！」でも止まる。
 */
class AlarmService : Service() {
    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val n = notification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(NOTIFICATION_ID, n)
        }
        play()
        vibrate()
        // 止め忘れても、鳴りっぱなしにはしない（10分で止める）
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ stopSelf() }, 10 * 60_000L)
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        vibrator().cancel()
        player?.run {
            try {
                stop()
            } catch (e: IllegalStateException) {
            }
            release()
        }
        player = null
        @Suppress("DEPRECATION")
        stopForeground(true)
        super.onDestroy()
    }

    private fun vibrator(): Vibrator =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }

    /** 止めるまで、くり返しふるわせる。 */
    @Suppress("DEPRECATION")
    private fun vibrate() {
        val pattern = longArrayOf(0, 800, 700)
        val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator().vibrate(VibrationEffect.createWaveform(pattern, 0), attrs)
        } else {
            vibrator().vibrate(pattern, 0, attrs)
        }
    }

    private fun play() {
        if (player != null) return
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val file = AlarmScheduler.soundFile(this)
        player = try {
            make(attrs) { if (file.exists()) setDataSource(file.path) else setDataSource(this@AlarmService, defaultSound()) }
        } catch (e: Exception) {
            // 選んだ音が読めなければ、端末のアラーム音で鳴らす
            try {
                make(attrs) { setDataSource(this@AlarmService, defaultSound()) }
            } catch (e: Exception) {
                null
            }
        }
    }

    private fun make(attrs: AudioAttributes, source: MediaPlayer.() -> Unit) = MediaPlayer().apply {
        setAudioAttributes(attrs)
        setWakeMode(this@AlarmService, PowerManager.PARTIAL_WAKE_LOCK)
        source()
        isLooping = true
        prepare()
        start()
    }

    private fun defaultSound() = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)

    private fun notification(): Notification {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(CHANNEL_ID, "アラーム", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "起きる時刻に鳴るアラーム"
                setSound(null, null) // 音はこのサービスが鳴らす
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(ch)
        }
        val open = PendingIntent.getActivity(
            this, 2,
            Intent(this, MainActivity::class.java)
                .putExtra(AlarmScheduler.EXTRA_FROM_ALARM, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stop = broadcast(AlarmScheduler.ACTION_STOP, 3)
        val snooze = broadcast(AlarmScheduler.ACTION_SNOOZE, 4)
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_MAX)
        }
        return b.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(AlarmScheduler.title(this))
            .setContentText("「止める」か「あと5分」を押すまで鳴ります")
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setContentIntent(open)
            .setFullScreenIntent(open, true)
            .addAction(0, "止める", stop)
            .addAction(0, "あと5分", snooze)
            .build()
    }

    private fun broadcast(action: String, code: Int) = PendingIntent.getBroadcast(
        this, code, Intent(this, AlarmReceiver::class.java).setAction(action),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    companion object {
        private const val CHANNEL_ID = "alarm"
        private const val NOTIFICATION_ID = 7001

        fun start(c: Context) {
            val i = Intent(c, AlarmService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) c.startForegroundService(i) else c.startService(i)
        }

        fun stop(c: Context) {
            c.stopService(Intent(c, AlarmService::class.java))
        }
    }
}
