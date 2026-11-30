#include <Arduino.h>
#include <Wire.h>
#include <U8g2lib.h>
#include <ArduinoJson.h>
#include "config.h"

#if OLED_ROTATION == 90
#define ROT U8G2_R1
#elif OLED_ROTATION == 180
#define ROT U8G2_R2
#elif OLED_ROTATION == 270
#define ROT U8G2_R3
#else
#define ROT U8G2_R0
#endif
#if OLED_PROFILE == 0
U8G2_SSD1306_72X40_ER_F_HW_I2C oled(ROT,OLED_RESET,OLED_SCL,OLED_SDA);
#elif OLED_PROFILE == 1
U8G2_SSD1306_128X32_UNIVISION_F_HW_I2C oled(ROT,OLED_RESET,OLED_SCL,OLED_SDA);
#elif OLED_PROFILE == 2
U8G2_SSD1306_128X64_NONAME_F_HW_I2C oled(ROT,OLED_RESET,OLED_SCL,OLED_SDA);
#elif OLED_PROFILE == 3
U8G2_SH1106_128X64_NONAME_F_HW_I2C oled(ROT,OLED_RESET,OLED_SCL,OLED_SDA);
#else
#error Unknown OLED_PROFILE
#endif

int cpu=-1,gpu=-1;
bool active=false, displayReady=false, overflow=false;
uint32_t last=0;
char line[256]; size_t pos=0;
void center(const char *s,int x,int y,int w) {
  oled.drawStr(x+(w-oled.getStrWidth(s))/2,y,s);
}
void section(const char *label,int value,int x,int y,int w,int h) {
  char number[5]; if(value<0) strcpy(number,"--"); else snprintf(number,sizeof(number),"%d",value);
  oled.setFont(u8g2_font_5x7_tr);
  center(label,x,y+8,w);
  oled.setFont(h>=30 ? u8g2_font_logisoso16_tn : u8g2_font_7x13B_tr);
  // Numeric fonts may omit the dash; use a normal font for missing values.
  if(value<0) oled.setFont(u8g2_font_7x13B_tr);
  if(oled.getStrWidth(number)>w) oled.setFont(u8g2_font_5x7_tr);
  center(number,x,y+h-2,w);
}
bool render() {
  if(!displayReady) return false;
  oled.clearBuffer();
  int w=oled.getDisplayWidth(),h=oled.getDisplayHeight();
  if(w>=2*h && w>=72) {
    section("CPU C",cpu,0,0,w/2,h);
    section("GPU C",gpu,w/2,0,w-w/2,h);
    oled.drawVLine(w/2,0,h);
  } else {
    section("CPU C",cpu,0,0,w,h/2);
    oled.drawHLine(0,h/2,w);
    section("GPU C",gpu,0,h/2+1,w,h-h/2-1);
  }
  oled.sendBuffer();
  return true; // buffer submitted; not a physical readback
}
void send(JsonDocument &d) { serializeJson(d,Serial); Serial.println(); }
bool valid(JsonVariantConst v) { return v.isNull() || (v.is<int>() && v.as<int>()>=0 && v.as<int>()<=125); }
void packet() {
  JsonDocument d,r;
  if(deserializeJson(d,line)) return;
  if(d["hello"]=="laptop-temp-v1") {
    if(!displayReady) return;
    r["type"]="ready";r["device"]="laptop-temp-v1";
    r["width"]=oled.getDisplayWidth();r["height"]=oled.getDisplayHeight();send(r);return;
  }
  if(d["status"]=="laptop-temp-v1") {
    r["type"]="status";if(cpu<0)r["cpu"]=nullptr;else r["cpu"]=cpu;
    if(gpu<0)r["gpu"]=nullptr;else r["gpu"]=gpu;send(r);return;
  }
  if(!d["seq"].is<int>() || !d.containsKey("cpu") || !d.containsKey("gpu") || !valid(d["cpu"]) || !valid(d["gpu"])) {
    r["type"]="error";send(r);return;
  }
  cpu=d["cpu"].isNull()?-1:d["cpu"].as<int>();
  gpu=d["gpu"].isNull()?-1:d["gpu"].as<int>();
  bool ok=render();active=true;last=millis();
  r["type"]="ack";r["seq"]=d["seq"].as<int>();
  if(cpu<0)r["cpu"]=nullptr;else r["cpu"]=cpu;
  if(gpu<0)r["gpu"]=nullptr;else r["gpu"]=gpu;
  r["display"]=ok;send(r);
}
void setup() {
  Serial.begin(115200);
  Wire.begin(OLED_SDA,OLED_SCL);
  int addr=OLED_ADDRESS;
  if(!addr) for(int a=0x3c;a<=0x3d;a++) {Wire.beginTransmission(a);if(Wire.endTransmission()==0){addr=a;break;}}
  if(!addr) {Serial.println("OLED not found; check wiring");return;}
  Wire.beginTransmission(addr);if(Wire.endTransmission()!=0)return;
  oled.setI2CAddress(addr<<1);oled.begin();displayReady=true;render();
}
void loop() {
  while(Serial.available()) {
    char c=Serial.read();
    if(c=='\n') {if(!overflow){line[pos]=0;packet();}pos=0;overflow=false;}
    else if(c!='\r'&&!overflow) {if(pos<sizeof(line)-1)line[pos++]=c;else overflow=true;}
  }
  if(active && uint32_t(millis()-last)>8000) {cpu=gpu=-1;active=false;render();}
  delay(2);
}
