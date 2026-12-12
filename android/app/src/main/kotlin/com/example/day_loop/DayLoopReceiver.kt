package com.example.day_loop
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.json.JSONObject
import java.time.LocalDate
import java.util.concurrent.Executors

class DayLoopReceiver:BroadcastReceiver(){
    companion object{private val executor=Executors.newSingleThreadExecutor()}
    override fun onReceive(context:Context,intent:Intent){val pending=goAsync();executor.execute{try{
        when(intent.action){
            "dayloop.ALARM"->NotificationScheduler.trigger(context,intent.getStringExtra("kind")?:"midnight")
            "dayloop.ACTION"->{if(NativeStore.path(context).exists())NativeStore(context).use{store->val day=LocalDate.now().toString();val s=store.get("preferences","settings")?:JSONObject();when(intent.getStringExtra("action")){
                "snooze"->{store.put("notification_records","snooze:$day",JSONObject().put("until",System.currentTimeMillis()+s.optInt("snooze",30).coerceAtLeast(1)*60000L));val kind=intent.getStringExtra("kind")?:"review";store.db.delete("notification_records","id=?",arrayOf("$day:$kind"));(context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager).cancelAll()}
                "skip"->{val record=store.get("days",day)?:JSONObject();store.put("days",day,record.put("skipped",true))}
                "move"->store.movePending(day,LocalDate.now().plusDays(1).toString())
            };store.log("Action ${intent.getStringExtra("action")}")};NotificationScheduler.reconcile(context)}
            else->{FocusEngine.reconcile(context);NotificationScheduler.reconcile(context)}
        }
        DayLoopWidget.refreshAll(context)
    }catch(e:Exception){android.util.Log.e("DayLoop","Background reconciliation failed",e);try{NotificationScheduler.recover(context)}catch(recovery:Exception){android.util.Log.e("DayLoop","Reminder recovery could not be scheduled",recovery)}}finally{pending.finish()}}}
}
