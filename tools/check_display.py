"""Read-only handshake and status check; no simulated sensor readings."""
import argparse, json, time
import serial
p=argparse.ArgumentParser()
p.add_argument("port", help="e.g. COM5")
a=p.parse_args()
with serial.Serial(port=None, baudrate=115200, timeout=.2) as s:
    s.port=a.port
    s.dtr=False
    s.rts=False
    s.open()
    time.sleep(.4)
    s.reset_input_buffer()
    for request,kind in [({"hello":"laptop-temp-v1"},"ready"),({"status":"laptop-temp-v1"},"status")]:
        s.write(json.dumps(request).encode()+b"\n")
        until=time.monotonic()+4
        while time.monotonic()<until:
            try: response=json.loads(s.readline())
            except (ValueError,UnicodeError): continue
            if isinstance(response,dict) and response.get("type")==kind:
                print(json.dumps(response));break
        else: raise SystemExit("No "+kind+" response")
