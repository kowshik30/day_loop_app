package com.example.day_loop

import android.app.Service
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.RemoteException
import java.util.concurrent.Executors

/** Short-lived bound service; no foreground service or continuously running work. */
class NotificationDatabaseService : Service() {
    private val executor = Executors.newSingleThreadExecutor()
    private val messenger = Messenger(object : Handler(Looper.getMainLooper()) {
        override fun handleMessage(message: Message) {
            if (message.what != NotificationBridge.RECONCILE) {
                super.handleMessage(message)
                return
            }
            val reply = message.replyTo ?: return
            val clearDisplayed = message.data.getBoolean("clearDisplayed")
            val command = message.data.getString("command") ?: "reconcile"
            val args = Bundle(message.data)
            executor.execute {
                val result = Message.obtain(null, NotificationBridge.FINISHED)
                try {
                    if(command=="focus") {
                        val payload=FocusEngine.command(applicationContext,args)
                        result.data=Bundle().apply { putString("payload",payload) }
                    }
                    FocusEngine.reconcile(applicationContext)
                    NotificationScheduler.reconcile(applicationContext, clearDisplayed)
                    DayLoopWidget.refreshAll(applicationContext)
                } catch (error: Exception) {
                    android.util.Log.e("DayLoop", "Reminder database reconciliation failed", error)
                    try {
                        NotificationScheduler.recover(applicationContext)
                    } catch (recoveryError: Exception) {
                        android.util.Log.e("DayLoop", "Could not schedule reminder recovery", recoveryError)
                    }
                    result.data = Bundle().apply {
                        putString("error", error.message ?: error.javaClass.simpleName)
                    }
                }
                try {
                    reply.send(result)
                } catch (_: RemoteException) {
                    // The caller exited; committed database changes remain valid.
                }
            }
        }
    })

    override fun onBind(intent: Intent): IBinder = messenger.binder

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}
