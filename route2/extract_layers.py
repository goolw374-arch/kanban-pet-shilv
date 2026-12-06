from PIL import Image, ImageDraw, ImageChops, ImageFilter
import numpy as np, os

base = os.path.dirname(os.path.abspath(__file__))
src_path = os.path.join(base, '..', 'kanban.png')
out_dir = os.path.join(base, 'layers')
os.makedirs(out_dir, exist_ok=True)

src = Image.open(src_path).convert('RGBA')
arr = np.array(src)
h, w = arr.shape[:2]
r = arr[:, :, 0].astype(int); g = arr[:, :, 1].astype(int)
b = arr[:, :, 2].astype(int); a = arr[:, :, 3].astype(int)
Y, X = np.mgrid[0:h, 0:w]

black = (r < 110) & (g < 110) & (b < 110) & (a > 150) & (abs(r - g) < 12) & (abs(g - b) < 12)
arm_region = (X >= 70) & (X <= 150) & (Y >= 145) & (Y <= 235)
arm = black & arm_region

val = (r + g + b) / 3.0
can = (X >= 45) & (X <= 148) & (Y >= 205) & (Y <= 292) & (val > 100) & (g >= r - 6) & (g >= b - 6) & (a > 120)

upper = arm & (Y < 190)
fore = arm & (~upper)

union = arm | can
union_img = Image.fromarray((union.astype(np.uint8) * 255))
union_dil = union

body_img = Image.fromarray(arr.copy())
body_img.paste((0, 0, 0, 0), mask=Image.fromarray((union.astype(np.uint8) * 255)))



def cut(mask):
    out = arr.copy()
    out[~mask] = 0
    return Image.fromarray(out)

upper_img = cut(upper)
fore_img = cut(fore)
can_img = cut(can)

comp = body_img
for layer in (upper_img, can_img, fore_img):
    comp = Image.alpha_composite(comp, layer)

body_img.save(os.path.join(out_dir, 'body.png'))
upper_img.save(os.path.join(out_dir, 'upperarm.png'))
fore_img.save(os.path.join(out_dir, 'forearm_hand.png'))
can_img.save(os.path.join(out_dir, 'can.png'))
comp.save(os.path.join(base, 'composite.png'))

diff = ImageChops.difference(comp, src)
diff.save(os.path.join(base, 'diff.png'))

cell = 300; pad = 12
items = [
    ('body', body_img), ('upper arm', upper_img), ('forearm + hand', fore_img),
    ('can', can_img), ('composite', comp), ('original', src),
]
sheet = Image.new('RGBA', (3 * cell + 4 * pad, 2 * cell + 3 * pad), (28, 30, 26, 255))
for i, (label, img) in enumerate(items):
    x = pad + (i % 3) * (cell + pad)
    y = pad + (i // 3) * (cell + pad)
    sheet.alpha_composite(img, (x, y))
    d = ImageDraw.Draw(sheet)
    d.rectangle([x, y, x + 168, y + 22], fill=(20, 22, 18, 210))
    d.text((x + 6, y + 5), label, fill=(240, 238, 228, 255))
sheet.save(os.path.join(base, 'contact.png'))

print('saved layers to', out_dir)
print('diff bbox', diff.getbbox())
