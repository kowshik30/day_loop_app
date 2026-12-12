package com.example.day_loop

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZonedDateTime
import java.util.UUID

object FocusEngine {
    private fun boot(context: Context) = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0)
    private fun intent(context: Context) = PendingIntent.getBroadcast(context, 401,
        Intent(context, FocusReceiver::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun elapsed(runtime: JSONObject): Int {
        val base = runtime.optInt("elapsedSeconds")
        val extra = if (runtime.optString("status") == "running")
            ((SystemClock.elapsedRealtime() - runtime.optLong("segmentStarted")) / 1000).coerceAtLeast(0).toInt() else 0
        return (base + extra).coerceIn(0, runtime.getInt("targetSeconds"))
    }
    private fun checkpoint(runtime: JSONObject) {
        runtime.put("elapsedSeconds", elapsed(runtime)).put("segmentStarted", SystemClock.elapsedRealtime())
        runtime.put("deadline", System.currentTimeMillis() + (runtime.getInt("targetSeconds") - runtime.getInt("elapsedSeconds")) * 1000L)
    }
    private fun writeSession(store: NativeStore, runtime: JSONObject, status: String) {
        val id = runtime.getString("sessionId")
        val session = store.get("focus_sessions", id) ?: return
        session.put("status", status).put("updated", Instant.now().toString())
            .put("focusedSeconds", if (runtime.optString("phase") == "focus") runtime.optInt("elapsedSeconds") else 0)
        if (status == "completed" || status == "stopped") session.put("endedAt", Instant.now().toString())
        store.put("focus_sessions", id, session)
    }
    @Synchronized fun command(context: Context, args: Bundle): String {
        check(NativeStore.path(context).exists()) { "Open DayLoop before starting a timer" }
        NativeStore(context).use { store ->
            check(store.db.version >= 2) { "Open DayLoop to finish the database update" }
            val action = args.getString("action") ?: "state"
            var runtime = store.get("focus_runtime", "active")
            store.transaction {
                when (action) {
                    "start" -> {
                        check(runtime == null || runtime!!.optString("status") !in listOf("running", "paused")) { "Stop or finish the current session first" }
                        val phase = args.getString("phase") ?: "focus"
                        require(phase == "focus" || phase == "break")
                        val minutes = args.getInt("minutes", 25)
                        require(minutes in 1..if (phase == "focus") 180 else 60) { "Choose 1–180 focus minutes or 1–60 break minutes" }
                        val taskId = args.getString("taskId")
                        val task = if (taskId == null) null else store.get("tasks", taskId)
                        check(taskId == null || (task?.optString("status") == "pending" && !task.optBoolean("deleted"))) { "Select an unfinished task" }
                        val id = UUID.randomUUID().toString()
                        val title = if (phase == "break") "A little break" else task?.optString("title") ?: "Focus session"
                        store.put("focus_sessions", id, JSONObject().put("id", id).put("title", title)
                            .put("day", LocalDate.now().toString()).put("taskId", taskId ?: JSONObject.NULL)
                            .put("phase", phase).put("targetSeconds", minutes * 60).put("focusedSeconds", 0)
                            .put("status", "running").put("startedAt", Instant.now().toString()).put("created", Instant.now().toString()))
                        runtime = JSONObject().put("sessionId", id).put("title", title).put("taskId", taskId ?: JSONObject.NULL)
                            .put("phase", phase).put("targetSeconds", minutes * 60).put("elapsedSeconds", 0)
                            .put("status", "running").put("segmentStarted", SystemClock.elapsedRealtime()).put("boot", boot(context))
                        checkpoint(runtime!!)
                    }
                    "pause" -> { check(runtime?.optString("status") == "running"); checkpoint(runtime!!); runtime!!.put("status", "paused"); writeSession(store, runtime!!, "paused") }
                    "resume" -> { check(runtime?.optString("status") == "paused"); runtime!!.put("status", "running").put("segmentStarted", SystemClock.elapsedRealtime()).put("boot", boot(context)); checkpoint(runtime!!); writeSession(store, runtime!!, "running") }
                    "stop" -> { if (runtime != null) { checkpoint(runtime!!); runtime!!.put("status", "stopped"); writeSession(store, runtime!!, "stopped") } }
                    "checkpoint", "state" -> { if (runtime?.optString("status") == "running" && runtime!!.optInt("boot") == boot(context)) checkpoint(runtime!!) }
                    else -> error("Unsupported timer action")
                }
                if (runtime != null) store.put("focus_runtime", "active", runtime!!)
            }
        }
        reconcile(context)
        NativeStore(context).use { return it.get("focus_runtime", "active")?.toString() ?: "null" }
    }
    @Synchronized fun reconcile(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (!NativeStore.path(context).exists()) return
        NativeStore(context).use { store ->
            if (store.db.version < 2) return
            val runtime = store.get("focus_runtime", "active")
            if (runtime == null) { manager.cancel(intent(context)); return }
            if (runtime.optString("status") == "running" && runtime.optInt("boot") != boot(context)) {
                // Monotonic time cannot cross reboot. Keep only previously checkpointed time.
                runtime.put("status", "paused").put("boot", boot(context))
                store.transaction { writeSession(store, runtime, "interrupted"); store.put("focus_runtime", "active", runtime) }
            }
            if (runtime.optString("status") != "running") { manager.cancel(intent(context)); return }
            checkpoint(runtime)
            if (runtime.getInt("elapsedSeconds") >= runtime.getInt("targetSeconds")) {
                runtime.put("status", "completed")
                store.transaction { writeSession(store, runtime, "completed"); store.put("focus_runtime", "active", runtime) }
                manager.cancel(intent(context))
                notifyCompletion(context, store, runtime)
            } else {
                store.put("focus_runtime", "active", runtime)
                val at = runtime.getLong("deadline")
                try {
                    if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent(context))
                    else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent(context))
                } catch (_: SecurityException) { manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent(context)) }
            }
        }
    }
    private fun notifyCompletion(context: Context, store: NativeStore, runtime: JSONObject) {
        val s = store.get("preferences", "settings") ?: JSONObject()
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled() || NotificationRuleEngine.quiet(s, ZonedDateTime.now())) return
        val channel = "focus_sessions"
        if (Build.VERSION.SDK_INT >= 26) (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .createNotificationChannel(NotificationChannel(channel, "Focus sessions", NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(context, 402, Intent(context, MainActivity::class.java).putExtra("link", "focus")
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        try { NotificationManagerCompat.from(context).notify(402, NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_notification).setContentTitle(if (runtime.optString("phase") == "focus") "Focus session complete" else "Your break is complete")
            .setContentText("Take a moment, then choose your next step.").setContentIntent(open).setAutoCancel(true).build()) }
        catch (_: SecurityException) { }
    }
}
