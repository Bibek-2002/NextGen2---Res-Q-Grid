package com.example.resqgrid_citizen_app

import android.content.Context
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        registerLoraWifiSuggestions()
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
        } catch (_: Exception) {
            // Best-effort OS Wi-Fi suggestion
        }
    }
}
