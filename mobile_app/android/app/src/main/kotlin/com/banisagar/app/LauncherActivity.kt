package com.banisagar.app

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Invisible first step behind every launcher icon. Android closes a task whose
 * starting icon gets disabled, so the app itself must run in a task started by
 * [HomeActivity], never by an icon.
 */
class LauncherActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Keep action, data and extras: notification taps also come through here.
        val next = Intent(intent).setClass(this, HomeActivity::class.java)
        // These two describe this screen; passed on, they would hide the app from recents.
        next.flags = next.flags and
            (Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS or Intent.FLAG_ACTIVITY_NO_HISTORY).inv() or
            Intent.FLAG_ACTIVITY_NEW_TASK
        startActivity(next)
        finish()
    }
}
