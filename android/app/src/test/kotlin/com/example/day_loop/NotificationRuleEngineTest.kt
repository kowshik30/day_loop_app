package com.example.day_loop

import org.junit.Assert.*
import org.junit.Test
import org.json.JSONObject
import java.time.ZonedDateTime

class NotificationRuleEngineTest {
    private fun settings()=JSONObject("""{"onboarded":true,"activeDays":[1,2,3,4,5,6,7],"quietStart":1380,"quietEnd":420,"weekends":true}""")
    private val morning=ZonedDateTime.parse("2026-12-09T08:00:00+05:30[Asia/Kolkata]")
    private fun task(status:String="pending",priority:String="Medium")=JSONObject().put("status",status).put("priority",priority)
    @Test fun zeroTasksProducesMorningPlanning(){val d=NotificationRuleEngine.evaluate("morning",emptyList(),settings(),null,false,morning);assertEquals("create",d?.link)}
    @Test fun existingTaskSuppressesPlanning(){assertNull(NotificationRuleEngine.evaluate("morning",listOf(task()),settings(),null,false,morning))}
    @Test fun checkInUsesActualCounts(){val d=NotificationRuleEngine.evaluate("afternoon",listOf(task("completed"),task()),settings(),null,false,morning);assertTrue(d!!.message.contains("1 of 2"))}
    @Test fun eveningIncludesHighPriorityCount(){val d=NotificationRuleEngine.evaluate("evening",listOf(task(priority="High")),settings(),null,false,morning);assertTrue(d!!.message.contains("1 are high priority"))}
    @Test fun quietHoursCrossMidnight(){val s=settings();assertTrue(NotificationRuleEngine.quiet(s,morning.withHour(23)));assertTrue(NotificationRuleEngine.quiet(s,morning.withHour(6)));assertFalse(NotificationRuleEngine.quiet(s,morning))}
    @Test fun sameQuietStartAndEndDisablesQuietHours(){val s=settings().put("quietStart",420).put("quietEnd",420);assertFalse(NotificationRuleEngine.quiet(s,morning))}
    @Test fun skippedDaySuppressesReminders(){assertNull(NotificationRuleEngine.evaluate("review",listOf(task()),settings(),JSONObject().put("skipped",true),false,morning))}
    @Test fun vacationSuppressesReminders(){assertNull(NotificationRuleEngine.evaluate("morning",emptyList(),settings().put("vacation",true),null,false,morning))}
    @Test fun inactiveDaySuppressesReminders(){assertNull(NotificationRuleEngine.evaluate("morning",emptyList(),settings().put("activeDays",org.json.JSONArray("[1]")),null,false,morning))}
    @Test fun appreciationRequiresAllPlannedTasksCompleted(){assertNull(NotificationRuleEngine.evaluate("review",listOf(task("completed"),task("cancelled")),settings(),null,false,morning));assertNull(NotificationRuleEngine.evaluate("review",listOf(task("completed"),task("rescheduled")),settings(),null,false,morning))}
    @Test fun appreciationIsSentOnlyOnce(){val tasks=listOf(task("completed"));assertTrue(NotificationRuleEngine.evaluate("review",tasks,settings(),null,false,morning)!!.appreciation);assertNull(NotificationRuleEngine.evaluate("review",tasks,settings(),null,true,morning))}
    @Test fun zeroTaskDayIsSupportiveWithoutAppreciation(){assertFalse(NotificationRuleEngine.evaluate("review",emptyList(),settings(),null,false,morning)!!.appreciation)}
    @Test fun finalCompletionStopsPendingCheckIn(){assertNull(NotificationRuleEngine.evaluate("afternoon",listOf(task("completed")),settings(),null,false,morning))}
    @Test fun reopeningResumesPendingCheckIn(){assertNotNull(NotificationRuleEngine.evaluate("afternoon",listOf(task()),settings(),null,true,morning))}
}
