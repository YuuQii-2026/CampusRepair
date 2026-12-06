package edu.campus.campus_repair

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "campus_repair/system_notices")
            .setMethodCallHandler { call, result ->
                if (call.method != "syncSession") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (call.arguments == true) {
                    RepairNoticeJob.schedulePeriodic(this)
                    requestNoticePermission()
                } else {
                    RepairNoticeJob.clear(this)
                }
                result.success(null)
            }
    }

    override fun onStop() {
        if (!isChangingConfigurations) {
            RepairNoticeJob.schedulePeriodic(this)
            RepairNoticeJob.scheduleAfterBackground(this)
        }
        super.onStop()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4101 && grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            RepairNoticeJob.schedulePeriodic(this)
        }
    }

    private fun requestNoticePermission() {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) return
        val prefs = getSharedPreferences("repair_system_notices", MODE_PRIVATE)
        if (prefs.getBoolean("permission_requested", false)) return
        prefs.edit().putBoolean("permission_requested", true).apply()
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4101)
    }
}
