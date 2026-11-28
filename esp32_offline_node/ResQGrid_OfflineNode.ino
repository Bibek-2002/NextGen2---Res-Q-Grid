/*
 * ResQGrid ESP32 Offline-Node — SoftAP + LittleFS persistent SOS queue
 * SSID: ResQGrid-SOS  |  Pass: resqgrid123  |  Portal: http://192.168.4.1/
 *
 * NOTE: Not yet compiled/flashed on physical ESP32 hardware in this repo;
 *       see files/MANUAL_DEVICE_TESTS.md for flashing and field-test steps.
 */

#include <WiFi.h>
#include <WebServer.h>
#include <DNSServer.h>
#include <LittleFS.h>
#include <ArduinoJson.h>

#ifndef LED_BUILTIN
#define LED_BUILTIN 2
#endif

const char* AP_SSID = "ResQGrid-SOS";
const char* AP_PASS = "resqgrid123";
const char* QUEUE_FILE = "/sos_queue.jsonl";
static const int MAX_QUEUE = 100;

DNSServer dnsServer;
WebServer server(80);

void blinkLed(int times, int delayMs = 90) {
  for (int i = 0; i < times; i++) {
    digitalWrite(LED_BUILTIN, LOW);
    delay(delayMs);
    digitalWrite(LED_BUILTIN, HIGH);
    delay(delayMs);
  }
}

int countQueue() {
  if (!LittleFS.exists(QUEUE_FILE)) return 0;
  File f = LittleFS.open(QUEUE_FILE, FILE_READ);
  if (!f) return 0;
  int count = 0;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (line.length() > 0) count++;
  }
  f.close();
  return count;
}

bool hasClientId(const String& clientId) {
  if (clientId.length() == 0 || !LittleFS.exists(QUEUE_FILE)) return false;
  File f = LittleFS.open(QUEUE_FILE, FILE_READ);
  if (!f) return false;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    if (line.indexOf("\"clientId\":\"" + clientId + "\"") >= 0) {
      f.close();
      return true;
    }
  }
  f.close();
  return false;
}

void trimQueueIfFull() {
  int total = countQueue();
  if (total < MAX_QUEUE) return;
  File f = LittleFS.open(QUEUE_FILE, FILE_READ);
  if (!f) return;
  String kept = "";
  int idx = 0;
  int skip = total - MAX_QUEUE + 1;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (line.length() == 0) continue;
    if (idx >= skip) kept += line + "\n";
    idx++;
  }
  f.close();
  File out = LittleFS.open(QUEUE_FILE, FILE_WRITE);
  if (out) {
    out.print(kept);
    out.close();
  }
}

bool appendSosLine(const String& jsonLine) {
  trimQueueIfFull();
  File f = LittleFS.open(QUEUE_FILE, FILE_APPEND);
  if (!f) return false;
  f.println(jsonLine);
  f.close();
  return true;
}

const char* PORTAL_HTML = R"HTML(
<!DOCTYPE html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ResQGrid Offline SOS</title>
<style>
body{font-family:system-ui,sans-serif;margin:20px;background:#0f172a;color:#f8fafc;max-width:520px}
label{display:block;margin-top:10px;font-size:14px;color:#cbd5e1}
input,select,textarea,button{width:100%;margin:6px 0;padding:11px;font-size:15px;box-sizing:border-box;border-radius:8px;border:1px solid #334155;background:#1e293b;color:#f8fafc}
button{background:#dc2626;color:#fff;border:0;font-weight:600;cursor:pointer;margin-top:12px}
button.sec{background:#0284c7}
.row{display:flex;gap:8px}
.row>div{flex:1}
#msg{margin-top:12px;padding:10px;border-radius:8px;background:#1e293b;display:none}
</style></head><body>
<h2>ResQGrid Offline SOS Node</h2>
<p style="color:#94a3b8;font-size:13px">No internet needed. Saved to flash memory until a Volunteer picks it up.</p>
<form id="f">
<label>Your Name</label>
<input name="reporterName" placeholder="Optional name">
<label>Phone Number</label>
<input name="reporterPhone" type="tel" placeholder="10-digit phone">
<label>Need Type</label>
<select name="evidenceType">
<option>Rescue</option><option>Medical</option><option>Water</option>
<option>Food</option><option>Medicine</option>
</select>
<label>Estimated Victims</label>
<input name="victimCount" type="number" min="1" value="1">
<label>Description</label>
<textarea name="description" rows="3" required placeholder="Describe situation & landmarks"></textarea>
<button type="button" class="sec" onclick="getGps()">Use My Browser GPS</button>
<div class="row">
  <div><label>Latitude</label><input id="lat" name="lat" type="number" step="any" placeholder="22.98"></div>
  <div><label>Longitude</label><input id="lng" name="lng" type="number" step="any" placeholder="87.85"></div>
</div>
<button type="submit">Send SOS to Node</button>
</form>
<div id="msg"></div>
<script>
function showMsg(t){const m=document.getElementById('msg');m.style.display='block';m.textContent=t;}
function getGps(){
  if(!navigator.geolocation){showMsg('GPS not supported in browser');return;}
  navigator.geolocation.getCurrentPosition(
    p=>{document.getElementById('lat').value=p.coords.latitude.toFixed(6);document.getElementById('lng').value=p.coords.longitude.toFixed(6);showMsg('GPS captured');},
    ()=>{showMsg('GPS unavailable — enter coordinates or leave blank');},
    {timeout:6000}
  );
}
document.getElementById('f').onsubmit=async(e)=>{
  e.preventDefault();
  const fd=new FormData(e.target);
  const cid='esp-'+Date.now()+'-'+Math.random().toString(36).slice(2,7);
  const body={
    clientId:cid,
    reporterName:fd.get('reporterName')||'',
    reporterPhone:fd.get('reporterPhone')||'',
    evidenceType:fd.get('evidenceType'),
    victimCount:parseInt(fd.get('victimCount'),10)||1,
    description:fd.get('description'),
    location:{lat:parseFloat(fd.get('lat'))||0,lng:parseFloat(fd.get('lng'))||0}
  };
  const r=await fetch('/sos',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
  const j=await r.json();
  showMsg((j.message||'Saved')+' (Queue: '+(j.queued??'?')+')');
  e.target.reset();
};
</script>
</body></html>
)HTML";

void handleRoot() {
  server.send(200, "text/html", PORTAL_HTML);
}

void handleSos() {
  if (server.method() != HTTP_POST) {
    server.send(405, "application/json", "{\"message\":\"POST only\"}");
    return;
  }
  String body = server.arg("plain");
  StaticJsonDocument<768> doc;
  DeserializationError err = deserializeJson(doc, body);
  if (err) {
    server.send(400, "application/json", "{\"message\":\"Invalid JSON\"}");
    return;
  }

  String clientId = doc["clientId"] | "";
  if (clientId.length() == 0) {
    clientId = "esp-" + String(millis()) + "-" + String(random(1000, 9999));
    doc["clientId"] = clientId;
  }
  if (hasClientId(clientId)) {
    server.send(200, "application/json",
                "{\"message\":\"Duplicate SOS ignored\",\"duplicate\":true,\"queued\":" + String(countQueue()) + "}");
    return;
  }

  doc["queuedAtMs"] = millis();
  doc["source"] = "esp32-node";
  String stored;
  serializeJson(doc, stored);

  if (!appendSosLine(stored)) {
    server.send(500, "application/json", "{\"message\":\"Failed to write to LittleFS\"}");
    return;
  }
  blinkLed(2, 80);
  server.send(201, "application/json",
              "{\"message\":\"SOS saved to LittleFS flash\",\"clientId\":\"" + clientId + "\",\"queued\":" + String(countQueue()) + "}");
}

void handleQueue() {
  String out = "[";
  if (LittleFS.exists(QUEUE_FILE)) {
    File f = LittleFS.open(QUEUE_FILE, FILE_READ);
    bool first = true;
    while (f && f.available()) {
      String line = f.readStringUntil('\n');
      line.trim();
      if (line.length() == 0) continue;
      if (!first) out += ",";
      out += line;
      first = false;
    }
    if (f) f.close();
  }
  out += "]";
  server.send(200, "application/json", out);
}

void handleClearQueue() {
  if (LittleFS.exists(QUEUE_FILE)) {
    LittleFS.remove(QUEUE_FILE);
  }
  blinkLed(3, 60);
  server.send(200, "application/json", "{\"message\":\"Queue cleared\",\"queued\":0}");
}

void handleHealth() {
  server.send(200, "application/json",
              "{\"node\":\"ResQGrid-Offline\",\"storage\":\"LittleFS\",\"queued\":" + String(countQueue()) + "}");
}

void handleCaptive() {
  server.sendHeader("Location", String("http://") + WiFi.softAPIP().toString() + "/", true);
  server.send(302, "text/plain", "");
}

void setup() {
  pinMode(LED_BUILTIN, OUTPUT);
  digitalWrite(LED_BUILTIN, LOW);
  Serial.begin(115200);

  if (!LittleFS.begin(true)) {
    Serial.println("LittleFS mount failed!");
  } else {
    Serial.printf("LittleFS mounted. Queued SOS: %d\n", countQueue());
  }

  WiFi.mode(WIFI_AP);
  WiFi.softAP(AP_SSID, AP_PASS);
  delay(200);
  IPAddress ip = WiFi.softAPIP();
  Serial.print("SoftAP IP: ");
  Serial.println(ip);

  dnsServer.start(53, "*", ip);

  server.on("/", handleRoot);
  server.on("/sos", HTTP_POST, handleSos);
  server.on("/queue", HTTP_GET, handleQueue);
  server.on("/queue", HTTP_DELETE, handleClearQueue);
  server.on("/health", HTTP_GET, handleHealth);
  server.onNotFound(handleCaptive);
  server.begin();

  digitalWrite(LED_BUILTIN, HIGH); // Solid LED = AP & Portal ready
  Serial.println("ResQGrid Offline-Node ready");
}

void loop() {
  dnsServer.processNextRequest();
  server.handleClient();
}
