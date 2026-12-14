package com.sparkingasia.duebook

import androidx.activity.result.contract.ActivityResultContracts
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class PlayUpdates(activity: MainActivity, engine: FlutterEngine) : DefaultLifecycleObserver {
    private val manager = AppUpdateManagerFactory.create(activity)
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "rozbook/play")
    private var watching = false
    private val launcher = activity.registerForActivityResult(
        ActivityResultContracts.StartIntentSenderForResult()
    ) { refresh() }
    private val listener = InstallStateUpdatedListener { state ->
        when (state.installStatus()) {
            InstallStatus.DOWNLOADED -> channel.invokeMethod("state", "ready")
            InstallStatus.PENDING, InstallStatus.DOWNLOADING -> channel.invokeMethod("state", "busy")
            InstallStatus.FAILED, InstallStatus.CANCELED -> refresh()
        }
    }

    private fun status(info: AppUpdateInfo) = when {
        info.installStatus() == InstallStatus.DOWNLOADED -> "ready"
        info.installStatus() in listOf(InstallStatus.PENDING, InstallStatus.DOWNLOADING) -> "busy"
        info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE &&
            info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE) -> "available"
        else -> "none"
    }

    private fun refresh() {
        if (watching) manager.appUpdateInfo.addOnSuccessListener {
            if (watching) channel.invokeMethod("state", status(it))
        }
    }

    init {
        activity.lifecycle.addObserver(this)
        channel.setMethodCallHandler { call, reply ->
            when (call.method) {
                "check", "start" -> {
                    if (!watching) {
                        manager.registerListener(listener)
                        watching = true
                    }
                    manager.appUpdateInfo.addOnSuccessListener { info ->
                        val state = status(info)
                        if (call.method == "start" && state == "available") {
                            val started = runCatching {
                                manager.startUpdateFlowForResult(info, launcher,
                                    AppUpdateOptions.newBuilder(AppUpdateType.FLEXIBLE).build())
                            }.getOrDefault(false)
                            if (!started) reply.error("start", null, null) else reply.success("busy")
                        } else reply.success(state)
                    }.addOnFailureListener { reply.error("check", null, null) }
                }
                "complete" -> manager.completeUpdate()
                    .addOnSuccessListener { reply.success("busy") }
                    .addOnFailureListener { reply.error("complete", null, null) }
                else -> reply.notImplemented()
            }
        }
    }
    override fun onResume(owner: LifecycleOwner) = refresh()
    override fun onDestroy(owner: LifecycleOwner) {
        if (watching) manager.unregisterListener(listener)
        watching = false
        channel.setMethodCallHandler(null)
    }
}
