# Verification checklist

This is a release candidate. No physical hardware test or firmware build has been performed for this generalized release.

1. Compile Arduino sketch using U8g2 and ArduinoJson 7 for the exact board; repeat profiles 0–3. Confirm configured USB port.
2. Upload and confirm CPU/GPU dashes and rotation. If no pixels, check I2C wiring and profile.
3. Stop the Windows monitor. Install pyserial with `py -m pip install pyserial`; run `py tools/check_display.py COM5` (replace port). Check ready and status. This diagnostic does not write fictitious temperatures.
4. Run Windows installer and look for three real sensor updates. Compare values with LibreHardwareMonitor. Confirm physical digits, not just ACK.
5. Start the autostart task, unplug the board, reconnect, and confirm the status timestamp advances. Stop the monitor and confirm the screen clears in eight seconds.
6. Reboot or sign out/in and verify the scheduled task is active on battery and AC.

Record board, controller, resolution, rotation, GPIOs, USB configuration, OS and sensor availability. Remove personal identifiers from any log before sharing. Automatic serial discovery can touch unrelated serial devices; specify a COM port or use an excluded-serial-devices.json array of COM names in the runtime.
