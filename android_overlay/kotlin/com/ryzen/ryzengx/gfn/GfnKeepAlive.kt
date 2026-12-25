package com.ryzen.ryzengx.gfn

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context

/** Renova o login da NVIDIA de tempos em tempos, mesmo com o app fechado, para ele não vencer. */
class GfnKeepAlive : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
            try { GfnAuth.get(this).keepAlive() } catch (_: Throwable) { /* tenta na próxima vez */ }
            jobFinished(params, false)
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean = false

    companion object {
        private const val ID = 4101

        fun schedule(ctx: Context) {
            val js = ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            if (js.getPendingJob(ID) != null) return
            js.schedule(
                JobInfo.Builder(ID, ComponentName(ctx, GfnKeepAlive::class.java))
                    .setPeriodic(6L * 60 * 60 * 1000)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true) // continua valendo depois de reiniciar o aparelho
                    .build(),
            )
        }
    }
}
