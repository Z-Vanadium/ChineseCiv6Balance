"""2026-12-21 CCB. Draw the enamel inset, badge and charge glyph. The game supplies the atom."""
from pathlib import Path
import math
import struct
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "data/icons"
S = 6

def write(image, name):
    n = image.width // S
    im = image.resize((n,n), Image.Resampling.LANCZOS)
    header = struct.pack("<4s7I44x", b"DDS ",124,0x100F,n,n,4*n,0,0)
    header += struct.pack("<8I",32,0x41,0,32,0xff0000,0xff00,0xff,0xff000000)
    header += struct.pack("<5I",0x1000,0,0,0,0)
    (OUT/name).write_bytes(header + im.tobytes("raw","BGRA"))

def enamel(n, badge=False):
    size = n*S
    img = Image.new("RGBA",(size,size))
    for j in range(size):
        for i in range(size):
            x,y = ((v+.5)*2/size-1 for v in (i,j))
            r = math.hypot(x,y)
            if r>1: continue
            if r>.91: color=(4,17,34)
            elif r>.81 and badge: color=(255,217,126)
            elif r>.86 and not badge: color=(18,79,137)
            else:
                a = max(0,1-r*r)*.5 + .45*math.exp(-3*(x*x+(y+.55)**2))
                color=(int(3+11*a),int(19+65*a),int(52+124*a))
            img.putpixel((i,j),(*color,255))
    if badge:
        d=ImageDraw.Draw(img)
        for x,y in [(3.4,7.5),(7.5,3.4)]:
            d.rounded_rectangle([int(v*S) for v in (x,y,n-x,n-y)],radius=S//2,fill="#fffbe4")
    return img

def charge(n):
    img=Image.new("RGBA",(n*S,n*S))
    draw=ImageDraw.Draw(img)
    scale=lambda pts: [round(v*n*S/100) for v in pts]
    for start in (9,189):
        draw.arc(scale([13,13,87,87]),start,start+121,fill="#1a3049",width=scale([11])[0])
        draw.arc(scale([15,15,85,85]),start,start+121,fill="#a8efff",width=scale([6])[0])
    pts = scale([54,6, 26,56, 47,56, 36,95, 76,40, 54,40, 69,6])
    draw.polygon(pts,fill="#ffda72")
    draw.line(pts+pts[:2],fill="#142638",width=scale([3])[0],joint="curve")
    draw.polygon(scale([55,9,32,51,50,51,42,80,59,47,46,47,63,9]),fill="#ffffee")
    return img

if __name__ == "__main__":
    OUT.mkdir(exist_ok=True,parents=True)
    write(enamel(40),"CCB_FrontierBlue.dds")
    write(enamel(18,True),"CCB_FrontierPlus.dds")
    for side in (32,38,40,50,52,70,80,256):
        write(charge(side),f"CCB_UnitCommand_GdrCharge@{side}.dds")
