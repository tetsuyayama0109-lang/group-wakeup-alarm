package com.groupwakeup.group_wakeup

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // アプリ（Dart）の NativeAlarm から呼ばれる
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "group_wakeup/alarm").setMethodCallHandler { call, result ->
            when (call.method) {
                "schedule" -> {
                    askNotificationPermission()
                    AlarmScheduler.save(
                        this,
                        call.argument<Int>("hour") ?: 7,
                        call.argument<Int>("minute") ?: 0,
                        call.argument<String>("title") ?: "起きる時間です",
                        call.argument<ByteArray>("wav"),
                    )
                    result.success(true)
                }
                "cancel" -> {
                    AlarmScheduler.cancel(this)
                    AlarmService.stop(this)
                    result.success(true)
                }
                // アプリで「起きた！」「あと5分」を押した
                "stopRinging" -> {
                    AlarmService.stop(this)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockIfAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        showOverLockIfAlarm(intent)
    }

    /** アラームで開いたときだけ、ロック画面の上に出して画面をつける。 */
    private fun showOverLockIfAlarm(i: Intent?) {
        if (i?.getBooleanExtra(AlarmScheduler.EXTRA_FROM_ALARM, false) != true) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
    }

    /** Android 13 から、通知（アラームの画面）を出すには許可が要る。 */
    private fun askNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7)
    }
}
