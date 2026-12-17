"""Pack the RGBA frames written by GrowthGallery.generate into WebP sheets."""
import sys
from pathlib import Path
from PIL import Image

source = Path(sys.argv[1])
assets = Path(__file__).parent / "src" / "assets"
profiles = {"merisier": 5, "rauh": 5, "coffee": 5}
if "--archive" in sys.argv:
    profiles.update(dict.fromkeys(("Coco", "eucapf2", "fagus", "pinmar", "pinoir", "CheryTree"), 1))
for name, rows in profiles.items():
    sheet = Image.new("RGBA", (5 * 720, rows * 720))
    for i in range(5 * rows):
        data = (source / f"{name}-{i+1}.rgba").read_bytes()
        frame = Image.frombytes("RGBA", (1440, 1440), data).resize((720, 720), Image.Resampling.LANCZOS)
        sheet.paste(frame, (i % 5 * 720, i // 5 * 720))
    sheet.save(assets / f"{name}.webp", quality=89, method=5)
    frame.save(assets / f"{name}-final.webp", quality=89)
