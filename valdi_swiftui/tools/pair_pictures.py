"""Two pictures of one size and their difference, side by side: pair_pictures.py <a> <b> <into>. Needs Pillow."""
import sys
from PIL import Image, ImageChops

a, b = (Image.open(path).convert("RGB") for path in sys.argv[1:3])
off = ImageChops.difference(a, b).point(lambda value: min(value * 3, 255))
whole = Image.new("RGB", (a.width * 3 + 40, a.height), (255, 0, 255))
for index, picture in enumerate((a, b, off)):
    whole.paste(picture, (index * (a.width + 20), 0))
whole.resize((whole.width // 2, whole.height // 2), Image.LANCZOS).save(sys.argv[3])
