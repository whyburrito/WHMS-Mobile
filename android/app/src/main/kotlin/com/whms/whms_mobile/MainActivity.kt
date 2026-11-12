package com.whms.whms_mobile

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.wifi.ScanResult
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * MainActivity hosts the Flutter engine and registers a [MethodChannel]
 * for the Wi-Fi scanner platform interface.
 *
 * Channel name: `com.whms.whms_mobile/wifi`
 *
 * Supported methods:
 * - `getCurrentWifiInfo`          → returns {bssid, rssi, ssid} or null for connected AP
 * - `getNearbyWifiAccessPoints`   → returns List<{bssid, rssi, ssid, frequency}> for all visible APs
 * - `checkPermissions`            → returns Boolean
 * - `requestPermissions`          → triggers OS permission dialog, returns Boolean
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.whms.whms_mobile/wifi"
        private const val PERMISSION_REQUEST_CODE = 1001

        private val REQUIRED_PERMISSIONS = arrayOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
            Manifest.permission.ACCESS_WIFI_STATE,
            Manifest.permission.CHANGE_WIFI_STATE,
        )
    }

    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCurrentWifiInfo" -> handleGetCurrentWifiInfo(result)
                "getNearbyWifiAccessPoints" -> handleGetNearbyWifiAccessPoints(result)
                "checkPermissions" -> handleCheckPermissions(result)
                "requestPermissions" -> handleRequestPermissions(result)
                else -> result.notImplemented()
            }
        }
    }

    // -------------------------------------------------------------------------
    // getCurrentWifiInfo (Connected AP)
    // -------------------------------------------------------------------------

    private fun handleGetCurrentWifiInfo(result: MethodChannel.Result) {
        if (!hasRequiredPermissions()) {
            result.error(
                "PERMISSION_DENIED",
                "ACCESS_FINE_LOCATION and ACCESS_WIFI_STATE are required",
                null
            )
            return
        }

        val wifiManager =
            applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager

        if (wifiManager == null || !wifiManager.isWifiEnabled) {
            result.success(null)
            return
        }

        @Suppress("DEPRECATION")
        val wifiInfo: WifiInfo? = wifiManager.connectionInfo

        if (wifiInfo == null || wifiInfo.bssid == null || wifiInfo.bssid == "02:00:00:00:00:00") {
            result.success(null)
            return
        }

        val response = HashMap<String, Any>()
        response["bssid"] = wifiInfo.bssid
        response["rssi"] = wifiInfo.rssi
        response["linkSpeedMbps"] = wifiInfo.linkSpeed

        @Suppress("DEPRECATION")
        val ssid = wifiInfo.ssid?.removeSurrounding("\"") ?: "<hidden>"
        response["ssid"] = ssid

        result.success(response)
    }

    // -------------------------------------------------------------------------
    // getNearbyWifiAccessPoints (All Visible APs per SRS §3.1.1)
    // -------------------------------------------------------------------------

    private fun handleGetNearbyWifiAccessPoints(result: MethodChannel.Result) {
        if (!hasRequiredPermissions()) {
            result.error(
                "PERMISSION_DENIED",
                "Location and Wi-Fi permissions are required to scan nearby access points",
                null
            )
            return
        }

        val wifiManager =
            applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager

        if (wifiManager == null || !wifiManager.isWifiEnabled) {
            result.success(emptyList<Map<String, Any>>())
            return
        }

        try {
            // Trigger an active scan where permitted by OS
            @Suppress("DEPRECATION")
            wifiManager.startScan()
        } catch (e: Exception) {
            // Android 9+ throttles startScan (4 times per 2 mins in foreground); continue to use scanResults
        }

        val accessPointsList = mutableListOf<Map<String, Any>>()
        val seenBssids = HashSet<String>()

        @Suppress("DEPRECATION")
        val scanResults: List<ScanResult>? = wifiManager.scanResults

        if (!scanResults.isNullOrEmpty()) {
            for (scan in scanResults) {
                val bssid = scan.BSSID ?: continue
                if (bssid == "02:00:00:00:00:00" || bssid.isBlank()) continue

                val item = HashMap<String, Any>()
                item["bssid"] = bssid
                item["rssi"] = scan.level
                item["ssid"] = scan.SSID?.removeSurrounding("\"") ?: "<hidden>"
                item["frequency"] = scan.frequency

                seenBssids.add(bssid)
                accessPointsList.add(item)
            }
        }

        // Also ensure currently connected AP is included if not present in scanResults
        @Suppress("DEPRECATION")
        val connectedInfo = wifiManager.connectionInfo
        if (connectedInfo != null && connectedInfo.bssid != null) {
            val connectedBssid = connectedInfo.bssid
            if (connectedBssid != "02:00:00:00:00:00" && !seenBssids.contains(connectedBssid)) {
                val item = HashMap<String, Any>()
                item["bssid"] = connectedBssid
                item["rssi"] = connectedInfo.rssi
                @Suppress("DEPRECATION")
                item["ssid"] = connectedInfo.ssid?.removeSurrounding("\"") ?: "<hidden>"
                item["frequency"] = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) connectedInfo.frequency else 0
                accessPointsList.add(item)
            }
        }

        result.success(accessPointsList)
    }

    // -------------------------------------------------------------------------
    // Permission helpers
    // -------------------------------------------------------------------------

    private fun handleCheckPermissions(result: MethodChannel.Result) {
        result.success(hasRequiredPermissions())
    }

    private fun handleRequestPermissions(result: MethodChannel.Result) {
        if (hasRequiredPermissions()) {
            result.success(true)
            return
        }

        pendingPermissionResult = result

        ActivityCompat.requestPermissions(
            this,
            REQUIRED_PERMISSIONS,
            PERMISSION_REQUEST_CODE
        )
    }

    private fun hasRequiredPermissions(): Boolean {
        return REQUIRED_PERMISSIONS.all { perm ->
            ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode == PERMISSION_REQUEST_CODE) {
            val allGranted = grantResults.isNotEmpty() &&
                    grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermissionResult?.success(allGranted)
            pendingPermissionResult = null
        }
    }
}
