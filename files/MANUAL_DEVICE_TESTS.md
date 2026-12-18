# ResQGrid Manual Device & Hardware Test Guide

> **Honesty / Verification Status:** The automated test suite covers backend logic, API contracts, CADERF reconciliation, Flutter widget tests, and dashboard builds. **Physical multi-phone Nearby Connections relay and ESP32 hardware flashing are UNTESTED on physical hardware in this workspace** and must be verified on real devices using the steps below.

---

## 1. Two-Phone Nearby Connections Relay Test

**Prerequisites:**
- Two Android devices (Android 10+ recommended), Bluetooth & Location enabled on both.
- Phone A: `ResQGrid` (Citizen App) installed, logged in as Citizen (`9000000001` / `password123`).
- Phone B: `ResQGrid Volunteer` installed, logged in as Volunteer (`9000000002` / `password123`).
- Government Dashboard open in a browser, logged in as Admin (`9000000007` / `password123`).

**Steps:**
1. Turn **OFF** Wi-Fi and Mobile Data on **Phone A** (Citizen). Keep Bluetooth & Location ON.
2. On **Phone B** (Volunteer), open the **Relay & ESP32** tab or confirm the top relay bar shows `Nearby Relay: Listening` (with Wi-Fi/Mobile Data either ON or OFF).
3. On **Phone A**, tap **Rescue** (or **One-Tap SOS**), enter `"Bridge collapsed near Ghatal, 12 trapped"`, verify GPS coordinates, and tap **Send SOS**.
4. **Expected on Phone A:** Status banner / snackbar reports `Relayed to nearby responder` (if Phone B is in range) OR `Saved offline — will retry automatically` (if Phone B is out of range, queued in **Pending Queue**).
5. If Phone B was also offline during step 3, turn **ON** internet on Phone B and tap **Flush Relay Queue** (or wait for auto-flush).
6. **Expected on Dashboard:** Within 5–15 seconds, a new incident appears on the map and incident list.
7. **Expected on Phone A (once reconnected):** Opening **My Reports** shows status `Delivered` / `Acknowledged`.

---

## 2. ESP32 Offline-Node Hardware Test (UNTESTED on real hardware)

**Prerequisites:**
- ESP32 DevKit v1 (or compatible ESP32 board) + USB cable.
- **Arduino IDE** (with `esp32` board package + `ArduinoJson` v6+ + built-in `LittleFS`, `WiFi`, `WebServer`, `DNSServer`), **OR PlatformIO** (`cd esp32_offline_node && pio run -t upload`).

**Steps:**
1. Open [ResQGrid_OfflineNode.ino](file:///C:/Users/bibek/Downloads/projects/nextgen2/esp32_offline_node/ResQGrid_OfflineNode.ino) in Arduino IDE, select **ESP32 Dev Module**, and upload.
2. Open Serial Monitor at `115200` baud. Verify:
   - `LittleFS mounted. Queued SOS: 0`
   - `SoftAP IP: 192.168.4.1`
   - `ResQGrid Offline-Node ready`
   - On-board `LED_BUILTIN` (GPIO 2) turns solid ON.
3. On any phone (with Mobile Data OFF), connect to Wi-Fi SSID **`ResQGrid-SOS`** (password: `resqgrid123`).
4. Captive portal should open automatically (or browse to `http://192.168.4.1/`).
5. Fill in Name, Phone, Need (`Medical`), Victims (`4`), tap **Use My Browser GPS** (or enter lat/lng), and tap **Send SOS to Node**.
6. **Expected:** On-board LED double-blinks; page shows `SOS saved to LittleFS flash (Queue: 1)`.
7. **Power-loss test:** Unplug ESP32 USB power, plug back in, and open `http://192.168.4.1/health`. Verify `"queued":1` persists from LittleFS.
8. **Volunteer Pickup:** On Phone B (`ResQGrid Volunteer`), connect to `ResQGrid-SOS` Wi-Fi, open **Relay & ESP32** tab, tap **Pull SOS from ESP32 Node (192.168.4.1)**, then reconnect Phone B to the internet and tap **Flush Relay Queue**.
