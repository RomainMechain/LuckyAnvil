import sys
from PIL import Image, ImageDraw, ImageFont
dossier, sortie = sys.argv[1], sys.argv[2]
items = sys.argv[3:]  # nom_fichier:Libellé
cols = 3 if len(items) <= 6 else 4
rows = (len(items) + cols - 1) // cols
T = 420
img = Image.new("RGB", (cols * T, rows * (T + 40)), (14, 16, 21))
d = ImageDraw.Draw(img)
try:
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 22)
except OSError:
    f = ImageFont.load_default()
for i, it in enumerate(items):
    fic, lib = it.split(":")
    im = Image.open(f"{dossier}/{fic}_rendu.png").convert("RGB").resize((T, T))
    x, y = (i % cols) * T, (i // cols) * (T + 40)
    img.paste(im, (x, y))
    w = d.textlength(lib, font=f)
    d.text((x + (T - w) / 2, y + T + 8), lib, fill=(230, 232, 238), font=f)
img.save(sortie)
