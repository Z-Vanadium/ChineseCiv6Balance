"""Generate the original city shield overlay. No game files or screenshots are input."""
from pathlib import Path
import math
import struct
import numpy as np
from PIL import Image

# 46 world units across. Project the honeycomb onto a cylinder before sampling it.
SIZE = 512
N = SIZE * 3
y,x = np.mgrid[:N,:N].astype("f") / 3 + 1/6
x = (x - 256) / 229
Y = y - 256
angle = np.arcsin(np.clip(x, -1, 1))
depth = np.sqrt(np.maximum(0, 1 - x*x))
out = np.zeros((N, N, 4), dtype="f")
for front in (False, True):
    # Lower opacity on the far side leaves room for the model and city banner.
    h = (1 if front else -1) * 146 * depth - Y
    edge = np.abs(x) - 1
    u = (angle + math.pi/2) * (14 * math.sqrt(3) / math.pi)
    v = (h + 4) / 31
    # Signed distance to the closest face of a regular point-up hex.
    def face(a, b):
        dx = np.abs((u+a) % math.sqrt(3) - math.sqrt(3)/2)
        dy = np.abs((v+b) % 3 - 1.5)
        return np.maximum(dx, .5*dx + math.sqrt(.75)*dy)
    dist = np.abs(np.minimum(face(0, 0), face(math.sqrt(.75), 1.5)) - math.sqrt(.75)) * 31
    crest = 114 + 8*np.sin(angle*5.5) + 6*np.sin(angle*12)
    fade = np.clip((crest-h)/49, 0, 1) * np.clip((h+2)/5, 0, 1)
    # Taper the back edge within the canvas at maximum height.
    fade *= np.clip((y-5)/20,0,1)
    gold = .43 + .48*np.cos(angle*5 + h/80)**4
    rim = np.exp(-np.abs(h)/4.7) + .30*np.exp(-np.abs(h)/22)
    line = np.exp(-(dist/1.25)**2)
    halo = np.exp(-dist/4)
    shade = fade*(.17 + .30*gold + .29*(1-depth))
    strength = (shade + fade*(.59*line + .30*halo) + .92*rim) * (1 if front else .69)
    alpha = np.clip(strength,0,1) * (edge<=0)
    rgb = np.stack((255 - 46*line, 155 + 71*gold + 31*rim - 72*line,
                    12 + 29*gold + 93*rim - 18*line),axis=2)
    out[:,:,:3] = rgb*alpha[:,:,None] + out[:,:,:3]*(1-alpha[:,:,None])
    out[:,:,3] = alpha + out[:,:,3]*(1-alpha)
out[:,:,:3] /= np.maximum(out[:,:,3:],.00001)
im = Image.fromarray(np.clip(out * [1,1,1,255],0,255).astype("uint8"))
im = im.resize((SIZE,SIZE), Image.Resampling.LANCZOS)
header = struct.pack("<4s7I44x",b"DDS ",124,0x100F,SIZE,SIZE,4*SIZE,0,0)
header += struct.pack("<8I",32,0x41,0,32,0xff0000,0xff00,0xff,0xff000000)
header += struct.pack("<5I",0x1000,0,0,0,0)
dst = Path(__file__).resolve().parents[1] / "data/icons/CCB_CityShield.dds"
dst.write_bytes(header + im.tobytes("raw","BGRA"))
