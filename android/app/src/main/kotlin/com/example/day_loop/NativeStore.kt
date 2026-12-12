package com.example.day_loop

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.content.ContentValues
import org.json.JSONObject
import org.json.JSONArray
import java.io.File
import java.time.LocalDate
import java.time.Instant
import java.util.UUID

/** Same SQLite file as Drift. JSON payloads and indexed columns always commit together. */
class NativeStore(context:Context):java.io.Closeable {
    companion object { fun path(context:Context)=File(context.applicationInfo.dataDir,"app_flutter/dayloop.sqlite") }
    // Open in WAL mode from the start. Opening in the default journal mode and
    // switching afterward can conflict with Drift's already-open WAL connection.
    val db=SQLiteDatabase.openDatabase(path(context).path,null,
        SQLiteDatabase.OPEN_READWRITE or SQLiteDatabase.ENABLE_WRITE_AHEAD_LOGGING)
    init {
        try {
            // This PRAGMA returns a row. execSQL() expects no result rows and
            // throws SQLiteException on Android before any alarm can be set.
            db.rawQuery("PRAGMA busy_timeout=10000", null).use { cursor ->
                check(cursor.moveToFirst() && cursor.getLong(0) == 10000L) {
                    "Could not configure reminder database lock timeout"
                }
            }
        } catch (error: Exception) {
            db.close()
            throw error
        }
    }
    override fun close(){db.close()}
    fun objects(table:String):List<JSONObject> {
        require(table in setOf("tasks","preferences","days","notification_records","recurrence","achievements"))
        return db.rawQuery("SELECT data FROM $table",null).use{c->buildList{while(c.moveToNext())add(JSONObject(c.getString(0)))}}
    }
    fun get(table:String,id:String):JSONObject? = db.rawQuery("SELECT data FROM $table WHERE id=?",arrayOf(id)).use{c->if(c.moveToFirst())JSONObject(c.getString(0))else null}
    fun put(table:String,id:String,data:JSONObject){db.insertWithOnConflict(table,null,ContentValues().apply{put("id",id);put("data",data.toString())},SQLiteDatabase.CONFLICT_REPLACE)}
    fun tasks(day:String)=db.rawQuery("SELECT data FROM tasks WHERE day=?",arrayOf(day)).use{c->buildList{while(c.moveToNext())add(JSONObject(c.getString(0)))}}
    fun saveTask(task:JSONObject){db.insertWithOnConflict("tasks",null,ContentValues().apply{put("id",task.getString("id"));put("day",task.getString("day"));put("status",task.getString("status"));if(task.isNull("occurrence"))putNull("occurrence")else put("occurrence",task.getString("occurrence"));put("data",task.toString())},SQLiteDatabase.CONFLICT_REPLACE)}
    fun history(task:JSONObject,action:String){db.insertOrThrow("history",null,ContentValues().apply{put("id",UUID.randomUUID().toString());put("task_id",task.getString("id"));put("at",Instant.now().toString());put("data",JSONObject().put("action",action).put("task",task).toString())})}
    fun log(event:String){put("notification_logs",UUID.randomUUID().toString(),JSONObject().put("at",Instant.now().toString()).put("event",event));db.execSQL("DELETE FROM notification_logs WHERE id NOT IN (SELECT id FROM notification_logs ORDER BY rowid DESC LIMIT 300)")}
    fun transaction(block:()->Unit){db.beginTransaction();try{block();db.setTransactionSuccessful()}finally{db.endTransaction()}}
    fun movePending(day:String,to:String){transaction{tasks(day).filter{it.optString("status")=="pending"}.forEach{old->
        val fresh=JSONObject(old.toString()).put("id",UUID.randomUUID().toString()).put("day",to).put("source",old.getString("id")).put("occurrence",JSONObject.NULL).put("recurrenceId",JSONObject.NULL).put("top",false).put("goalId",if(to.substring(0,10)==day.substring(0,10))old.opt("goalId") else JSONObject.NULL).put("created",Instant.now().toString()).put("updated",Instant.now().toString())
        if(!old.isNull("goalId")){val goal=get("weekly_goals",old.getString("goalId"));val date=LocalDate.parse(to);if(goal!=null){val start=LocalDate.parse(goal.getString("week"));if(!date.isBefore(start)&&!date.isAfter(start.plusDays(6)))fresh.put("goalId",old.getString("goalId"))}}
        old.put("status","rescheduled").put("movedTo",to).put("updated",Instant.now().toString());saveTask(old);history(old,"rescheduled");saveTask(fresh);history(fresh,"carried_forward")
    }}}
    fun maintain(settings:JSONObject){transaction{
        val today=LocalDate.now();val todayKey=today.toString()
        val day=get("days",todayKey)?:JSONObject();if(!day.has("active")){day.put("active",NotificationRuleEngine.active(settings,today));put("days",todayKey,day)}
        objects("recurrence").filter{!it.optBoolean("paused")}.forEach{template->
            val rule = template.getJSONObject("rule")
            val start = LocalDate.parse(template.getString("start"))
            val end = if (rule.isNull("end")) {
                today
            } else {
                LocalDate.parse(rule.getString("end"))
            }
            var date = if (template.isNull("resumeStart")) {
                start
            } else {
                LocalDate.parse(template.getString("resumeStart"))
            }
            if (!template.isNull("generatedThrough")) {
                val next = LocalDate.parse(template.getString("generatedThrough")).plusDays(1)
                if (next.isAfter(date)) {
                    date = next
                }
            }
            while(!date.isAfter(today)&&!date.isAfter(end)){
                val matches=when(rule.optString("kind")){"Weekly"->date.dayOfWeek==start.dayOfWeek;"Selected weekdays"->(rule.optJSONArray("weekdays")?:JSONArray()).let{arr->(0 until arr.length()).any{arr.optInt(it)==date.dayOfWeek.value}};"Monthly"->date.dayOfMonth==minOf(start.dayOfMonth,date.lengthOfMonth());"Custom"->java.time.temporal.ChronoUnit.DAYS.between(start,date)%rule.optInt("interval",1).coerceAtLeast(1)==0L;else->true}
                if(matches){val occurrence="${template.getString("id")}:$date";val exists=db.rawQuery("SELECT 1 FROM tasks WHERE occurrence=?",arrayOf(occurrence)).use{it.moveToFirst()};if(!exists){val task=JSONObject(template.getJSONObject("task").toString()).put("id",UUID.randomUUID().toString()).put("day",date.toString()).put("status","pending").put("completed",JSONObject.NULL).put("top",false).put("recurrenceId",template.getString("id")).put("occurrence",occurrence).put("created",Instant.now().toString()).put("updated",Instant.now().toString());task.put("source",JSONObject.NULL).put("goalId",JSONObject.NULL).put("inboxId",JSONObject.NULL)
                    val subtasks=task.optJSONArray("subtasks")?:JSONArray();for(i in 0 until subtasks.length())subtasks.getJSONObject(i).put("done",false)
                    val checklist=task.optJSONObject("checklist");val items=checklist?.optJSONArray("items")?:JSONArray();for(i in 0 until items.length())items.getJSONObject(i).put("done",false).put("available",true).put("archived",false)
                    saveTask(task);history(task,"generated")}}
                date=date.plusDays(1)
            }
            if(template.optString("generatedThrough")!=todayKey)put("recurrence",template.getString("id"),template.put("generatedThrough",todayKey))
        }
        if(settings.optBoolean("autoCarry")){val past=db.rawQuery("SELECT DISTINCT day FROM tasks WHERE day<? AND status='pending'",arrayOf(todayKey)).use{c->buildList{while(c.moveToNext())add(c.getString(0))}};past.forEach{movePending(it,todayKey)}}
    }}
}
