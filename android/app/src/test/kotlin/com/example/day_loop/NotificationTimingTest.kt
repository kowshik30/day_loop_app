package com.example.day_loop

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.ZonedDateTime

class NotificationTimingTest {
    private val now = ZonedDateTime.parse("2026-12-11T08:00:00+05:30[Asia/Kolkata]")
    private fun settings() = JSONObject("""{"onboarded":true,"activeDays":[1,2,3,4,5,6,7],"quietStart":1380,"quietEnd":420,"weekends":true}""")
    private fun task(status: String = "pending") = JSONObject().put("status", status)
    private fun next(kind: String, tasks: List<JSONObject> = emptyList(), s: JSONObject = settings(),
                     day: JSONObject? = null, record: JSONObject? = null, at: ZonedDateTime = now,
                     appreciated: Boolean = false, reflected: Boolean = false, snooze: Long = 0L) =
        NotificationTiming.next(kind, s, tasks, day, record, appreciated, reflected, snooze, at)

    @Test fun plannedMorningStillArmsTheFollowingDay() {
        val next = next("morning", listOf(task()))!!
        assertEquals(now.toLocalDate().plusDays(1), next.toLocalDate())
        assertEquals(7, next.hour)
    }
    @Test fun resolvedTasksStillArmTheNextAfternoon() {
        val next = next("afternoon", listOf(task("completed")))!!
        assertEquals(now.toLocalDate().plusDays(1), next.toLocalDate())
        assertEquals(13, next.hour)
    }
    @Test fun morningRepeatsUseTheConfiguredInterval() {
        val record = JSONObject().put("lastAt", now.minusMinutes(10).toInstant().toEpochMilli())
        assertEquals(now.plusMinutes(20), next("morning", record = record))
    }
    @Test fun aDeliveredCheckInIsNotRepeatedThatDay() {
        val afternoon = now.withHour(14)
        val record = JSONObject().put("lastAt", afternoon.minusMinutes(30).toInstant().toEpochMilli())
        assertEquals(afternoon.toLocalDate().plusDays(1), next("afternoon", listOf(task()), record = record, at = afternoon)!!.toLocalDate())
    }
    @Test fun aFailedDeliveryRetriesWithoutAnAlarmLoop() {
        val afternoon = now.withHour(14)
        val record = JSONObject().put("lastAt", afternoon.minusMinutes(10).toInstant().toEpochMilli()).put("delivered", false)
        assertEquals(afternoon.plusMinutes(20), next("afternoon", listOf(task()), record = record, at = afternoon))
    }
    @Test fun cancelledDayDoesNotCauseContinuousReviewAlarms() {
        assertEquals(now.toLocalDate().plusDays(1), next("review", listOf(task("cancelled")))!!.toLocalDate())
    }
    @Test fun skippedDaySchedulesTheNextActiveDay() {
        assertEquals(now.toLocalDate().plusDays(1), next("morning", day = JSONObject().put("skipped", true))!!.toLocalDate())
    }
    @Test fun pendingCheckInWaitsUntilQuietHoursEnd() {
        val s = settings().put("quietStart", 720).put("quietEnd", 840)
        assertEquals(14, next("afternoon", listOf(task()), s = s)!!.hour)
    }
    @Test fun snoozeIsRespected() {
        val afternoon = now.withHour(13)
        val until = afternoon.plusMinutes(30)
        assertEquals(until, next("afternoon", listOf(task()), at = afternoon, snooze = until.toInstant().toEpochMilli()))
    }
    @Test fun reviewCompletionDoesNotWaitForTheOldPendingInterval() {
        val evening = now.withHour(21).withMinute(10)
        val record = JSONObject().put("lastAt", evening.minusMinutes(10).toInstant().toEpochMilli())
        val next = next("review", listOf(task("completed")), record = record, at = evening)!!
        assertTrue(next.isBefore(evening.plusSeconds(2)))
    }
    @Test fun reflectionRemainsIndependentOfReviewToggle() {
        assertNotNull(next("reflection", s = settings().put("reviewEnabled", false)))
        assertNull(next("reflection", s = settings().put("reflectionReminder", false)))
    }
    @Test fun alreadyReflectedDayIsNotPromptedAgain() {
        assertEquals(now.toLocalDate().plusDays(1), next("reflection", reflected = true)!!.toLocalDate())
    }
    @Test fun vacationAndEmptyActiveDaysDoNotScheduleRoutines() {
        assertNull(next("morning", s = settings().put("vacation", true)))
        assertNull(next("morning", s = settings().put("activeDays", org.json.JSONArray())))
    }
}
