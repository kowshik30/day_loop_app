package com.example.day_loop

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.util.concurrent.Executors

class DayLoopWidget : AppWidgetProvider() {
    companion object {
        private val executor = Executors.newSingleThreadExecutor()
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, DayLoopWidget::class.java))
            if (ids.isEmpty()) return
            var tasks = emptyList<JSONObject>()
            var ready = false
            if (NativeStore.path(context).exists()) NativeStore(context).use { store ->
                ready = store.db.version >= 2
                if (ready) tasks = store.tasks(LocalDate.now().toString())
            }
            val top = tasks.filter { it.optBoolean("top") && !it.optBoolean("deleted") }.take(3)
            val completed = tasks.count { it.optString("status") == "completed" }
            for (id in ids) {
                val view = RemoteViews(context.packageName, R.layout.dayloop_widget)
                view.setTextViewText(R.id.widget_progress, if (ready) "$completed of ${tasks.size} completed" else "Open DayLoop to finish setup")
                view.setProgressBar(R.id.widget_bar, maxOf(1, tasks.size), completed, false)
                fun open(link: String, code: Int) = PendingIntent.getActivity(context, code,
                    Intent(context, MainActivity::class.java).putExtra("link", link).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                view.setOnClickPendingIntent(R.id.widget_header, open("today", id * 10))
                view.setOnClickPendingIntent(R.id.widget_add, open("capture", id * 10 + 1))
                val rowIds = listOf(R.id.widget_task1, R.id.widget_task2, R.id.widget_task3)
                for (index in rowIds.indices) {
                    val task = top.getOrNull(index)
                    view.setTextViewText(rowIds[index], if (task == null) if (index == 0) "Choose your Top 3 in DayLoop" else "" else "${if (task.optString("status") == "completed") "☑" else "☐"}  ${task.optString("title")}")
                    if (task != null) {
                        val desired = task.optString("status") != "completed"
                        val action = Intent(context, DayLoopWidget::class.java).setAction("dayloop.WIDGET_TASK")
                            .setData(android.net.Uri.parse("dayloop://widget/${task.getString("id")}/$desired"))
                            .putExtra("taskId", task.getString("id")).putExtra("complete", desired)
                        view.setOnClickPendingIntent(rowIds[index], PendingIntent.getBroadcast(context, 0, action,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
                    } else view.setOnClickPendingIntent(rowIds[index], open("today", id * 10 + 2 + index))
                }
                manager.updateAppWidget(id, view)
            }
        }
    }
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val pending = goAsync()
        executor.execute { try { refreshAll(context) } catch (e: Exception) { android.util.Log.e("DayLoop", "Widget update failed", e) } finally { pending.finish() } }
    }
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action != "dayloop.WIDGET_TASK") return
        val pending = goAsync()
        executor.execute { try {
            if (NativeStore.path(context).exists()) NativeStore(context).use { store ->
                if (store.db.version >= 2) store.transaction {
                    val task = store.get("tasks", intent.getStringExtra("taskId") ?: "")
                    val complete = intent.getBooleanExtra("complete", true)
                    val current = task?.optString("status")
                    if (task != null && task.optString("day") == LocalDate.now().toString() && !task.optBoolean("deleted") &&
                        (complete && current == "pending" || !complete && current == "completed")) {
                        task.put("status", if (complete) "completed" else "pending").put("completed", if (complete) Instant.now().toString() else JSONObject.NULL)
                            .put("updated", Instant.now().toString())
                        store.saveTask(task); store.history(task, if (complete) "completed" else "pending")
                        if (complete && !task.isNull("checklist")) store.put("checklist_snapshots", java.util.UUID.randomUUID().toString(),
                            JSONObject().put("day", task.getString("day")).put("taskId", task.getString("id")).put("task", task.getString("title")).put("list", task.getJSONObject("checklist")).put("at", Instant.now().toString()))
                    }
                }
            }
            refreshAll(context); NotificationScheduler.reconcile(context)
        } catch (e: Exception) { android.util.Log.e("DayLoop", "Widget action failed", e) }
        finally { pending.finish() } }
    }
}
