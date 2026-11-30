#pragma once
// 0 = SSD1306 72x40 ER; 1 = SSD1306 128x32;
// 2 = SSD1306 128x64; 3 = SH1106 128x64
#define OLED_PROFILE 0
#define OLED_SDA 5
#define OLED_SCL 6
#define OLED_RESET U8X8_PIN_NONE
#define OLED_ROTATION 90
// 0 = detect 0x3C/0x3D; otherwise use the 7-bit I2C address.
#define OLED_ADDRESS 0
