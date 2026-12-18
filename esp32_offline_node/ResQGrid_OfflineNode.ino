// ResQGrid - Offline SOS Node (Wi-Fi web page + App Auto-Sync API + LoRa)
// Same code goes on Node A and Node B.
// Only change NODE_NAME below: "A" on Node A, "B" on Node B.

#include <WiFi.h>
#include <WebServer.h>
#include <SPI.h>
#include <LoRa.h>
#include <ArduinoJson.h>

#define NODE_NAME "A"      // <-- Change to "B" on Node B

#define SS_PIN 5
#define RST_PIN 14
#define DIO0_PIN 26
#define LED_PIN 2

const char* AP_SSID = "ResQGrid-" NODE_NAME;
const char* AP_PASS = "resqgrid123";

WebServer server(80);

const int MAX_INBOX = 12;
String inbox[MAX_INBOX];        // Web UI lines: "type|from|text|rssi"
String appInboxJson[MAX_INBOX]; // Full JSON items for ResQGrid Flutter App (/api/inbox)
int recvCount = 0;
int appRecvCount = 0;
int msgId = 0;
int lastAck = 0;

const char PAGE[] PROGMEM = R"rawliteral(
<!DOCTYPE html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ResQGrid</title>
<style>
body{font-family:sans-serif;margin:0;padding:16px;background:#f4f6f8;color:#111}
h2{margin:0 0 4px}
.sub{color:#555;font-size:14px;margin-bottom:14px}
#sos{width:100%;padding:30px;font-size:34px;font-weight:bold;color:#fff;background:#d32f2f;border:0;border-radius:16px}
#sos:active{background:#9a0007}
input{width:100%;box-sizing:border-box;padding:12px;font-size:16px;margin-top:14px;border:1px solid #bbb;border-radius:8px}
#send{width:100%;padding:12px;font-size:16px;margin-top:8px;background:#1565c0;color:#fff;border:0;border-radius:8px}
#st{margin:12px 0;font-weight:bold;min-height:20px}
.m{background:#fff;border-radius:8px;padding:10px;margin-bottom:8px;border-left:5px solid #1565c0}
.m.sos{border-left-color:#d32f2f;background:#ffebee;font-weight:bold}
</style></head><body>
<h2>ResQGrid</h2>
<div class="sub">Node <b id="nn"></b> &middot; Offline emergency network</div>
<button id="sos" onclick="sendSOS()">SOS</button>
<input id="txt" maxlength="100" placeholder="Chhota message likhein...">
<button id="send" onclick="sendMsg()">Message bhejein</button>
<div id="st"></div>
<h3>Aaye hue messages</h3>
<div id="inbox">Abhi koi message nahi</div>
<script>
let lastSent=0, seen=0;
document.getElementById('nn').textContent=location.hostname=='192.168.4.1'?'(local)':'';
function send(type,text){
  fetch('/send?t='+type+'&m='+encodeURIComponent(text)).then(r=>r.text()).then(id=>{
    lastSent=parseInt(id);
    document.getElementById('st').textContent='Bheja gaya, confirmation ka intezaar...';
  });
}
function sendSOS(){send('SOS','SOS! Madad chahiye');}
function sendMsg(){
  const t=document.getElementById('txt');
  if(!t.value.trim())return;
  send('MSG',t.value.trim()); t.value='';
}
function poll(){
  fetch('/inbox').then(r=>r.text()).then(t=>{
    const lines=t.split('\n'); const n=parseInt(lines[0]);
    const box=document.getElementById('inbox'); box.innerHTML='';
    if(n==0){box.textContent='Abhi koi message nahi';}
    for(let i=1;i<lines.length;i++){
      if(!lines[i])continue;
      const p=lines[i].split('|');
      const d=document.createElement('div');
      d.className='m'+(p[0]=='SOS'?' sos':'');
      d.textContent=(p[0]=='SOS'?'SOS | ':'')+'Node '+p[1]+': '+p[2]+'  ('+p[3]+' dBm)';
      box.appendChild(d);
    }
    if(n>seen){ if(navigator.vibrate)navigator.vibrate(300); seen=n; }
  }).catch(()=>{});
  fetch('/status').then(r=>r.text()).then(s=>{
    if(lastSent>0 && parseInt(s)>=lastSent){
      document.getElementById('st').textContent='Delivered: doosre node ne receive kar liya';
    }
  }).catch(()=>{});
}
setInterval(poll,2000); poll();
</script></body></html>
)rawliteral";

void blinkLed(int n) {
  for (int i = 0; i < n; i++) {
    digitalWrite(LED_PIN, HIGH); delay(80);
    digitalWrite(LED_PIN, LOW);  delay(80);
  }
}

void handleRoot() { server.send_P(200, "text/html", PAGE); }

void handleHealth() {
  server.send(200, "application/json",
              "{\"node\":\"ResQGrid-" NODE_NAME "\",\"lora\":true,\"received\":" + String(appRecvCount) + "}");
}

void handleSend() {
  String t = server.arg("t");
  String m = server.arg("m");
  if (t != "SOS") t = "MSG";
  m.replace("|", " "); m.replace("\n", " "); m.replace("\r", " ");
  if (m.length() > 100) m = m.substring(0, 100);
  if (m.length() == 0) { server.send(400, "text/plain", "0"); return; }

  msgId++;
  String pkt = "M|" NODE_NAME "|" + String(msgId) + "|" + t + "|" + m;
  LoRa.beginPacket();
  LoRa.print(pkt);
  LoRa.endPacket();
  LoRa.receive();
  Serial.println("SENT: " + pkt);
  blinkLed(1);
  server.send(200, "text/plain", String(msgId));
}

// JSON endpoint used automatically by ResQGrid Citizen & Volunteer Flutter apps
void handleApiSos() {
  JsonDocument doc;
  if (deserializeJson(doc, server.arg("plain"))) {
    server.send(400, "application/json", "{\"message\":\"Invalid JSON\"}");
    return;
  }
  String cid = doc["clientId"] | "";
  if (cid.length() == 0) cid = "lora-" + String(millis());
  String etype = doc["evidenceType"] | "Rescue";
  int victims = doc["victimCount"] | 1;
  double lat = doc["lat"] | 0.0;
  double lng = doc["lng"] | 0.0;
  String desc = doc["description"] | "SOS";
  desc.replace("|", " "); desc.replace("\n", " "); desc.replace("\r", " ");
  if (desc.length() > 80) desc = desc.substring(0, 80);

  msgId++;
  // Packet format: J|from|msgId|clientId|type|victims|lat|lng|desc
  String pkt = "J|" NODE_NAME "|" + String(msgId) + "|" + cid + "|" + etype + "|" +
               String(victims) + "|" + String(lat, 5) + "|" + String(lng, 5) + "|" + desc;

  LoRa.beginPacket();
  LoRa.print(pkt);
  LoRa.endPacket();
  LoRa.receive();
  Serial.println("APP->LORA SENT: " + pkt);
  blinkLed(2);
  server.send(201, "application/json", "{\"ok\":true,\"node\":\"ResQGrid-" NODE_NAME "\"}");
}

void handleApiInbox() {
  String out = "[";
  int n = min(appRecvCount, MAX_INBOX);
  for (int i = 0; i < n; i++) {
    int idx = (appRecvCount - 1 - i) % MAX_INBOX;
    if (i > 0) out += ",";
    out += appInboxJson[idx];
  }
  out += "]";
  server.send(200, "application/json", out);
}

void handleInbox() {
  String out = String(recvCount) + "\n";
  int n = min(recvCount, MAX_INBOX);
  for (int i = 0; i < n; i++) {
    int idx = (recvCount - 1 - i) % MAX_INBOX;
    out += inbox[idx] + "\n";
  }
  server.send(200, "text/plain", out);
}

void handleStatus() { server.send(200, "text/plain", String(lastAck)); }

void handlePacket(String in, int rssi) {
  if (in.startsWith("M|")) {
    int p1 = in.indexOf('|', 2);
    int p2 = in.indexOf('|', p1 + 1);
    int p3 = in.indexOf('|', p2 + 1);
    if (p1 < 0 || p2 < 0 || p3 < 0) return;
    String from = in.substring(2, p1);
    String id   = in.substring(p1 + 1, p2);
    String type = in.substring(p2 + 1, p3);
    String text = in.substring(p3 + 1);
    if (from == NODE_NAME) return;

    inbox[recvCount % MAX_INBOX] = type + "|" + from + "|" + text + "|" + String(rssi);
    recvCount++;
    Serial.println(">>> RECEIVED: " + in + "  RSSI=" + String(rssi));

    delay(200);
    LoRa.beginPacket();
    LoRa.print("A|" NODE_NAME "|" + id);
    LoRa.endPacket();
    LoRa.receive();
    blinkLed(3);
  } else if (in.startsWith("J|")) {
    // J|from|msgId|clientId|type|victims|lat|lng|desc
    String parts[9];
    int idx = 0, start = 0;
    while (idx < 8) {
      int pos = in.indexOf('|', start);
      if (pos < 0) break;
      parts[idx++] = in.substring(start, pos);
      start = pos + 1;
    }
    parts[idx] = in.substring(start);
    if (idx < 8 || parts[1] == NODE_NAME) return;

    String from = parts[1];
    String id   = parts[2];
    String cid  = parts[3];
    String etype = parts[4];
    int victims = parts[5].toInt();
    double lat  = parts[6].toDouble();
    double lng  = parts[7].toDouble();
    String desc = parts[8];

    inbox[recvCount % MAX_INBOX] = "SOS|" + from + "|" + etype + ": " + desc + "|" + String(rssi);
    recvCount++;

    JsonDocument item;
    item["clientId"] = cid;
    item["evidenceType"] = etype;
    item["victimCount"] = victims;
    item["lat"] = lat;
    item["lng"] = lng;
    item["description"] = desc;
    String jsonStr;
    serializeJson(item, jsonStr);
    appInboxJson[appRecvCount % MAX_INBOX] = jsonStr;
    appRecvCount++;

    Serial.println(">>> APP LORA RECEIVED: " + jsonStr + " RSSI=" + String(rssi));
    delay(200);
    LoRa.beginPacket();
    LoRa.print("A|" NODE_NAME "|" + id);
    LoRa.endPacket();
    LoRa.receive();
    blinkLed(3);
  } else if (in.startsWith("A|")) {
    int p1 = in.indexOf('|', 2);
    if (p1 < 0) return;
    String from = in.substring(2, p1);
    if (from == NODE_NAME) return;
    lastAck = in.substring(p1 + 1).toInt();
    Serial.println(">>> ACK received for #" + String(lastAck));
  }
}

void setup() {
  Serial.begin(115200);
  pinMode(LED_PIN, OUTPUT);
  delay(1000);

  SPI.begin(18, 19, 23, SS_PIN);
  LoRa.setPins(SS_PIN, RST_PIN, DIO0_PIN);
  if (!LoRa.begin(433E6)) {
    Serial.println("LoRa init FAILED - wiring check karein");
    while (1) { delay(500); }
  }
  LoRa.setSpreadingFactor(7);
  LoRa.setSignalBandwidth(125E3);
  LoRa.setCodingRate4(5);
  LoRa.setSyncWord(0x12);
  LoRa.setPreambleLength(8);
  LoRa.setTxPower(17);
  LoRa.enableCrc();
  LoRa.receive();

  WiFi.mode(WIFI_AP);
  WiFi.softAP(AP_SSID, AP_PASS);

  server.on("/", handleRoot);
  server.on("/health", HTTP_GET, handleHealth);
  server.on("/send", handleSend);
  server.on("/inbox", handleInbox);
  server.on("/status", handleStatus);
  server.on("/api/sos", HTTP_POST, handleApiSos);
  server.on("/api/inbox", HTTP_GET, handleApiInbox);
  server.begin();

  Serial.println("NODE " NODE_NAME " READY");
  Serial.print("Wi-Fi: "); Serial.println(AP_SSID);
  Serial.print("Password: "); Serial.println(AP_PASS);
  Serial.print("Page: http://"); Serial.println(WiFi.softAPIP());
}

void loop() {
  server.handleClient();

  int size = LoRa.parsePacket();
  if (size) {
    String in = "";
    while (LoRa.available()) in += (char)LoRa.read();
    handlePacket(in, LoRa.packetRssi());
  }
}
