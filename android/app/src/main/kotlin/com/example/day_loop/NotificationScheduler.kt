package com.example.day_loop

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.graphics.Color
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.*
import org.json.JSONObject
import java.time.ZonedDateTime
import java.time.Instant

object NotificationScheduler {
    private val ids=mapOf("morning" to 101,"afternoon" to 102,"evening" to 103,"review" to 104,"reflection" to 105,"weekly" to 106,"midnight" to 107)
    private val defaultTimes=mapOf("morning" to 420,"afternoon" to 780,"evening" to 1080,"review" to 1260)
    private fun alarmIntent(context:Context,kind:String)=PendingIntent.getBroadcast(context,ids.getValue(kind),Intent(context,DayLoopReceiver::class.java).setAction("dayloop.ALARM").putExtra("kind",kind),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun schedule(context:Context,kind:String,at:Long){val manager=context.getSystemService(Context.ALARM_SERVICE) as AlarmManager;val intent=alarmIntent(context,kind);manager.cancel(intent);try{if(Build.VERSION.SDK_INT<31||manager.canScheduleExactAlarms())manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,intent)else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,intent)}catch(_:SecurityException){manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,intent)}}
    private fun cancel(context:Context,kind:String){(context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(alarmIntent(context,kind));(context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(ids.getValue(kind))}
    @Synchronized fun reconcile(context:Context,clearDisplayed:Boolean=false){
        if(clearDisplayed){val manager=context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager;ids.values.filter{it!=107}.forEach{manager.cancel(it)}}
        if(!NativeStore.path(context).exists())return
        NativeStore(context).use{store->
            val s=store.get("preferences","settings")?:return;store.maintain(s)
            val now=ZonedDateTime.now();val day=now.toLocalDate().toString();val daily=store.get("days",day);val tasks=store.tasks(day)
            channels(context,s)
            val alarm=context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            for((kind,_) in ids){if(kind=="midnight")continue;alarm.cancel(alarmIntent(context,kind))}
            val eligible=NotificationManagerCompat.from(context).areNotificationsEnabled()&&s.optBoolean("onboarded")&&!s.optBoolean("vacation")&&daily?.optBoolean("skipped")!=true&&NotificationRuleEngine.active(s,now.toLocalDate())
            if(!eligible){ids.keys.filter{it!="midnight"}.forEach{cancel(context,it)}}else{
                for(kind in ids.keys.filter{it!="midnight"}){
                    val parent=if(kind=="reflection")"review" else if(kind=="weekly")"morning" else kind
                    if(kind in defaultTimes.keys&&!s.optBoolean("${parent}Enabled",true)){cancel(context,kind);continue}
                    if(kind=="reflection"&&!s.optBoolean("reflectionReminder",true)||kind=="weekly"&&(!s.optBoolean("weeklyReport",true)||now.dayOfWeek.value!=1)){cancel(context,kind);continue}
                    val minute=s.optInt(parent,defaultTimes.getValue(parent))
                    val base=now.toLocalDate().atTime(minute/60,minute%60).atZone(now.zone).plusMinutes(if(kind=="reflection")5 else 0)
                    val record=store.get("notification_records","$day:$kind")
                    val repeat=kind=="morning"&&tasks.isEmpty()||kind=="review"&&tasks.any{it.optString("status")=="pending"}
                    val appropriate=when(kind){"morning"->tasks.isEmpty();"afternoon","evening"->tasks.any{it.optString("status")=="pending"};"review"->tasks.isEmpty()||tasks.any{it.optString("status")=="pending"}||tasks.all{it.optString("status")=="completed"}&&store.get("notification_records","appreciation:$day")==null;else->true}
                    if(!appropriate){cancel(context,kind);continue}
                    var at=if(record==null)maxOf(base.toInstant().toEpochMilli(),System.currentTimeMillis()+1500)else if(repeat)maxOf(record.optLong("lastAt")+s.optInt(if(kind=="morning")"noTaskInterval" else "pendingInterval",30).coerceAtLeast(1)*60000L,System.currentTimeMillis()+1500)else Long.MAX_VALUE
                    val snooze=store.get("notification_records","snooze:$day")?.optLong("until",0)?:0;at=maxOf(at,snooze)
                    if(at<Long.MAX_VALUE){var candidate=Instant.ofEpochMilli(at).atZone(now.zone);if(NotificationRuleEngine.quiet(s,candidate)){val end=s.optInt("quietEnd",420);var resume=candidate.toLocalDate().atTime(end/60,end%60).atZone(now.zone);if(!resume.isAfter(candidate))resume=resume.plusDays(1);candidate=resume;at=candidate.toInstant().toEpochMilli()};if(candidate.toLocalDate()==now.toLocalDate()){schedule(context,kind,at);store.put("notification_records","scheduled:$kind",JSONObject().put("at",at).put("day",day))}}
                }
                // Completion following review time can earn appreciation immediately, once.
                val review=s.optInt("review",1260)
                if(s.optBoolean("reviewEnabled",true)&&now.hour*60+now.minute>=review&&tasks.isNotEmpty()&&tasks.all{it.optString("status")=="completed"}){
                    val decision=NotificationRuleEngine.evaluate("review",tasks,s,daily,store.get("notification_records","appreciation:$day")!=null,now)
                    if(decision!=null&&post(context,"review",decision,s)){store.put("notification_records","appreciation:$day",JSONObject().put("at",System.currentTimeMillis()));store.put("notification_records","$day:review",JSONObject().put("lastAt",System.currentTimeMillis()))}
                }
            }
            schedule(context,"midnight",now.toLocalDate().plusDays(1).atStartOfDay(now.zone).toInstant().toEpochMilli()+1000)
            for(achievement in store.objects("achievements")){val id=achievement.optString("name");if(store.get("notification_records","achievement:$id")==null&&NotificationRuleEngine.allowed(s,daily,now)){
                if(post(context,"review",NotificationDecision("A small milestone","You've earned $id. Keep growing, one small step at a time.","achievements","insights"),s,500+id.hashCode().and(0xFFF))){store.put("notification_records","achievement:$id",JSONObject().put("at",System.currentTimeMillis()))}
            }}
        }
    }
    @Synchronized fun trigger(context:Context,kind:String){
        if(kind=="midnight"){reconcile(context);return};if(!NativeStore.path(context).exists())return
        NativeStore(context).use{store->
            val s=store.get("preferences","settings")?:return;store.maintain(s)
            val now=ZonedDateTime.now();val day=now.toLocalDate().toString();val key="$day:$kind"
            val parent=if(kind=="reflection")"review" else if(kind=="weekly")"morning" else kind
            if(kind in defaultTimes.keys&&!s.optBoolean("${parent}Enabled",true))return
            val minute=s.optInt(parent,defaultTimes.getValue(parent))
            val base=now.toLocalDate().atTime(minute/60,minute%60).atZone(now.zone).plusMinutes(if(kind=="reflection")5 else 0)
            if(now.isBefore(base))return
            val last=store.get("notification_records",key)?.optLong("lastAt")?:0
            val interval=s.optInt(if(kind=="morning")"noTaskInterval" else "pendingInterval",30).coerceAtLeast(1)*60000L
            if(last>0&&(kind!in listOf("morning","review")||System.currentTimeMillis()-last<interval-1000))return
            val snooze=store.get("notification_records","snooze:$day")?.optLong("until",0)?:0
            if(snooze>System.currentTimeMillis())return
            val decision=NotificationRuleEngine.evaluate(kind,store.tasks(day),s,store.get("days",day),store.get("notification_records","appreciation:$day")!=null,now)
            if(decision!=null&&post(context,kind,decision,s)){store.put("notification_records",key,JSONObject().put("lastAt",System.currentTimeMillis()));if(decision.appreciation)store.put("notification_records","appreciation:$day",JSONObject().put("at",System.currentTimeMillis()));store.log("$kind delivered for $day");if(kind=="review"&&store.tasks(day).isEmpty()){val daily=store.get("days",day)?:JSONObject();store.put("days",day,daily.put("unplanned",true))}}
        }
        reconcile(context)
    }
    private fun channelId(base:String,s:JSONObject)="${base}_s${if(s.optBoolean("sound",true))1 else 0}v${if(s.optBoolean("vibration",true))1 else 0}"
    private fun channels(context:Context,s:JSONObject){val manager=context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        mapOf("daily_planning" to "Daily planning","progress_checkins" to "Progress check-ins","pending_reminders" to "Pending-task reminders","achievements" to "Achievements","weekly_summaries" to "Weekly summaries").forEach{(id,name)->manager.createNotificationChannel(NotificationChannel(channelId(id,s),name,NotificationManager.IMPORTANCE_DEFAULT).apply{enableVibration(s.optBoolean("vibration",true));if(!s.optBoolean("sound",true))setSound(null,null)})}
    }
    private fun launch(context:Context,link:String,request:Int)=PendingIntent.getActivity(context,request,Intent(context,MainActivity::class.java).putExtra("link",link).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun action(context:Context,action:String,kind:String)=PendingIntent.getBroadcast(context,ids.getValue(kind)*10+if(action=="snooze")1 else if(action=="skip")2 else 3,Intent(context,DayLoopReceiver::class.java).setAction("dayloop.ACTION").putExtra("action",action).putExtra("kind",kind),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun post(context:Context,kind:String,decision:NotificationDecision,s:JSONObject,overrideId:Int?=null):Boolean{
        if(!NotificationManagerCompat.from(context).areNotificationsEnabled())return false
        val builder=NotificationCompat.Builder(context,channelId(decision.channel,s)).setSmallIcon(com.example.day_loop.R.drawable.ic_notification).setContentTitle(decision.title).setContentText(decision.message).setStyle(NotificationCompat.BigTextStyle().bigText(decision.message)).setColor(Color.rgb(22,128,93)).setAutoCancel(true).setOnlyAlertOnce(true).setContentIntent(launch(context,decision.link,ids.getValue(kind))).setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
        if(kind=="morning"){builder.addAction(0,"Create task",launch(context,"create",201));builder.addAction(0,"Skip day",action(context,"skip",kind))}
        else if(!decision.appreciation&&kind in listOf("afternoon","evening","review")){builder.addAction(0,"View pending tasks",launch(context,"pending",202));builder.addAction(0,"Log completed tasks",launch(context,"complete",203));if(kind=="review")builder.addAction(0,"Move to tomorrow",action(context,"move",kind))}
        if(!decision.appreciation)builder.addAction(0,"Snooze",action(context,"snooze",kind))
        return try{NotificationManagerCompat.from(context).notify(overrideId?:ids.getValue(kind),builder.build());true}catch(_:SecurityException){false}
    }
}
class ReconcileWorker(context:Context,params:WorkerParameters):Worker(context,params){override fun doWork():Result=try{NotificationBridge.reconcile(applicationContext);Result.success()}catch(_:Exception){Result.retry()}}
