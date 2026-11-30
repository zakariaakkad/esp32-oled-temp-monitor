import sys, time, select, json, framebuf
from machine import Pin, SoftI2C
import config as c

# Minimal SSD1306 page-addressing driver. SH1106 is not supported here.
w, h = c.WIDTH, c.HEIGHT
assert w > 0 and h in (32, 40, 64) and 0 <= c.OFFSET <= 128-w
assert c.ROTATION in (0,90,180,270)
i2c = SoftI2C(sda=Pin(c.SDA), scl=Pin(c.SCL), freq=400000)
addr = c.ADDRESS if c.ADDRESS is not None else next((a for a in i2c.scan() if a in (0x3c,0x3d)), None)
if addr is None:
    raise RuntimeError("OLED not found")
def cmd(*values):
    i2c.writeto(addr, bytes((0,)) + bytes(values))
cmd(0xae,0xd5,0x80,0xa8,h-1,0xd3,0,0x40,0x8d,0x14,0x20,0x02,
    0xa1,0xc8,0xda,0x02 if h==32 else 0x12,0x81,0x8f,0xd9,0xf1,
    0xdb,0x40,0xa4,0xa6,0xaf)
physical = bytearray(w*h//8)
panel = framebuf.FrameBuffer(physical,w,h,framebuf.MONO_VLSB)
lw,lh = (h,w) if c.ROTATION in (90,270) else (w,h)
canvas = framebuf.FrameBuffer(bytearray((lw*lh+7)//8),lw,lh,framebuf.MONO_VLSB)
cpu=gpu=None
last=None
def text(s,x,y,scale=1):
    for char in s:
        glyph=framebuf.FrameBuffer(bytearray(8),8,8,framebuf.MONO_VLSB)
        glyph.text(char,0,0)
        for yy in range(8):
            for xx in range(8):
                if glyph.pixel(xx,yy):
                    canvas.fill_rect(x+xx*scale,y+yy*scale,scale,scale,1)
        x+=8*scale
def section(label,v,x,y,ww,hh):
    text(label,x+max(0,(ww-len(label)*8)//2),y)
    s="--" if v is None else str(v)
    scale=2 if hh>=28 and len(s)*16<=ww else 1
    text(s,x+max(0,(ww-len(s)*8*scale)//2),y+hh-8*scale-1,scale)
def draw():
    canvas.fill(0)
    if lw>=2*lh and lw>=72:
        section("CPU C",cpu,0,0,lw//2,lh)
        section("GPU C",gpu,lw//2,0,lw-lw//2,lh)
        canvas.vline(lw//2,0,lh,1)
    else:
        section("CPU C",cpu,0,0,lw,lh//2)
        canvas.hline(0,lh//2,lw,1)
        section("GPU C",gpu,0,lh//2+1,lw,lh-lh//2-1)
    panel.fill(0)
    for y in range(lh):
        for x in range(lw):
            if c.ROTATION==90: px,py=w-1-y,x
            elif c.ROTATION==180: px,py=w-1-x,h-1-y
            elif c.ROTATION==270: px,py=y,h-1-x
            else: px,py=x,y
            if canvas.pixel(x,y): panel.pixel(px,py,1)
    for page in range(h//8):
        cmd(0xb0+page,c.OFFSET&15,0x10|(c.OFFSET>>4))
        i2c.writeto(addr,b'\x40'+physical[page*w:(page+1)*w])
def send(d):
    print(json.dumps(d))
def valid(v):
    return v is None or (type(v) is int and 0<=v<=125)
def packet(line):
    global cpu,gpu,last
    try:
        d=json.loads(line)
        if not isinstance(d,dict): return
        if d.get("hello")=="laptop-temp-v1":
            send(dict(type="ready",device="laptop-temp-v1",width=w,height=h));return
        if d.get("status")=="laptop-temp-v1":
            send(dict(type="status",cpu=cpu,gpu=gpu));return
        if type(d.get("seq")) is not int or "cpu" not in d or "gpu" not in d or not valid(d["cpu"]) or not valid(d["gpu"]):
            send(dict(type="error"));return
        cpu,gpu=d["cpu"],d["gpu"]
        draw();last=time.ticks_ms()
        send(dict(type="ack",seq=d["seq"],cpu=cpu,gpu=gpu,display=True))
    except (ValueError,TypeError,OSError):
        send(dict(type="error"))
draw()
poll=select.poll();poll.register(sys.stdin,select.POLLIN)
buf="";overflow=False
while True:
    if poll.poll(20):
        ch=sys.stdin.read(1)
        if ch=="\n":
            if not overflow: packet(buf)
            buf="";overflow=False
        elif ch and ch!="\r" and not overflow:
            if len(buf)<255: buf+=ch
            else: overflow=True
    if last is not None and time.ticks_diff(time.ticks_ms(),last)>8000:
        cpu=gpu=None;last=None
        try: draw()
        except OSError: pass
