# ESP32 OLED Temperature Monitor

Display real Windows PC CPU and GPU temperatures on an ESP32 with an I2C OLED. USB only; no Wi-Fi, cloud, or simulated temperatures. The original 0.42-inch ESP32-C3 layout is supported by a portrait profile. This is a new, unverified-on-hardware community version derived from the existing laptop monitor; not a claim that every board has been tested.

## Supported configurations

| Display | Typical controller / pixels | Configuration |
|---|---|---|
| 0.42" integrated ESP32-C3 | SSD1306 72 x 40 | OLED_PROFILE 0; SDA 5, SCL 6; rotation 90 or 270 |
| 0.91" / some 0.92" | SSD1306 128 x 32 | OLED_PROFILE 1 |
| 0.96" | SSD1306 128 x 64 | OLED_PROFILE 2 |
| 1.3" | SH1106 128 x 64 | OLED_PROFILE 3 (Arduino) |
| 0.52" / other sizes | varies | Identify controller and resolution first; use a matching profile or adapt driver |

Size alone does not determine the controller, resolution, voltage or pinout. SPI displays are not supported by these examples. Arduino covers ESP32, S2, S3, C3, C6 and other targets supported by the ESP32 Arduino core with serial and I2C. MicroPython requires a port with USB/UART stdin/stdout, machine.I2C and framebuf; MicroPython example supports SSD1306 only. Boards without onboard USB serial require an appropriate USB-to-UART adapter.

## 1. Wire the display (external OLED only)

Power off the board. Connect OLED GND to GND, VCC to 3.3V if the module is rated for 3.3V, SDA to your chosen SDA GPIO and SCL to your chosen SCL GPIO. Do not feed 5V logic into an ESP32. Verify the actual module pin order. Integrated OLEDs are already wired.

| Board | SDA example | SCL example |
|---|---:|---:|
| ESP32 DevKit (classic) | 21 | 22 |
| ESP32-C3 0.42" integrated | 5 | 6 |
| ESP32-C3 external | 4 | 5 |
| ESP32-S2 external | 8 | 9 |
| ESP32-S3 external | 8 | 9 |
| ESP32-C6 external | 6 | 7 |
| Other | board-specific | board-specific |

External examples are **suggestions**, not universal pinouts: confirm both pins are exposed, free, output-capable and not occupied by flash, USB, boot straps or onboard peripherals. For Arduino use the selected board's SDA/SCL defaults if appropriate. I2C addresses 0x3C and 0x3D are detected automatically; select manually if both are present. Some modules require an external reset pin or pull-ups to 3.3V.

## 2. Install firmware (choose one)

### Arduino IDE (recommended)
1. Install Arduino IDE 2 and the Espressif ESP32 board package. Select your exact board and port.
2. Install U8g2 and ArduinoJson (version 7) in Library Manager.
3. Open `firmware/arduino/TemperatureMonitor/TemperatureMonitor.ino`.
4. Edit `config.h`: choose the OLED_PROFILE, OLED_SDA, OLED_SCL, OLED_ROTATION and OLED_ADDRESS. Defaults target the integrated 0.42" board. If upside-down, change rotation from 90 to 270. 0/180 are landscape.
5. For boards using native USB CDC, enable USB CDC On Boot if that option exists; use the corresponding USB connector. On UART boards use the serial bridge. Select the correct upload settings for your board.
6. Compile and upload. The screen should show CPU and GPU with dashes until data arrives. Close Arduino Serial Monitor before starting Windows monitoring.

### MicroPython (alternative)
Install the official MicroPython firmware **for your exact board** from https://micropython.org/download/ using its documented flashing instructions. Back up existing files first. The included SSD1306 example does not need external packages on the ESP32.
On Windows install mpremote: `py -m pip install mpremote`. Edit `firmware/micropython/config.py` to choose pins, dimensions, offset and rotation. From the repository root, replace COM5 with your port:
```powershell
py -m mpremote connect COM5 fs cp firmware/micropython/config.py :config.py
py -m mpremote connect COM5 fs cp firmware/micropython/main.py :main.py
py -m mpremote connect COM5 reset
```
If your existing 0.42-inch firmware already works, you can leave it installed: the JSON protocol is compatible. Do not flash an unrelated board.

## 3. Windows host
Requires Windows 10/11, Windows PowerShell 5.1 (64-bit), and real hardware sensors exposed by the vendor/driver. Download the official LibreHardwareMonitor release for .NET Framework 4.7.2 (not the .NET 8 build) from https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases. Extract the **complete** trusted release into `windows/sensor-library/` (LibreHardwareMonitorLib.dll must be directly in that directory). Install the official signed PawnIO driver if required by that release/CPU: https://pawnio.eu/. Do not disable Defender, driver signing or Windows security. For the AMD Radeon 660M the Windows WDDM temperature reader is used as fallback; an unavailable sensor remains null.
Open an elevated Windows PowerShell in the extracted repository:
```powershell
cd windows
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1
```
The installer copies the trusted code and library to a local runtime under LOCALAPPDATA, removes download blocking from those copied files only, and runs a foreground diagnostic. After that, run the installed monitor normally or install the scheduled task as instructed by the installer. To use one specific COM port, pass `-Port COM5` to Install.ps1. Auto mode scans serial ports with a harmless JSON handshake; use explicit COM port when other serial devices are attached. Close any other program using the port.

## 4. Troubleshooting
- Both dashes: confirm correct COM port, USB data cable, firmware handshake, and monitor output. A stale reading is cleared after eight seconds.
- CPU only missing: check the official driver, administrator privileges, and LibreHardwareMonitor's own UI. Do not substitute ACPI or fabricated values.
- GPU only missing: some drivers do not expose GPU core temperature; no VR SoC or CPU substitution.
- DLL error 0x80131515: use the local runtime and a complete trusted .NET Framework release; don't globally allow remote assemblies.
- Blank/cropped OLED: check I2C address, resolution, controller, SDA/SCL and rotation. 72x40 displays often use column offset 28; the Arduino U8g2 ER driver handles it.
- Reconnect: unplug/replug the USB cable; monitor retries automatically. A physical display check is still required even if ACK succeeds.
- Logs: `monitor.log` and `status.json` in the local runtime; these are not tracked in Git.

## Protocol
115200 baud, newline-delimited UTF-8 JSON.
Host sends {"hello":"laptop-temp-v1"}; firmware replies {"type":"ready","device":"laptop-temp-v1","width":72,"height":40}.
Host sends {"seq":1,"cpu":54,"gpu":46}; firmware replies {"type":"ack","seq":1,"cpu":54,"gpu":46,"display":true}. These are illustrative protocol values, not actual sensor readings. Temperatures are integers 0–125 or null. Refresh approximately once per second; clear stale data after 8 s. The PC must stay running.

## Verification and limitations
The code is a first release candidate, not physically tested across all boards. Firmware source is supplied, not board-specific precompiled binaries. Use the diagnostic and confirm the screen physically. An ACK shows the firmware attempted a display update, not proof of readable pixels. Contributions with board model, pinout, controller and test results are welcome. Never publish your hardware identifiers, logs or credentials.

[NL handleiding](docs/README.nl.md) · [Espressif I2C docs](https://docs.espressif.com/projects/arduino-esp32/en/latest/api/i2c.html) · [U8g2](https://github.com/olikraus/u8g2) · [ArduinoJson](https://arduinojson.org/) · [MicroPython](https://micropython.org/) · [LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor)

Dependencies remain under their respective upstream licenses and are not bundled.

## Additional homelab documentation

Independent of the ESP32 monitor: [Intel Wi-Fi on TrueNAS with a Debian VM and secured hotspot](docs/truenas-wifi/README.md) · [Uitgebreide Nederlandse handleiding](docs/truenas-wifi/README.nl.md). This is an experimental, documented VM approach, not a verified native TrueNAS kernel modification.
