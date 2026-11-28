# Phase 9 — ESP32 Offline-Node (SoftAP)

When there is no cellular network, citizens can connect to this ESP32 Wi‑Fi hotspot and submit SOS locally. The node queues reports and flushes them when backhaul (USB serial / Wi‑Fi uplink / LoRa bridge) is available.

## Hardware

- ESP32 DevKit (Wi‑Fi SoftAP)
- Optional: LoRa module for Phase 10 node-to-node bridge

## SoftAP behaviour

| Setting | Value |
|---------|--------|
| SSID | `ResQGrid-SOS` |
| Password | `resqgrid123` (change for field use) |
| Captive portal | `http://192.168.4.1/` |
| SOS API | `POST http://192.168.4.1/sos` JSON |

## Flash (Arduino IDE)

1. Install ESP32 board support + libraries: `ArduinoJson`, `WebServer`
2. Open `ResQGrid_OfflineNode.ino`
3. Select board → ESP32 Dev Module → Upload

## Flash (PlatformIO)

```bash
cd esp32_offline_node
pio run -t upload
```

## Citizen phone flow

1. Connect Wi‑Fi to `ResQGrid-SOS`
2. Open captive portal or browser → fill SOS form
3. Or Citizen app can be pointed at `http://192.168.4.1` when SoftAP is detected (future enhancement)

## Phase 10 (LoRa) — optional

See `../lora_bridge/README.md`. LoRa carries compact SOS packets between Offline-Nodes when Wi‑Fi mesh is unavailable.
