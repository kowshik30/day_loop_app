package com.example.day_loop

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/** Main-process entry point. Native access to dayloop.sqlite happens remotely. */
object NotificationBridge {
    const val RECONCILE = 1
    const val FINISHED = 2

    fun reconcile(context: Context, clearDisplayed: Boolean = false) {
        request(context,"reconcile",Bundle().apply { putBoolean("clearDisplayed",clearDisplayed) })
    }

    fun request(context: Context, command: String, arguments: Bundle = Bundle()): String? {
        check(Looper.myLooper() != Looper.getMainLooper()) {
            "Reminder reconciliation must run off the main thread"
        }
        val appContext = context.applicationContext
        // WorkManager is initialized in the default app process, never :reminders.
        if (command == "reconcile") {
            val work = PeriodicWorkRequestBuilder<ReconcileWorker>(6, TimeUnit.HOURS).build()
            WorkManager.getInstance(appContext).enqueueUniquePeriodicWork(
                "dayloop-reconcile", ExistingPeriodicWorkPolicy.KEEP, work
            )
        }

        val finished = CountDownLatch(1)
        val failure = AtomicReference<String?>(null)
        val payload = AtomicReference<String?>(null)
        val reply = Messenger(object : Handler(Looper.getMainLooper()) {
            override fun handleMessage(message: Message) {
                if (message.what == FINISHED) {
                    failure.set(message.data.getString("error"))
                    payload.set(message.data.getString("payload"))
                    finished.countDown()
                } else {
                    super.handleMessage(message)
                }
            }
        })
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName, binder: IBinder) {
                try {
                    val request = Message.obtain(null, RECONCILE).apply {
                        replyTo = reply
                        data = Bundle(arguments).apply { putString("command",command) }
                    }
                    Messenger(binder).send(request)
                } catch (error: Exception) {
                    failure.set(error.message ?: "Could not contact the reminder service")
                    finished.countDown()
                }
            }
            override fun onServiceDisconnected(name: ComponentName) {
                failure.set("The reminder service disconnected")
                finished.countDown()
            }
            override fun onBindingDied(name: ComponentName) = onServiceDisconnected(name)
            override fun onNullBinding(name: ComponentName) = onServiceDisconnected(name)
        }
        val bound = appContext.bindService(
            Intent(appContext, NotificationDatabaseService::class.java),
            connection, Context.BIND_AUTO_CREATE
        )
        check(bound) { "Android could not bind the reminder service" }
        try {
            check(finished.await(45, TimeUnit.SECONDS)) { "Reminder reconciliation timed out" }
            failure.get()?.let { throw IllegalStateException(it) }
            return payload.get()
        } finally {
            appContext.unbindService(connection)
        }
    }
}
