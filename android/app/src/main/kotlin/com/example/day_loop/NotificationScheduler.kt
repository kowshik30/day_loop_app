package com.example.day_loop

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.time.ZonedDateTime

object NotificationScheduler {
    private val ids = mapOf("morning" to 101, "afternoon" to 102, "evening" to 103,
        "review" to 104, "reflection" to 105, "weekly" to 106, "midnight" to 107, "recovery" to 108)
    private val routines = listOf("morning", "afternoon", "evening", "review", "reflection", "weekly")

    private fun alarmIntent(context: Context, kind: String): PendingIntent = PendingIntent.getBroadcast(
        context, ids.getValue(kind),
        Intent(context, DayLoopReceiver::class.java).setAction("dayloop.ALARM").putExtra("kind", kind),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun schedule(context: Context, kind: String, at: Long): String {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = alarmIntent(context, kind)
        // Setting an alarm with the same PendingIntent replaces it without duplicates.
        try {
            if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
                return "Exact alarm"
            }
        } catch (_: SecurityException) {
            // Special access can change between checking and scheduling.
        }
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        return "Inexact alarm (Android may delay delivery)"
    }

    private fun cancel(context: Context, kind: String) {
        (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(alarmIntent(context, kind))
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(ids.getValue(kind))
    }

    fun recover(context: Context) {
        schedule(context, "recovery", System.currentTimeMillis() + 5 * 60000L)
    }

    @Synchronized
    fun reconcile(context: Context, clearDisplayed: Boolean = false) {
        if (!NativeStore.path(context).exists()) return
        if (clearDisplayed) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            routines.forEach { manager.cancel(ids.getValue(it)) }
        }
        val now = ZonedDateTime.now()
        // Keep rollover alive even if a transient database failure prevents routine scheduling.
        schedule(context, "midnight", now.toLocalDate().plusDays(1).atStartOfDay(now.zone).toInstant().toEpochMilli() + 1000)
        NativeStore(context).use { store ->
            val settings = store.get("preferences", "settings") ?: return@use
            store.maintain(settings)
            val day = now.toLocalDate().toString()
            val daily = store.get("days", day)
            val tasks = store.tasks(day)
            val appreciated = store.get("notification_records", "appreciation:$day") != null
            val reflected = store.get("reflections", day) != null
            val snooze = store.get("notification_records", "snooze:$day")?.optLong("until", 0L) ?: 0L
            channels(context, settings)
            val allowed = NotificationManagerCompat.from(context).areNotificationsEnabled()
            var planned = 0
            for (kind in routines) {
                val next = if (allowed) NotificationTiming.next(kind, settings, tasks, daily,
                    store.get("notification_records", "$day:$kind"), appreciated, reflected, snooze, now) else null
                if (next == null) {
                    cancel(context, kind)
                    store.db.delete("notification_records", "id=?", arrayOf("scheduled:$kind"))
                    continue
                }
                val mode = schedule(context, kind, next.toInstant().toEpochMilli())
                store.put("notification_records", "scheduled:$kind", JSONObject()
                    .put("kind", kind).put("at", next.toInstant().toEpochMilli())
                    .put("day", next.toLocalDate().toString()).put("mode", mode))
                planned++
            }
            store.put("notification_records", "scheduler-health", JSONObject()
                .put("at", System.currentTimeMillis()).put("scheduled", planned)
                .put("status", when {
                    !allowed -> "Notifications are disabled in Android settings"
                    !settings.optBoolean("onboarded") -> "Finish onboarding to activate reminders"
                    settings.optBoolean("vacation") -> "Vacation mode pauses reminders"
                    planned == 0 -> "No eligible reminders: check active days and enabled check-ins"
                    else -> "$planned reminder alarms scheduled"
                }))
            for (achievement in store.objects("achievements")) {
                val name = achievement.optString("name")
                if (store.get("notification_records", "achievement:$name") == null &&
                    NotificationRuleEngine.allowed(settings, daily, now)) {
                    if (post(context, "review", NotificationDecision("A small milestone",
                            "You've earned $name. Keep growing, one small step at a time.", "achievements", "insights"),
                            settings, 500 + name.hashCode().and(0xFFF))) {
                        store.put("notification_records", "achievement:$name", JSONObject().put("at", System.currentTimeMillis()))
                    }
                }
            }
        }
        (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(alarmIntent(context, "recovery"))
    }

    @Synchronized
    fun trigger(context: Context, kind: String) {
        if (kind == "midnight" || kind == "recovery") {
            reconcile(context)
            return
        }
        if (kind !in routines || !NativeStore.path(context).exists()) return
        // Always replace a consumed alarm, even when late, snoozed, or no longer relevant.
        try {
            NativeStore(context).use { store ->
                val settings = store.get("preferences", "settings") ?: return@use
                store.maintain(settings)
                val now = ZonedDateTime.now()
                val day = now.toLocalDate().toString()
                if (!NotificationTiming.enabled(kind, settings)) return@use
                if (now.isBefore(NotificationTiming.base(kind, settings, now.toLocalDate(), now))) return@use
                if ((store.get("notification_records", "snooze:$day")?.optLong("until", 0L) ?: 0L) > System.currentTimeMillis()) return@use
                if (kind == "reflection" && store.get("reflections", day) != null) return@use
                val tasks = store.tasks(day)
                val decision = NotificationRuleEngine.evaluate(kind, tasks, settings, store.get("days", day),
                    store.get("notification_records", "appreciation:$day") != null, now) ?: return@use
                val key = "$day:$kind"
                val record = store.get("notification_records", key)
                val last = record?.optLong("lastAt", 0L) ?: 0L
                val newAppreciation = decision.appreciation && record?.optBoolean("appreciation") != true
                if (last > 0 && !newAppreciation) {
                    val repeat = kind == "morning" || kind == "review" || !record!!.optBoolean("delivered", true)
                    if (!repeat || System.currentTimeMillis() - last < NotificationTiming.intervalMillis(kind, settings) - 1000) return@use
                }
                val delivered = post(context, kind, decision, settings)
                store.transaction {
                    store.put("notification_records", key, JSONObject().put("lastAt", System.currentTimeMillis())
                        .put("delivered", delivered).put("appreciation", decision.appreciation))
                    if (delivered && decision.appreciation) store.put("notification_records", "appreciation:$day",
                        JSONObject().put("at", System.currentTimeMillis()))
                    if (kind == "review" && tasks.isEmpty()) {
                        val daily = store.get("days", day) ?: JSONObject()
                        store.put("days", day, daily.put("unplanned", true))
                    }
                    store.log(if (delivered) "$kind delivered for $day" else "$kind blocked by Android notification settings")
                }
            }
        } finally {
            reconcile(context)
        }
    }

    private fun channelId(base: String, settings: JSONObject): String =
        "${base}_s${if (settings.optBoolean("sound", true)) 1 else 0}v${if (settings.optBoolean("vibration", true)) 1 else 0}"

    private fun channels(context: Context, settings: JSONObject) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        mapOf("daily_planning" to "Daily planning", "progress_checkins" to "Progress check-ins",
            "pending_reminders" to "Pending-task reminders", "achievements" to "Achievements",
            "weekly_summaries" to "Weekly summaries").forEach { (id, name) ->
            manager.createNotificationChannel(NotificationChannel(channelId(id, settings), name, NotificationManager.IMPORTANCE_DEFAULT).apply {
                enableVibration(settings.optBoolean("vibration", true))
                if (!settings.optBoolean("sound", true)) setSound(null, null)
            })
        }
    }

    private fun launch(context: Context, link: String, request: Int): PendingIntent = PendingIntent.getActivity(
        context, request, Intent(context, MainActivity::class.java).putExtra("link", link)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun action(context: Context, action: String, kind: String): PendingIntent = PendingIntent.getBroadcast(
        context, ids.getValue(kind) * 10 + when (action) { "snooze" -> 1; "skip" -> 2; else -> 3 },
        Intent(context, DayLoopReceiver::class.java).setAction("dayloop.ACTION").putExtra("action", action).putExtra("kind", kind),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun post(context: Context, kind: String, decision: NotificationDecision, settings: JSONObject, overrideId: Int? = null): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(channelId(decision.channel, settings))?.importance == NotificationManager.IMPORTANCE_NONE) return false
        }
        val builder = NotificationCompat.Builder(context, channelId(decision.channel, settings))
            .setSmallIcon(R.drawable.ic_notification).setContentTitle(decision.title).setContentText(decision.message)
            .setStyle(NotificationCompat.BigTextStyle().bigText(decision.message)).setColor(Color.rgb(22, 128, 93))
            .setAutoCancel(true).setOnlyAlertOnce(false).setContentIntent(launch(context, decision.link, ids.getValue(kind)))
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
        if (kind == "morning") {
            builder.addAction(0, "Create task", launch(context, "create", 201))
            builder.addAction(0, "Skip day", action(context, "skip", kind))
        } else if (!decision.appreciation && kind in listOf("afternoon", "evening", "review")) {
            builder.addAction(0, "View pending tasks", launch(context, "pending", 202))
            builder.addAction(0, "Log completed tasks", launch(context, "complete", 203))
            if (kind == "review") builder.addAction(0, "Move to tomorrow", action(context, "move", kind))
        }
        if (!decision.appreciation) builder.addAction(0, "Snooze", action(context, "snooze", kind))
        return try {
            NotificationManagerCompat.from(context).notify(overrideId ?: ids.getValue(kind), builder.build())
            true
        } catch (_: SecurityException) {
            false
        }
    }
}

class ReconcileWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result = try {
        NotificationBridge.reconcile(applicationContext)
        Result.success()
    } catch (_: Exception) {
        Result.retry()
    }
}
