package com.example.day_loop

import org.json.JSONObject
import org.json.JSONArray
import java.time.LocalDate
import java.time.ZonedDateTime

data class NotificationDecision(val title:String,val message:String,val channel:String,val link:String="pending",val appreciation:Boolean=false)
/** Pure state evaluation. No static reminder is trusted to reflect current task state. */
object NotificationRuleEngine {
    fun active(s:JSONObject,date:LocalDate):Boolean {
        val list=s.optJSONArray("activeDays")?:JSONArray("[1,2,3,4,5,6,7]")
        return (0 until list.length()).any{list.optInt(it)==date.dayOfWeek.value}&&(s.optBoolean("weekends",true)||date.dayOfWeek.value<6)
    }
    fun quiet(s:JSONObject,now:ZonedDateTime):Boolean{
        val minute=now.hour*60+now.minute;val start=s.optInt("quietStart",1380);val end=s.optInt("quietEnd",420)
        return if(start==end)false else if(start<end)minute in start until end else minute>=start||minute<end
    }
    fun allowed(s:JSONObject,day:JSONObject?,now:ZonedDateTime)=s.optBoolean("onboarded")&&!s.optBoolean("vacation")&&day?.optBoolean("skipped")!=true&&active(s,now.toLocalDate())&&!quiet(s,now)
    fun evaluate(kind:String,tasks:List<JSONObject>,s:JSONObject,day:JSONObject?,appreciated:Boolean,now:ZonedDateTime):NotificationDecision?{
        if(!allowed(s,day,now))return null
        val completed=tasks.count{it.optString("status")=="completed"};val pending=tasks.count{it.optString("status")=="pending"};val high=tasks.count{it.optString("status")=="pending"&&it.optString("priority")=="High"}
        val decision = when(kind){
            "morning"->if(tasks.isEmpty()) {
                NotificationDecision("Give today a clear direction",MorningMotivation.message(now.toLocalDate()),"daily_planning","create")
            }else null
            "afternoon"->if(pending>0)NotificationDecision("Keep your momentum","You've completed $completed of ${tasks.size} tasks. Update your progress.","progress_checkins")else null
            "evening"->if(pending>0)NotificationDecision("Finish what matters","You have $pending tasks remaining today.${if(high>0)" $high are high priority." else ""}","progress_checkins")else null
            "review"->when{tasks.isNotEmpty()&&completed==tasks.size&&!appreciated->NotificationDecision("You showed up for yourself","Excellent work! You've accomplished everything you planned today. Be proud of your progress.","achievements","today",true)
                pending>0->NotificationDecision("Progress still counts","You've made meaningful progress today. You still have $pending tasks remaining.","pending_reminders")
                tasks.isEmpty()->NotificationDecision("Tomorrow is a fresh beginning","An unplanned day is still part of your story. Make room for one small step tomorrow.","daily_planning","create")
                else->null}
            "reflection"->if(s.optBoolean("reflectionReminder",true))NotificationDecision("A moment for you","What went well today? Capture a little reflection.","progress_checkins","reflection")else null
            "weekly"->if(s.optBoolean("weeklyReport",true)&&now.dayOfWeek.value==1)NotificationDecision("Your weekly story","See your progress, celebrate your wins, and plan a manageable week.","weekly_summaries","insights")else null
            else->null
        }
        if(s.optBoolean("motivation",true)||decision==null)return decision
        val plain=when(kind){
            "morning"->"No tasks planned today. Create your daily plan."
            "afternoon","evening"->"Completed $completed of ${tasks.size} tasks. $pending pending."
            "review"->if(decision.appreciation)"All ${tasks.size} planned tasks completed."else if(tasks.isEmpty())"No tasks planned today."else "$pending tasks remain pending."
            "reflection"->"Your daily reflection is ready to write."
            else->"Your weekly productivity summary is available."
        }
        return decision.copy(title="DayLoop",message=plain)
    }
}
