"""The trailer's two thumbnails from the finished film. Run from the project folder after render.ps1:
    python tools/trailer/thumbs.py docs/media/EchoLoop_Trailer.mp4
Writes packaging/trailer/EchoLoop_Trailer_thumb.jpg (play button) and ..._thumbnail_1920x1080.png (title)."""
import glob, subprocess, sys
from PIL import Image, ImageDraw, ImageFont
T = 139 * 60 / 112.5      # the crew round the vault wheel
src, tmp = sys.argv[1], "build/trailer/work/thumb.png"
subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", str(T), "-i", src, "-frames:v", "1", tmp], check=True)
im = Image.open(tmp).convert("RGB")
W, H = 1280, 720
im = im.resize((W, H), Image.LANCZOS)
big = im.resize((W * 2, H * 2), Image.LANCZOS)
ov = Image.new("RGBA", big.size, (0, 0, 0, 0))
d = ImageDraw.Draw(ov)
d.ellipse((W - 200, H - 200, W + 200, H + 200), fill=(0, 0, 0, 130), outline=(255, 255, 255, 255), width=16)
d.polygon([(W - 56, H - 100), (W - 56, H + 100), (W + 120, H)], fill=(255, 255, 255, 255))
Image.alpha_composite(big.convert("RGBA"), ov).convert("RGB").resize((W, H), Image.LANCZOS).save("packaging/trailer/EchoLoop_Trailer_thumb.jpg", quality=90)
# the titled one: the crew from the key art, the name at the left
art = Image.open("packaging/store_assets/xbox/titled_hero_1920x1080.png").convert("RGBA")
d = ImageDraw.Draw(art)
font = ImageFont.truetype(sorted(glob.glob("assets/fonts/*arlow*SemiBold*.ttf") + glob.glob("assets/fonts/*.ttf"))[0], 52)
d.text((118, 640), "OFFICIAL TRAILER", font=font, fill=(242, 193, 78, 255))
art.convert("RGB").save("packaging/trailer/EchoLoop_Trailer_thumbnail_1920x1080.png")
