package com.groupwakeup.group_wakeup

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import java.io.File
import java.util.Calendar

/**
 * 毎日決まった時刻に鳴るアラームを、Android のアラーム（AlarmManager.setAlarmClock）に入れる。
 * 画面が消えていても、アプリを閉じていても、その時刻に [AlarmReceiver] が呼ばれて [AlarmService] が鳴らす。
 */
object AlarmScheduler {
    const val ACTION_FIRE = "com.groupwakeup.group_wakeup.ALARM_FIRE"
    const val ACTION_STOP = "com.groupwakeup.group_wakeup.ALARM_STOP"
    const val ACTION_SNOOZE = "com.groupwakeup.group_wakeup.ALARM_SNOOZE"
    const val EXTRA_FROM_ALARM = "fromAlarm"
    private const val SNOOZE_MINUTES = 5
    private const val PREFS = "wake_alarm"

    /** 鳴らす音（アプリで選んだ目覚まし音）。なければ端末のアラーム音。 */
    fun soundFile(c: Context) = File(c.filesDir, "alarm.wav")

    fun title(c: Context): String = prefs(c).getString("title", null) ?: "起きる時間です"

    /** 毎日 hour:minute に鳴るように入れ直す。 */
    fun save(c: Context, hour: Int, minute: Int, title: String, wav: ByteArray?) {
        prefs(c).edit()
            .putBoolean("on", true)
            .putInt("hour", hour)
            .putInt("minute", minute)
            .putString("title", title)
            .apply()
        val f = soundFile(c)
        if (wav != null && wav.isNotEmpty()) f.writeBytes(wav) else f.delete()
        scheduleNext(c)
    }

    fun cancel(c: Context) {
        prefs(c).edit().putBoolean("on", false).apply()
        alarmManager(c).cancel(firePending(c))
    }

    /** 次の「起きる時刻」に入れる（鳴ったあと・端末の再起動後にも呼ぶ）。 */
    fun scheduleNext(c: Context) {
        val p = prefs(c)
        if (!p.getBoolean("on", false)) return
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, p.getInt("hour", 7))
            set(Calendar.MINUTE, p.getInt("minute", 0))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        setAt(c, cal.timeInMillis)
    }

    /** 「あと5分」：5分後にもう一度鳴らす。鳴ったら、また毎日の時刻に戻る。 */
    fun snooze(c: Context) {
        setAt(c, System.currentTimeMillis() + SNOOZE_MINUTES * 60_000L)
    }

    private fun setAt(c: Context, at: Long) {
        val am = alarmManager(c)
        val fire = firePending(c)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
            // 正確なアラームが許されていない端末では、少しずれても鳴るほうを選ぶ
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, fire)
            return
        }
        val show = PendingIntent.getActivity(
            c, 1, Intent(c, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        am.setAlarmClock(AlarmManager.AlarmClockInfo(at, show), fire)
    }

    private fun firePending(c: Context): PendingIntent = PendingIntent.getBroadcast(
        c, 0, Intent(c, AlarmReceiver::class.java).setAction(ACTION_FIRE),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun alarmManager(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
