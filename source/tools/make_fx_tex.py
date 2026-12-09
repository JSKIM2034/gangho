# 전투 이펙트용 그림을 코드로 만든다 (인터넷에서 받지 않음).
# 대부분 흰색(+투명도)으로 만들어서 게임 안에서 색을 입힌다. 실행: python3 tools/make_fx_tex.py
import os
import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "art", "fx")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def save(name, rgba):
    a = np.clip(rgba, 0, 1)
    Image.fromarray((a * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"), optimize=True)


def white(alpha, rgb=(1, 1, 1)):
    h, w = alpha.shape
    out = np.zeros((h, w, 4))
    out[..., 0], out[..., 1], out[..., 2] = rgb
    out[..., 3] = alpha
    return out


def grid(w, h):
    y, x = np.mgrid[0:h, 0:w].astype(float)
    return (x + 0.5) / w, (y + 0.5) / h


def smooth_noise(w, h, scale, octaves=4):
    out = np.zeros((h, w))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        sw, sh = max(2, int(w / scale * 2 ** o)), max(2, int(h / scale * 2 ** o))
        n = rng.random((sh, sw))
        img = Image.fromarray((n * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        out += amp * np.asarray(img) / 255.0
        tot += amp
        amp *= 0.5
    return out / tot


# 1. 부드러운 빛 (가우스)
x, y = grid(128, 128)
r = np.hypot(x - 0.5, y - 0.5) * 2
save("glow", white(np.exp(-(r ** 2) * 4.5) * (r < 1)))

# 2. 검기 줄기: 가운데가 하얗게 타고 양 끝이 가늘어지는 초승달 빛
W, H = 512, 128
x, y = grid(W, H)
taper = np.sin(np.clip(x, 0, 1) * np.pi) ** 0.8 * (0.35 + 0.65 * x)  # 뒤로 갈수록 두꺼움
curve = 0.5 + 0.12 * np.sin((x - 0.5) * np.pi) ** 2  # 살짝 휜 선
d = np.abs(y - curve) / (0.30 * taper + 1e-4)
streaks = 0.75 + 0.25 * smooth_noise(W, H, 6, 2)
streaks = np.where(True, 0.8 + 0.2 * np.sin(y * 90 + smooth_noise(W, H, 40, 2) * 6), 1) * streaks
core = np.exp(-(d * 3.2) ** 2)
halo = np.exp(-(d * 1.1) ** 2) * 0.55
save("streak", white(np.clip((core + halo * streaks) * taper * 1.15, 0, 1)))

# 3. 먹 붓질: 갈라진 붓털 자국과 튄 먹
x, y = grid(W, H)
taper = np.clip(np.sin(x * np.pi) ** 0.5 * (0.4 + 0.6 * x), 0, 1)
d = np.abs(y - (0.5 + 0.08 * np.sin(x * 5))) / (0.34 * taper + 1e-4)
bristle = smooth_noise(W, 4, 3, 3)
bristle = np.asarray(Image.fromarray((bristle * 255).astype(np.uint8)).resize((W, H))) / 255.0
bristle = np.repeat(smooth_noise(1, H, 2, 4), W, axis=1)
dry = (bristle > (0.35 + 0.5 * x ** 3)).astype(float)  # 끝으로 갈수록 붓이 마른다
edge = smooth_noise(W, H, 10, 4)
ink = (d < 0.85 + 0.25 * edge) * (0.55 + 0.45 * dry)
blob = np.zeros((H, W))
for _ in range(26):
    cx, cy = rng.uniform(0.15, 1.0) * W, rng.normal(0.5, 0.22) * H
    rr = rng.uniform(1.5, 6)
    yy, xx = np.mgrid[0:H, 0:W]
    blob = np.maximum(blob, ((xx - cx) ** 2 + (yy - cy) ** 2 < rr * rr).astype(float))
ink = np.clip(ink + blob * 0.9, 0, 1)
ink = np.asarray(Image.fromarray((ink * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))) / 255.0
save("ink", white(ink, (0.05, 0.03, 0.03)))

# 4. 매화 꽃잎: 끝이 살짝 패인 둥근 잎, 안쪽은 희고 바깥은 분홍, 잎맥
S = 96
x, y = grid(S, S)
u, v = (x - 0.5) * 2, (1 - y)  # v: 0 = 꼭지, 1 = 끝
shape_w = np.sin(np.clip(v, 0, 1) * np.pi * 0.92) ** 0.55 * 0.78
notch = 0.10 * np.exp(-((u) / 0.12) ** 2) * (v > 0.85)
inside = (np.abs(u) < shape_w) & (v > 0.02) & (v < 0.98 - notch * 3)
soft = np.clip((shape_w - np.abs(u)) * 12, 0, 1) * inside
t = np.clip(np.hypot(u * 0.9, v - 0.05), 0, 1)
rgb = np.stack([1.0 - 0.0 * t, 0.97 - 0.42 * t, 0.97 - 0.30 * t], -1)
vein = 1 - 0.12 * np.exp(-(u / 0.03) ** 2) * (v < 0.8)
rgba = np.zeros((S, S, 4))
rgba[..., :3] = rgb * vein[..., None]
rgba[..., 3] = soft * 0.95
save("petal", rgba)

# 5. 반짝임 (네 갈래 빛)
x, y = grid(128, 128)
dx, dy = np.abs(x - 0.5) * 2, np.abs(y - 0.5) * 2
rr = np.hypot(dx, dy)
star = np.exp(-dx * 14) * np.exp(-dy * 1.8) + np.exp(-dy * 14) * np.exp(-dx * 1.8)
save("flare", white(np.clip(star + np.exp(-(rr * 3.5) ** 2), 0, 1) * (rr < 1)))

# 6. 기운 연기
x, y = grid(128, 128)
r = np.hypot(x - 0.5, y - 0.5) * 2
n = smooth_noise(128, 128, 1.5, 3)
sm = np.clip((1 - r) * 1.3, 0, 1) ** 1.6 * np.clip(n * 1.8 - 0.35, 0, 1)
sm = np.asarray(Image.fromarray((sm * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5))) / 255.0
save("smoke", white(np.clip(sm * 1.5, 0, 1)))

# 7. 충격파 고리
x, y = grid(256, 256)
r = np.hypot(x - 0.5, y - 0.5) * 2
save("ring", white(np.exp(-((r - 0.82) / 0.07) ** 2) + 0.35 * np.exp(-((r - 0.7) / 0.18) ** 2) * (r < 0.85)))

# 8. 빛줄기
x, y = grid(256, 32)
save("ray", white(np.exp(-((y - 0.5) / 0.22) ** 2) * (1 - x) ** 1.5 * np.clip(x * 8, 0, 1)))

# 9. 해: 뜨거운 원반 + 테두리 빛
x, y = grid(256, 256)
r = np.hypot(x - 0.5, y - 0.5) * 2
disc = np.clip((0.55 - r) * 40, 0, 1)
corona = np.exp(-((r) / 0.62) ** 2) * 0.85
rgba = np.zeros((256, 256, 4))
rgba[..., 0] = 1.0
rgba[..., 1] = 0.55 + 0.4 * disc + 0.1 * (1 - r)
rgba[..., 2] = 0.2 + 0.55 * disc
rgba[..., 3] = np.clip(disc + corona, 0, 1) * (r < 1)
save("sun", rgba)

# 10. 빛나는 검 (오른쪽이 칼끝)
x, y = grid(192, 40)
blade = (x > 0.22) & (np.abs(y - 0.5) < 0.12 * (1 - np.clip((x - 0.85) / 0.15, 0, 1)) + 0.005)
guard = (np.abs(x - 0.2) < 0.025) & (np.abs(y - 0.5) < 0.38)
grip = (x > 0.04) & (x < 0.18) & (np.abs(y - 0.5) < 0.07)
solid = (blade | guard | grip).astype(float)
glow = np.asarray(Image.fromarray((solid * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(4))) / 255.0
save("sword", white(np.clip(solid + glow * 0.9, 0, 1)))

# 11. 먹 튐 (얼룩 여러 개)
S = 192
yy, xx = np.mgrid[0:S, 0:S].astype(float)
m = np.zeros((S, S))
for _ in range(40):
    ang = rng.uniform(0, np.pi * 2)
    dist = abs(rng.normal(0, 0.28)) * S
    cx, cy = S / 2 + np.cos(ang) * dist, S / 2 + np.sin(ang) * dist
    rr = rng.uniform(2, 13) * (1.2 - dist / S)
    m = np.maximum(m, ((xx - cx) ** 2 + (yy - cy) ** 2 < rr * rr).astype(float))
m = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1))) / 255.0
save("splat", white(m, (0.05, 0.03, 0.03)))
print("ok", sorted(os.listdir(OUT)))
