package com.example.day_loop
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.util.concurrent.Executors
class FocusReceiver : BroadcastReceiver() {
    companion object { private val executor = Executors.newSingleThreadExecutor() }
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        executor.execute { try { FocusEngine.reconcile(context); DayLoopWidget.refreshAll(context) }
            catch (e: Exception) { android.util.Log.e("DayLoop", "Focus recovery failed", e) } finally { pending.finish() } }
    }
}
