package dev.ezpod.pod

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Brings the pod up after boot or an update (needs "display over other apps", or ezpod as the Home app). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.startActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
