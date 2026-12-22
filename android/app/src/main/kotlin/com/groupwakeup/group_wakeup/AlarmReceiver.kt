package com.groupwakeup.group_wakeup

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** アラームの時刻が来た・通知の「止める」「あと5分」が押された。 */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        when (i.action) {
            AlarmScheduler.ACTION_FIRE -> {
                AlarmService.start(c)
                AlarmScheduler.scheduleNext(c) // 次の日の分を入れておく
            }
            AlarmScheduler.ACTION_STOP -> AlarmService.stop(c)
            AlarmScheduler.ACTION_SNOOZE -> {
                AlarmService.stop(c)
                AlarmScheduler.snooze(c)
            }
        }
    }
}

/** 端末を再起動したり、アプリを入れ直したりすると、入れたアラームが消えるので入れ直す。 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.action == Intent.ACTION_BOOT_COMPLETED || i.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            AlarmScheduler.scheduleNext(c)
        }
    }
}
