package com.example.resqgrid_citizen_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.os.Bundle
import android.os.PatternMatcher
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "org.resqgrid/lora_wifi"
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var requestInFlight = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        registerLoraWifiSuggestions()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "connectLoraIfInRange" -> {
                    val started = connectLoraIfInRange()
                    result.success(started)
                }
                "unbindLora" -> {
                    unbindLoraNetwork()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun registerLoraWifiSuggestions() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        try {
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            val suggestions = listOf("ResQGrid-A", "ResQGrid-B").map { ssid ->
                WifiNetworkSuggestion.Builder()
                    .setSsid(ssid)
                    .setWpa2Passphrase("resqgrid123")
                    .setIsAppInteractionRequired(false)
                    .build()
            }
            wifiManager.addNetworkSuggestions(suggestions)
        } catch (_: Exception) {}
    }

    @Suppress("DEPRECATION")
    private fun isLoraSsidInRange(): Boolean {
        return try {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION)
                != PackageManager.PERMISSION_GRANTED
            ) return false
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            wifiManager.startScan()
            wifiManager.scanResults.any { r ->
                r.SSID == "ResQGrid-A" || r.SSID == "ResQGrid-B"
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun connectLoraIfInRange(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        if (requestInFlight || networkCallback != null) return false
        if (!isLoraSsidInRange()) return false

        return try {
            requestInFlight = true
            val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val specifier = WifiNetworkSpecifier.Builder()
                .setSsidPattern(PatternMatcher("ResQGrid-", PatternMatcher.PATTERN_PREFIX))
                .setWpa2Passphrase("resqgrid123")
                .build()
            val req = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .setNetworkSpecifier(specifier)
                .build()

            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    requestInFlight = false
                    cm.bindProcessToNetwork(network)
                }

                override fun onUnavailable() {
                    requestInFlight = false
                    networkCallback = null
                }

                override fun onLost(network: Network) {
                    requestInFlight = false
                    cm.bindProcessToNetwork(null)
                    networkCallback = null
                }
            }
            networkCallback = cb
            cm.requestNetwork(req, cb)
            true
        } catch (_: Exception) {
            requestInFlight = false
            false
        }
    }

    private fun unbindLoraNetwork() {
        try {
            val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            cm.bindProcessToNetwork(null)
            networkCallback?.let { cm.unregisterNetworkCallback(it) }
        } catch (_: Exception) {
        } finally {
            networkCallback = null
            requestInFlight = false
        }
    }
}
