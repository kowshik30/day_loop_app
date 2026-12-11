package com.example.day_loop

import org.json.JSONObject
import java.time.Instant
import java.time.ZonedDateTime

/** Pure alarm planning; every eventual delivery still evaluates current database state. */
object NotificationTiming {
    val defaults = mapOf("morning" to 420, "afternoon" to 780, "evening" to 1080, "review" to 1260)

    fun parent(kind: String): String = when (kind) {
        "reflection" -> "review"
        "weekly" -> "morning"
        else -> kind
    }

    fun enabled(kind: String, settings: JSONObject): Boolean = when (kind) {
        "reflection" -> settings.optBoolean("reflectionReminder", true)
        "weekly" -> settings.optBoolean("weeklyReport", true)
        else -> settings.optBoolean("${kind}Enabled", true)
    }

    fun base(kind: String, settings: JSONObject, date: java.time.LocalDate, now: ZonedDateTime): ZonedDateTime {
        val key = parent(kind)
        val minute = settings.optInt(key, defaults.getValue(key)).coerceIn(0, 1439)
        return date.atTime(minute / 60, minute % 60).atZone(now.zone)
            .plusMinutes(if (kind == "reflection") 5L else 0L)
    }

    fun intervalMillis(kind: String, settings: JSONObject): Long =
        settings.optInt(if (kind == "morning") "noTaskInterval" else "pendingInterval", 30)
            .coerceIn(1, 1440) * 60000L

    fun next(
        kind: String,
        settings: JSONObject,
        tasks: List<JSONObject>,
        daily: JSONObject?,
        record: JSONObject?,
        appreciated: Boolean,
        reflected: Boolean,
        snoozeUntil: Long,
        now: ZonedDateTime
    ): ZonedDateTime? {
        if (!settings.optBoolean("onboarded") || settings.optBoolean("vacation") || !enabled(kind, settings)) return null
        val pending = tasks.any { it.optString("status") == "pending" }
        val allCompleted = tasks.isNotEmpty() && tasks.all { it.optString("status") == "completed" }
        val appreciationReady = kind == "review" && allCompleted && !appreciated
        val soon = now.toInstant().toEpochMilli() + 1500L
        // Also plan the next active date when today's reminder is unnecessary or delivered.
        // This gives routine alarms a recovery path independent of the midnight callback.
        for (offset in 0L..14L) {
            val date = now.toLocalDate().plusDays(offset)
            if (!NotificationRuleEngine.active(settings, date)) continue
            if (kind == "weekly" && date.dayOfWeek.value != 1) continue
            val today = offset == 0L
            if (today && daily?.optBoolean("skipped") == true) continue
            if (today) {
                val relevant = when (kind) {
                    "morning" -> tasks.isEmpty()
                    "afternoon", "evening" -> pending
                    "review" -> tasks.isEmpty() || pending || appreciationReady
                    "reflection" -> !reflected
                    else -> true
                }
                if (!relevant) continue
            }
            val base = base(kind, settings, date, now)
            if (base.toLocalDate() != date) continue
            var at = base.toInstant().toEpochMilli()
            if (today) {
                val last = record?.optLong("lastAt", 0L) ?: 0L
                val repeat = kind == "morning" && tasks.isEmpty() || kind == "review" && pending
                val failed = record != null && !record.optBoolean("delivered", true)
                val newAppreciation = appreciationReady && record?.optBoolean("appreciation") != true
                if (last > 0 && !newAppreciation) {
                    if (!repeat && !failed) continue
                    at = maxOf(at, last + intervalMillis(kind, settings))
                }
                at = maxOf(at, soon, snoozeUntil)
            }
            var candidate = Instant.ofEpochMilli(at).atZone(now.zone)
            if (NotificationRuleEngine.quiet(settings, candidate)) {
                val end = settings.optInt("quietEnd", 420).coerceIn(0, 1439)
                var resume = candidate.toLocalDate().atTime(end / 60, end % 60).atZone(now.zone)
                if (!resume.isAfter(candidate)) resume = resume.plusDays(1)
                candidate = resume
            }
            if (candidate.toLocalDate() == date && candidate.isAfter(now)) return candidate
        }
        return null
    }
}
