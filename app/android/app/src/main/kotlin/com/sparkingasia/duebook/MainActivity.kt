package com.sparkingasia.duebook

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required by local_auth for the biometric prompt.
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    // A tapped alert whose link the app has not taken yet.
    private var pendingLink: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Alerts go to this channel. Without it Android shows them quietly
        // in the list, with no sound and nothing on the screen.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val c = NotificationChannel(
                CHANNEL_ID, "Jobs", NotificationManager.IMPORTANCE_HIGH
            )
            c.enableVibration(true)
            getSystemService(NotificationManager::class.java).createNotificationChannel(c)
        }
        takeLink(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeLink(intent)
    }

    private fun takeLink(intent: Intent?) {
        val link = intent?.getStringExtra(EXTRA_LINK) ?: return
        intent.removeExtra(EXTRA_LINK)
        val c = channel
        if (c == null) {
            pendingLink = link
        } else {
            c.invokeMethod("open", link)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        VoiceInput(this, flutterEngine)
        PlayUpdates(this, flutterEngine)
        val c = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "duebook/alerts")
        channel = c
        c.setMethodCallHandler { call, result ->
            when (call.method) {
                "openSettings" -> {
                    val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName")
                        )
                    }
                    startActivity(intent)
                    result.success(null)
                }
                // An alert that arrived while the app is open: show it in the
                // phone's notification area like any other, not inside the app.
                "show" -> {
                    show(
                        call.argument<String>("title") ?: "",
                        call.argument<String>("body") ?: "",
                        call.argument<String>("link"),
                    )
                    result.success(null)
                }
                // The link of an alert tapped before the app was ready.
                "takeLink" -> {
                    result.success(pendingLink)
                    pendingLink = null
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun show(title: String, body: String, link: String?) {
        val id = (System.currentTimeMillis() and 0x7fffffff).toInt()
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if (link != null) open.putExtra(EXTRA_LINK, link)
        val tap = PendingIntent.getActivity(
            this, id, open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        val n = b.setSmallIcon(R.drawable.ic_notification)
            .setColor(getColor(R.color.notification_color))
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(tap)
            .build()
        getSystemService(NotificationManager::class.java).notify(id, n)
    }

    companion object {
        const val CHANNEL_ID = "duebook_jobs"
        const val EXTRA_LINK = "duebook_link"
    }
}
