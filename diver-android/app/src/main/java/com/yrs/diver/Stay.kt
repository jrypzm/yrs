// Diver. Keeps the app awake while something is on its way, though it is closed. Android has a job for just this: a transfer somebody asked for.
package com.yrs.diver

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder

object Stay {
    private var on = false; private var ctx: Context? = null; var job: Carry? = null; var params: JobParameters? = null; var old: Hold? = null
    fun on(c: Context) {
        if (on) return; on = true; ctx = c
        try {
            if (Build.VERSION.SDK_INT >= 34) c.getSystemService(JobScheduler::class.java).schedule(JobInfo.Builder(1, ComponentName(c, Carry::class.java)).setUserInitiated(true).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setEstimatedNetworkBytes(100L shl 20, 1L shl 20).build()).let { on = it == JobScheduler.RESULT_SUCCESS }
            else c.startForegroundService(Intent(c, Hold::class.java))
        } catch (e: Exception) { on = false; android.util.Log.w("diver", "can't stay: $e") }
    }
    fun off() {
        if (!on) return; on = false
        if (Build.VERSION.SDK_INT >= 34) { val j = job; val p = params; if (j != null && p != null) j.jobFinished(p, false) else ctx?.getSystemService(JobScheduler::class.java)?.cancel(1); job = null; params = null } else { old?.stopSelf(); old = null }
    }
    /** Android started it by itself, perhaps with the whole app. */
    fun began(j: Carry, p: JobParameters) { on = true; ctx = j.applicationContext; job = j; params = p }
    fun nothing() { on = false; job = null; params = null }
    val done get() = !on
    /** Android wants one while something runs behind; Diver never asks to show any, so none is seen. */
    fun note(c: Context): Notification {
        c.getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("d", "Downloads", NotificationManager.IMPORTANCE_MIN))
        return Notification.Builder(c, "d").setSmallIcon(R.drawable.down).setContentTitle("Downloading").setContentIntent(PendingIntent.getActivity(c, 0, Intent(c, Main::class.java), PendingIntent.FLAG_IMMUTABLE)).build()
    }
}
@android.annotation.TargetApi(34)
class Carry : JobService() {
    override fun onStartJob(p: JobParameters): Boolean {
        setNotification(p, 1, Stay.note(this), JOB_END_NOTIFICATION_POLICY_REMOVE); Stay.began(this, p); Jobs.open(this); Jobs.back()
        if (Jobs.going == 0) { Stay.nothing(); return false }
        return true
    }
    // the internet went, or Android needs the room: it calls again when it can go on
    override fun onStopJob(p: JobParameters): Boolean { Stay.job = null; Stay.params = null; return Jobs.going > 0 || Jobs.list.any { it.state == State.WRONG && it.web } }
}
class Hold : Service() {
    override fun onBind(i: Intent?): IBinder? = null
    override fun onStartCommand(i: Intent?, f: Int, n: Int): Int { startForeground(1, Stay.note(this)); Jobs.open(this); if (Stay.done || Jobs.going == 0) stopSelf() else Stay.old = this; return START_NOT_STICKY }
}
