// ResQGrid Node A - Web UI + Flutter App API + LoRa
#include <WiFi.h>
#include <WebServer.h>
#include <SPI.h>
#include <LoRa.h>
#include <ArduinoJson.h>

#define NODE_NAME "B"

#define SS_PIN 5
#define RST_PIN 14
#define DIO0_PIN 26
#define LED_PIN 2

const char* AP_SSID = "ResQGrid-" NODE_NAME;
const char* AP_PASS = "resqgrid123";

WebServer server(80);

const int MAX_INBOX = 10;
String inbox[MAX_INBOX];
int recvCount = 0;
int msgId = 0;
int lastAck = 0;

struct SosItem {
  String clientId;
  String evidenceType;
  int victimCount;
  String description;
  double lat;
  double lng;
};
const int MAX_SOS = 12;
SosItem sosBuf[MAX_SOS];
int sosCount = 0;
int lastJId = -1;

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
<div class="sub">Node A &middot; Offline emergency network</div>
<button id="sos" onclick="sendSOS()">SOS</button>
<input id="txt" maxlength="100" placeholder="Chhota message likhein...">
<button id="send" onclick="sendMsg()">Message bhejein</button>
<div id="st"></div>
<h3>Aaye hue messages</h3>
<div id="inbox">Abhi koi message nahi</div>
<script>
let lastSent=0, seen=0;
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
    digitalWrite(LED_PIN, HIGH); delay(60);
    digitalWrite(LED_PIN, LOW);  delay(60);
  }
}

String clean(String s) {
  s.replace("|", " "); s.replace("\n", " "); s.replace("\r", " ");
  return s;
}

void addInbox(String type, String from, String text, int rssi) {
  inbox[recvCount % MAX_INBOX] = type + "|" + from + "|" + text + "|" + String(rssi);
  recvCount++;
}

void sendPacket(const String& pkt) {
  LoRa.beginPacket();
  LoRa.print(pkt);
  LoRa.endPacket();
  LoRa.receive();
}

void corsHeaders() {
  server.sendHeader("Access-Control-Allow-Origin", "*");
  server.sendHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  server.sendHeader("Access-Control-Allow-Headers", "Content-Type");
}

void handleRoot() { server.send_P(200, "text/html", PAGE); }

void handleSend() {
  String t = server.arg("t");
  String m = clean(server.arg("m"));
  if (t != "SOS") t = "MSG";
  if (m.length() > 100) m = m.substring(0, 100);
  if (m.length() == 0) { server.send(400, "text/plain", "0"); return; }

  msgId++;
  String pkt = "M|" NODE_NAME "|" + String(msgId) + "|" + t + "|" + m;
  sendPacket(pkt);
  Serial.println("SENT: " + pkt);
  blinkLed(1);
  server.send(200, "text/plain", String(msgId));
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

void handleOptions() { corsHeaders(); server.send(204); }

void handleHealth() {
  corsHeaders();
  server.send(200, "application/json", "{\"node\":\"ResQGrid-" NODE_NAME "\",\"lora\":true}");
}

void handleApiSos() {
  corsHeaders();
  JsonDocument doc;
  if (deserializeJson(doc, server.arg("plain"))) {
    server.send(400, "application/json", "{\"ok\":false,\"error\":\"bad json\"}");
    return;
  }
  String clientId = clean(String((const char*)(doc["clientId"] | "")));
  String evidence = clean(String((const char*)(doc["evidenceType"] | "")));
  String desc     = clean(String((const char*)(doc["description"] | "")));
  int count       = doc["victimCount"] | 0;
  double lat      = doc["lat"] | 0.0;
  double lng      = doc["lng"] | 0.0;

  if (clientId.length() == 0) {
    server.send(400, "application/json", "{\"ok\":false,\"error\":\"bad json\"}");
    return;
  }
  if (clientId.length() > 24) clientId = clientId.substring(0, 24);
  if (evidence.length() > 16) evidence = evidence.substring(0, 16);

  msgId++;
  String head = "J|" NODE_NAME "|" + String(msgId) + "|" + clientId + "|" + evidence +
                "|" + String(count) + "|" + String(lat, 6) + "|" + String(lng, 6) + "|";
  int room = 200 - (int)head.length();
  if (room < 0) room = 0;
  if ((int)desc.length() > room) desc = desc.substring(0, room);

  String pkt = head + desc;
  sendPacket(pkt);
  Serial.println("SENT: " + pkt);
  blinkLed(1);
  server.send(201, "application/json", "{\"ok\":true,\"node\":\"ResQGrid-" NODE_NAME "\"}");
}

void handleApiInbox() {
  corsHeaders();
  JsonDocument doc;
  JsonArray arr = doc.to<JsonArray>();
  int n = min(sosCount, MAX_SOS);
  for (int i = 0; i < n; i++) {
    int idx = (sosCount - 1 - i) % MAX_SOS;
    JsonObject o = arr.add<JsonObject>();
    o["clientId"]     = sosBuf[idx].clientId;
    o["evidenceType"] = sosBuf[idx].evidenceType;
    o["victimCount"]  = sosBuf[idx].victimCount;
    o["description"]  = sosBuf[idx].description;
    o["lat"]          = sosBuf[idx].lat;
    o["lng"]          = sosBuf[idx].lng;
  }
  String out;
  serializeJson(doc, out);
  server.send(200, "application/json", out);
}

void sendAck(const String& id) {
  delay(200);
  sendPacket("A|" NODE_NAME "|" + id);
}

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
    addInbox(type, from, text, rssi);
    Serial.println(">>> RECEIVED: " + in + "  RSSI=" + String(rssi));
    sendAck(id);
    blinkLed(3);
  } else if (in.startsWith("J|")) {
    String f[9];
    int start = 0;
    for (int i = 0; i < 8; i++) {
      int p = in.indexOf('|', start);
      if (p < 0) return;
      f[i] = in.substring(start, p);
      start = p + 1;
    }
    f[8] = in.substring(start);
    if (f[1] == NODE_NAME) return;
    Serial.println(">>> RECEIVED: " + in + "  RSSI=" + String(rssi));
    if (f[2].toInt() != lastJId) {
      lastJId = f[2].toInt();
      SosItem& s = sosBuf[sosCount % MAX_SOS];
      s.clientId     = f[3];
      s.evidenceType = f[4];
      s.victimCount  = f[5].toInt();
      s.lat          = f[6].toDouble();
      s.lng          = f[7].toDouble();
      s.description  = f[8];
      sosCount++;
      addInbox("SOS", f[1], "App SOS | " + f[4] + " | " + f[5] + " victims | " + f[8], rssi);
    }
    sendAck(f[2]);
    blinkLed(3);
  } else if (in.startsWith("A|")) {
    int p1 = in.indexOf('|', 2);
    if (p1 < 0) return;
    if (in.substring(2, p1) == NODE_NAME) return;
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
  server.on("/send", handleSend);
  server.on("/inbox", handleInbox);
  server.on("/status", handleStatus);
  server.on("/health", HTTP_GET, handleHealth);
  server.on("/health", HTTP_OPTIONS, handleOptions);
  server.on("/api/sos", HTTP_POST, handleApiSos);
  server.on("/api/sos", HTTP_OPTIONS, handleOptions);
  server.on("/api/inbox", HTTP_GET, handleApiInbox);
  server.on("/api/inbox", HTTP_OPTIONS, handleOptions);
  server.begin();

  Serial.println("NODE " NODE_NAME " READY");
  Serial.print("Wi-Fi: "); Serial.println(AP_SSID);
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