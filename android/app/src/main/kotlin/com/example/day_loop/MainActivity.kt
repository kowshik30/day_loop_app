package com.example.day_loop

import android.app.Activity
import android.app.AlarmManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private var link: String? = null
    private var platformChannel: MethodChannel? = null
    private val sheetsAuthorization by lazy { SheetsAuthorization(this) }
    private val executor = Executors.newSingleThreadExecutor()
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        link = intent?.getStringExtra("link")
        platformChannel = MethodChannel(engine.dartExecutor.binaryMessenger, "dayloop/platform")
        platformChannel!!.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "reconcile" -> executor.execute {
                        try { NotificationBridge.reconcile(this,true); runOnUiThread { result.success(null) } }
                        catch (e: Exception) { runOnUiThread { result.error("SCHEDULE", e.message, null) } }
                    }
                    "sheets.authorize", "sheets.clearToken", "sheets.disconnect" -> sheetsAuthorization.handle(call, result)
                    "openUrl" -> {
                        val url = Uri.parse(call.argument<String>("url") ?: "")
                        require(url.scheme == "https" && url.host == "docs.google.com") { "Unsupported link" }
                        startActivity(Intent(Intent.ACTION_VIEW, url)); result.success(null)
                    }
                    "focus" -> executor.execute {
                        try {
                            val args = android.os.Bundle().apply {
                                putString("action",call.argument<String>("action"))
                                putString("taskId",call.argument<String>("taskId"))
                                putInt("minutes",call.argument<Int>("minutes") ?: 25)
                                putString("phase",call.argument<String>("phase") ?: "focus")
                            }
                            val state = NotificationBridge.request(this,"focus",args)
                            runOnUiThread { result.success(state) }
                        } catch (error: Exception) { runOnUiThread { result.error("FOCUS",error.message,null) } }
                    }
                    "consumeLink" -> { result.success(link); link = null }
                    "notificationSettings" -> {
                        val settings = if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"))
                        }
                        startActivity(settings)
                        result.success(null)
                    }
                    "exactAccess" -> {
                        if (Build.VERSION.SDK_INT >= 31 && !(getSystemService(ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()) {
                            startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                        }
                        result.success(null)
                    }
                    "diagnostics" -> result.success(mapOf(
                        "Notifications allowed" to NotificationManagerCompat.from(this).areNotificationsEnabled(),
                        "Exact alarms allowed" to (Build.VERSION.SDK_INT < 31 || (getSystemService(ALARM_SERVICE) as AlarmManager).canScheduleExactAlarms()),
                        "Time zone" to java.util.TimeZone.getDefault().id,
                        "Battery restricted" to (Build.VERSION.SDK_INT >= 28 && (getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager).isBackgroundRestricted),
                        "Scheduler" to "State-aware native alarms; deferred WorkManager reconciliation",
                        "Database" to NativeStore.path(this).exists()
                    ))
                    "saveFile" -> {
                        check(pending == null) { "A file picker is already open" }
                        pending = result; pendingBytes = call.argument<ByteArray>("bytes")
                        try { startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE); type = call.argument<String>("mime") ?: "application/octet-stream"
                            putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                        }, 7401) } catch (e: Exception) { pending=null;pendingBytes=null;throw e }
                    }
                    "readBackup" -> {
                        check(pending == null) { "A file picker is already open" }; pending = result
                        try { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply { addCategory(Intent.CATEGORY_OPENABLE); type="*/*" }, 7402) }
                        catch(e:Exception){pending=null;throw e}
                    }
                    "openFile" -> {
                        val file=File(call.argument<String>("path")!!)
                        require(file.canonicalPath.startsWith(cacheDir.canonicalPath + File.separator)) { "File is outside export cache" }
                        val uri=FileProvider.getUriForFile(this,"$packageName.files",file)
                        val open=Intent(Intent.ACTION_VIEW).setDataAndType(uri,call.argument<String>("mime")).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        try { startActivity(open); result.success(null) }
                        catch(e:android.content.ActivityNotFoundException){result.error("NO_VIEWER","No installed app can open this file. Save or share it instead.",null)}
                    }
                    else -> result.notImplemented()
                }
            } catch(e:Exception){result.error("PLATFORM",e.message,null)}
        }
    }
    override fun onNewIntent(intent:Intent){super.onNewIntent(intent);setIntent(intent);link=intent.getStringExtra("link");platformChannel?.invokeMethod("linkAvailable",null)}
    @Deprecated("Activity result API is provided by FlutterActivity")
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?){
        super.onActivityResult(requestCode,resultCode,data)
        if(sheetsAuthorization.activityResult(requestCode,resultCode,data))return
        if(requestCode!=7401&&requestCode!=7402)return
        val reply=pending?:return;val bytes=pendingBytes;pending=null;pendingBytes=null
        val uri=data?.data
        if(resultCode!=Activity.RESULT_OK||uri==null){reply.success(null);return}
        executor.execute {
            try {
                if(requestCode==7401){requireNotNull(bytes);requireNotNull(contentResolver.openOutputStream(uri,"wt")).use{it.write(bytes)};runOnUiThread{reply.success(uri.toString())}}
                else {val text=requireNotNull(contentResolver.openInputStream(uri)).use{stream->
                    val buffer=java.io.ByteArrayOutputStream();val block=ByteArray(8192);var read=stream.read(block)
                    while(read!=-1){if(buffer.size()+read>96*1024*1024)throw IllegalArgumentException("Backup exceeds 96 MB safety limit");buffer.write(block,0,read);read=stream.read(block)}
                    buffer.toString("UTF-8")
                };runOnUiThread{reply.success(text)}}
            }catch(e:Exception){runOnUiThread{reply.error("FILE",e.message,null)}}
        }
    }
}
