package local.ipcam.ipcam

import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.wifi.WifiManager
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var discoveryLock: WifiManager.MulticastLock? = null
    private var discoveryUsers = 0

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "local.ipcam/desktop")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "isTV" -> result.success((getSystemService(Context.UI_MODE_SERVICE) as UiModeManager)
                            .currentModeType == Configuration.UI_MODE_TYPE_TELEVISION)
                        "captureDirectory" -> result.success(captures().absolutePath)
                        "setFullscreen" -> result.success(null) // Flutter controls system chrome.
                        "setKeepAwake" -> {
                            if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            result.success(null)
                        }
                        "beginDiscovery" -> {
                            if (discoveryUsers == 0) {
                                val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                                discoveryLock = wifi?.createMulticastLock("IPCam discovery")?.apply {
                                    setReferenceCounted(false)
                                    acquire()
                                }
                            }
                            discoveryUsers++
                            result.success(null)
                        }
                        "endDiscovery" -> {
                            discoveryUsers = (discoveryUsers - 1).coerceAtLeast(0)
                            if (discoveryUsers == 0) releaseDiscovery()
                            result.success(null)
                        }
                        "shareCapture" -> {
                            val file = File(call.arguments as String).canonicalFile
                            require(file.parentFile == captures().canonicalFile && file.isFile)
                            val uri = FileProvider.getUriForFile(this, "$packageName.captures", file)
                            val intent = Intent(Intent.ACTION_SEND).apply {
                                type = if (file.extension == "png") "image/png" else "video/x-matroska"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(intent, "Export capture"))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("platform", "This device could not complete the action.", null)
                }
            }
    }

    private fun captures() = File(noBackupFilesDir, "Captures").apply { mkdirs() }
    private fun releaseDiscovery() {
        discoveryLock?.let { if (it.isHeld) it.release() }
        discoveryLock = null
    }
    override fun onDestroy() {
        releaseDiscovery()
        super.onDestroy()
    }
}
