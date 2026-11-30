# Nederlandse installatiehandleiding

Dit project toont echte CPU- en GPU-temperaturen van Windows via USB op een ESP32 met I2C-OLED. Geen internet nodig tijdens gebruik.

## Aansluiten
Gebruik een USB-datakabel. Bij een los OLED: GND → GND, VCC → 3,3 V (controleer module), SDA → gekozen SDA-pin, SCL → gekozen SCL-pin. Schakel de voeding eerst uit. Een ingebouwd OLED heeft geen extra bedrading nodig. Zie de [pin- en schermtabel](../README.md#supported-configurations). GPIO's verschillen per bord. Controleer het schema van de fabrikant. 0,42 inch ingebouwd C3: GPIO5/6, 72x40, SSD1306. 0,96 inch is doorgaans 128x64. 0,91/0,92 is vaak 128x32; 0,52 inch heeft geen gegarandeerde resolutie.

## Firmware
1. Installeer Arduino IDE en ESP32-bordpakket van Espressif.
2. Installeer U8g2 en ArduinoJson 7.
3. Open firmware/arduino/TemperatureMonitor/TemperatureMonitor.ino.
4. Pas config.h aan: schermprofiel, GPIO, rotatie en eventueel adres. De 0,42-inch instelling gebruikt een verticaal logisch canvas in een horizontaal gehouden printplaat. Draai 90 of 270 graden indien nodig.
5. Selecteer bord en COM-poort; zet USB CDC On Boot aan indien van toepassing. Upload. Sluit Serial Monitor.
6. Als alternatief: installeer officiële MicroPython voor exact jouw bord en kopieer config.py en main.py via mpremote; zie Engelse README voor commando's. Alleen SSD1306 in deze MicroPython-versie. Als je al de oorspronkelijke laptop-temp-v1 firmware hebt, hoef je niet opnieuw te flashen.

## Windows
Download de officiële LibreHardwareMonitor .NET Framework-release en pak alle bestanden uit in windows/sensor-library/. Installeer indien nodig de officiële ondertekende PawnIO-driver. Start Windows PowerShell als administrator in de windows-map en voer uit:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1
```
Kies optioneel een poort met -Port COM5. Het programma installeert een lokale runtime en test de echte metingen. De getoonde instructies bevatten de opdracht voor automatisch starten bij aanmelden. Stop de taak om de seriële monitor of uploader te gebruiken. Bij -- controleer monitor.log, USB-datakabel, COM-poort en sensoren in LibreHardwareMonitor. Schakel geen Windows-beveiliging uit. Geen enkele temperatuur wordt verzonnen.

Zie de [Engelse handleiding](../README.md) voor de volledige compatibiliteitstabel, protocol, testprocedure en beperkingen. De code is nog niet op alle fysieke borden getest.
