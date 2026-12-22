"""CCB toolbar and charge icons. Render the complete research button in a single DDS."""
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

def research_button():
    # 2026-12-22 The 40px image sits inside the game's 49px button frame.
    size = 40 * S
    img = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(img)

    def disc(x, y, radius, color):
        draw.ellipse((round((x-radius)*S), round((y-radius)*S),
                      round((x+radius)*S)-1, round((y+radius)*S)-1), fill=color)

    disc(20, 20, 20, "#041932")
    disc(20, 20, 19, "#428ac5")
    for j in range(size):
        for i in range(size):
            x, y = ((v + .5) / S - 20 for v in (i, j))
            if x*x + y*y <= 18.25**2:
                light = math.exp(-((x+4)**2 + (y+10)**2) / 380)
                img.putpixel((i, j), (int(5+10*light), int(35+56*light), int(83+85*light), 255))

    # Three electron paths, offset slightly to give the permanent plus room.
    cx, cy = 18.4, 21.35
    for angle in (0, math.pi/3, -math.pi/3):
        c, s = math.cos(angle), math.sin(angle)
        orbit = []
        for k in range(121):
            t = math.tau * k / 120
            x, y = 13.6 * math.cos(t), 5.1 * math.sin(t)
            orbit.append((round((cx+x*c-y*s)*S), round((cy+x*s+y*c)*S)))
        draw.line(orbit, fill="white", width=round(1.65*S), joint="curve")
    disc(cx, cy, 2.35, "white")

    # White plus with a fine warm rim. Only the separate new-points alert is dynamic.
    disc(31.5, 8.5, 8.5, "#041932")
    disc(31.5, 8.5, 7.55, "#ffe1a2")
    disc(31.5, 8.5, 6.6, "#0c407e")
    for x, y, w, h in ((26, 7, 11, 3), (30, 3, 3, 11)):
        draw.rounded_rectangle((x*S, y*S, (x+w)*S-1, (y+h)*S-1), radius=S//2, fill="white")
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
    write(research_button(), "CCB_FrontierBlue.dds")
    for side in (32,38,40,50,52,70,80,256):
        write(charge(side),f"CCB_UnitCommand_GdrCharge@{side}.dds")
