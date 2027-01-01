#!/usr/bin/env python3
"""Build the itch.io media files from a captured Snowball Street run.

tools/make_itch_media.sh runs the game (tools/itch_media.tscn) to write
1920x1080 screenshots and a 60 fps Movie Maker recording, then calls this
script to make:

  itch/screenshots/NN_name.png   curated 1920x1080 screenshots
  itch/trailer.mp4               1920x1080 60 fps trailer cut at the log markers
  itch/gameplay.gif              640x360 looping gameplay GIF
  itch/cover.png                 1260x1000 cover image

Usage:
  python3 tools/itch_post.py --work /tmp/snowball_itch_media \
      --shots /tmp/snowball_itch_media/shots --out itch
"""

import argparse
import math
import os
import random
import re
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FPS = 60
XFADE = 0.35
MARK_RE = re.compile(r"ITCH MEDIA MARK (\w+) frame=(\d+)")

# Ordered screenshots for the itch page: output name -> shot name from the log.
SCREENSHOTS = [
    ("01_main_menu", "main_menu"),
    ("02_map_picker", "map_picker"),
    ("03_infinite_dungeon", "dungeon_aim"),
    ("04_homing_snowball", "dungeon_homing"),
    ("05_snowball_mall", "mall_interior"),
    ("06_hidden_shop_pickup", "mall_pickup"),
    ("07_santa_hunt_story", "santa_hunt_intro"),
    ("08_tutorial", "tutorial"),
    ("09_play_of_the_game", "play_of_the_game"),
    ("10_replay_viewer", "replay_viewer"),
    ("11_fly_camera", "replay_viewer_fly"),
    ("12_render_clip", "render_clip_options"),
    ("13_multiplayer_setup", "multiplayer_setup"),
    ("14_multiplayer_lobby", "multiplayer_lobby"),
    ("15_festival_plaza", "plaza_gameplay"),
    ("16_mobile_touch_controls", "mobile_touch_controls"),
]

FONT_DIRS = [
    "/usr/share/fonts/TTF",
    "/usr/share/fonts/truetype/open-sans",
    "/usr/share/fonts/open-sans",
    "/Library/Fonts",
    "C:/Windows/Fonts",
]
FONT_NAMES = {
    "extrabold": ["OpenSans-ExtraBold.ttf", "OpenSans-Bold.ttf", "DejaVuSans-Bold.ttf", "Arial Bold.ttf", "arialbd.ttf"],
    "bold": ["OpenSans-Bold.ttf", "DejaVuSans-Bold.ttf", "Arial Bold.ttf", "arialbd.ttf"],
    "semibold": ["OpenSans-SemiBold.ttf", "OpenSans-Bold.ttf", "DejaVuSans-Bold.ttf", "arialbd.ttf"],
}

NAVY = (11, 23, 48)
SUNNY = (255, 209, 102)
WHITE = (248, 251, 255)
ICE = (159, 216, 255)


def run(cmd, **kw):
    print("+", " ".join(str(c) for c in cmd[:6]), "..." if len(cmd) > 6 else "")
    res = subprocess.run(cmd, **kw)
    if res.returncode != 0:
        raise SystemExit("command failed (%d): %s" % (res.returncode, " ".join(str(c) for c in cmd[:8])))


def parse_markers(log_path):
    marks = {}
    if not os.path.isfile(log_path):
        return marks
    with open(log_path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            m = MARK_RE.search(line)
            if m:
                marks[m.group(1)] = int(m.group(2))
    return marks


def probe_frames(path):
    res = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-count_packets",
         "-show_entries", "stream=nb_read_packets", "-of", "csv=p=0", path],
        capture_output=True, text=True)
    try:
        return int(res.stdout.strip().split(",")[0])
    except ValueError:
        return 0


# -- Screenshots ---------------------------------------------------------------

def copy_screenshots(shots_dir, out_dir):
    dest = os.path.join(out_dir, "screenshots")
    os.makedirs(dest, exist_ok=True)
    # Remove old generated screenshots so the folder matches this run.
    for name in os.listdir(dest):
        if re.match(r"^\d\d_.*\.png$", name):
            os.remove(os.path.join(dest, name))
    copied = 0
    for out_name, shot_name in SCREENSHOTS:
        src = os.path.join(shots_dir, shot_name + ".png")
        if not os.path.isfile(src):
            print("  skip screenshot (missing):", shot_name)
            continue
        shutil.copyfile(src, os.path.join(dest, out_name + ".png"))
        copied += 1
    print("screenshots:", copied, "of", len(SCREENSHOTS), "->", dest)
    return copied


# -- Trailer -------------------------------------------------------------------

def trailer_segments(m, total_frames):
    """Frame ranges (start, end) of the trailer chapters, cut at log markers."""
    def cut(name):
        return m[name]

    def clamp(s, e):
        s = max(0, min(s, total_frames - 2))
        e = max(s + 2, min(e, total_frames))
        return s, e

    segs = [
        ("title", cut("title_start"), cut("title_end")),
        ("menu", cut("menu_start") + 8, cut("menu_end")),
        ("picker", cut("picker_start"), cut("picker_end")),
        ("dungeon", cut("dungeon_start"), cut("dungeon_end")),
        ("mall", cut("mall_start"), cut("mall_end")),
        ("story", cut("story_start"), cut("story_end")),
        ("play_of_the_game", cut("potg_start"), cut("potg_skip") - 18),
        ("replays", cut("replays_start") - 6, cut("replays_end")),
        ("replay_viewer", cut("viewer_start"), cut("viewer_end")),
        ("multiplayer", cut("mp_start"), cut("mp_lobby_end") - 40),
        ("tutorial", cut("tutorial_start"), cut("tutorial_end")),
        # Skip the loading screen at the start of the plaza run.
        ("festival_plaza", cut("plaza_start") + 120, cut("plaza_end")),
        ("end_card", cut("endcard_start"), cut("trailer_end")),
    ]
    return [clamp(s, e) for _, s, e in segs]


def build_trailer(raw, log_path, out_mp4):
    marks = parse_markers(log_path)
    need = ["title_start", "title_end", "menu_start", "menu_end", "picker_start", "picker_end",
            "dungeon_start", "dungeon_end", "mall_start", "mall_end", "story_start", "story_end",
            "potg_start", "potg_skip", "replays_start", "replays_end", "viewer_start", "viewer_end",
            "mp_start", "mp_lobby_end", "tutorial_start", "tutorial_end", "plaza_start", "plaza_end",
            "endcard_start", "trailer_end"]
    missing = [n for n in need if n not in marks]
    if not os.path.isfile(raw) or missing:
        print("trailer: skipped (missing raw video or markers:", ", ".join(missing) or "no raw", ")")
        return False
    total = probe_frames(raw)
    segs = trailer_segments(marks, total)
    durs = [(e - s) / FPS for s, e in segs]

    cmd = ["ffmpeg", "-v", "error", "-y"]
    for s, e in segs:
        cmd += ["-ss", "%.6f" % (s / FPS), "-t", "%.6f" % ((e - s) / FPS), "-i", raw]

    parts = []
    n = len(segs)
    for i in range(n):
        parts.append(
            "[%d:v]fps=%d,settb=AVTB,format=yuvj420p,setpts=PTS-STARTPTS[v%d]" % (i, FPS, i))
        parts.append(
            "[%d:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,"
            "asetpts=PTS-STARTPTS[a%d]" % (i, i))
    vcur, acur = "v0", "a0"
    acc = durs[0]
    for i in range(1, n):
        off = acc - XFADE
        parts.append("[%s][v%d]xfade=transition=fade:duration=%.3f:offset=%.4f[vx%d]" % (vcur, i, XFADE, off, i))
        parts.append("[%s][a%d]acrossfade=d=%.3f:c1=tri:c2=tri[ax%d]" % (acur, i, XFADE, i))
        vcur, acur = "vx%d" % i, "ax%d" % i
        acc = acc + durs[i] - XFADE
    total_s = acc
    # Movie Maker writes full-range BT.601 MJPEG. Upscale once and convert to
    # the standard web delivery format: limited-range BT.709 yuv420p.
    parts.append(
        "[%s]scale=1920:1080:flags=lanczos:in_range=full:out_range=limited:"
        "in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p,"
        "setparams=range=limited:color_primaries=bt709:color_trc=bt709:colorspace=bt709,"
        "fade=t=in:st=0:d=0.3,fade=t=out:st=%.3f:d=0.25[vout]" % (vcur, total_s - 0.25))
    parts.append(
        "[%s]loudnorm=I=-16:TP=-1.5:LRA=11,aresample=48000,"
        "afade=t=in:st=0:d=0.15,afade=t=out:st=%.3f:d=0.35[aout]" % (acur, total_s - 0.35))

    cmd += [
        "-filter_complex", ";".join(parts),
        "-map", "[vout]", "-map", "[aout]",
        "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-profile:v", "high",
        "-pix_fmt", "yuv420p", "-color_range", "tv", "-colorspace", "bt709",
        "-color_primaries", "bt709", "-color_trc", "bt709", "-r", str(FPS),
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        "-movflags", "+faststart", "-t", "%.3f" % total_s, out_mp4,
    ]
    run(cmd)
    print("trailer: %.1f s, %d chapters -> %s" % (total_s, n, out_mp4))
    return True


# -- Gameplay GIF --------------------------------------------------------------

def build_gif(raw, log_path, out_gif):
    marks = parse_markers(log_path)
    need = ["plaza_start", "plaza_end"]
    if not os.path.isfile(raw) or any(n not in marks for n in need):
        print("gif: skipped (missing raw video or plaza markers)")
        return False
    total = probe_frames(raw)
    # Festival Plaza Infinite Run chapter: continuous top-down gameplay with
    # snowballs, rivals and powerups (the trailer captions stay in the loop).
    start = marks["plaza_start"] + 120
    end = min(marks["plaza_end"], total)
    length_s = min(5.4, max(2.0, (end - start) / FPS))
    tmp_pal = out_gif + ".pal.png"
    base = ["-ss", "%.3f" % (start / FPS), "-t", "%.3f" % length_s, "-i", raw]
    run(["ffmpeg", "-v", "error", "-y"] + base + [
        "-vf", "fps=15,scale=640:360:flags=lanczos,palettegen=max_colors=160:stats_mode=diff",
        "-frames:v", "1", tmp_pal])
    run(["ffmpeg", "-v", "error", "-y"] + base + ["-i", tmp_pal, "-lavfi",
        "fps=15,scale=640:360:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle",
        "-loop", "0", out_gif])
    os.remove(tmp_pal)
    print("gif: %.1f s -> %s (%.1f MB)" % (length_s, out_gif, os.path.getsize(out_gif) / 1e6))
    return True


# -- Cover ---------------------------------------------------------------------

def find_font(kind, size):
    for d in FONT_DIRS:
        for name in FONT_NAMES[kind]:
            p = os.path.join(d, name)
            if os.path.isfile(p):
                return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def draw_centered(draw, text, font, cy, fill, stroke_fill, stroke, canvas_w):
    w = draw.textlength(text, font=font)
    x = (canvas_w - w) / 2.0
    draw.text((x, cy), text, font=font, fill=fill, stroke_width=stroke, stroke_fill=stroke_fill)


def fit_font(draw, kind, text, max_w, start_size):
    size = start_size
    while size > 20:
        f = find_font(kind, size)
        if draw.textlength(text, font=f) <= max_w:
            return f
        size -= 2
    return find_font(kind, 20)


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius, fill=255)
    return mask


def build_cover(shot_path, out_png):
    """1260x1000 itch cover: title card colors on top, a framed gameplay crop below."""
    W, H = 1260, 1000
    # Navy gradient background (same colors as the in-game title card).
    bg = Image.new("RGB", (W, H))
    top, mid, bot = (11, 26, 61), (23, 58, 120), (47, 99, 180)
    px = bg.load()
    for y in range(H):
        t = y / (H - 1)
        if t < 0.55:
            k = t / 0.55
            c = tuple(int(top[i] + (mid[i] - top[i]) * k) for i in range(3))
        else:
            k = (t - 0.55) / 0.45
            c = tuple(int(mid[i] + (bot[i] - mid[i]) * k) for i in range(3))
        for x in range(W):
            px[x, y] = c

    # Soft snow hills behind the frame, like the end card.
    hills = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hills)
    for base_y, amp, freq, phase, col in [(760, 30, 1.3, 0.4, (188, 216, 247, 255)),
                                          (850, 34, 1.1, 2.3, (220, 236, 255, 255)),
                                          (930, 30, 0.9, 4.1, (248, 251, 255, 255))]:
        pts = [(0, H)]
        for i in range(65):
            x = W * i / 64.0
            u = x / W
            y = base_y + math.sin(u * math.tau * freq + phase) * amp + math.sin(u * math.tau * freq * 2.3 + phase * 1.7) * amp * 0.32
            pts.append((x, min(y, H - 2)))
        pts.append((W, H))
        hd.polygon(pts, fill=col)
    bg = Image.alpha_composite(bg.convert("RGBA"), hills).convert("RGB")

    # Snowflakes.
    d = ImageDraw.Draw(bg, "RGBA")
    rnd = random.Random(7)
    for _ in range(130):
        x = rnd.uniform(0, W)
        y = rnd.uniform(0, 700)
        r = rnd.uniform(1.2, 4.6)
        a = rnd.randint(60, 170)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, a))

    # Title block.
    d = ImageDraw.Draw(bg)
    f_title = fit_font(d, "extrabold", "SNOWBALL STREET", 1120, 104)
    draw_centered(d, "SNOWBALL STREET", f_title, 44, WHITE, (18, 42, 92), 10, W)
    f_sub = fit_font(d, "bold", "Malicious Compliance Covered in Snow", 980, 58)
    draw_centered(d, "Malicious Compliance Covered in Snow", f_sub, 150, SUNNY, (18, 42, 92), 8, W)
    f_tag = find_font("semibold", 27)
    draw_centered(d, "A small 3D snowball fight for 1 to 8 players", f_tag, 222, WHITE, (18, 42, 92), 5, W)

    # Framed gameplay crop from the Infinite Dungeon street shot: keeps the
    # throwing kid, the rival and the street while cropping out the HUD.
    if shot_path and os.path.isfile(shot_path):
        shot = Image.open(shot_path).convert("RGB")
        sw, sh = shot.size
        box = (int(sw * 0.286458), int(sh * 0.444444), int(sw * 0.779167), int(sh * 0.944444))
        crop = shot.crop(box)
    else:
        crop = Image.new("RGB", (1120, 640), (40, 80, 150))
    fw, fh = 1150, 656
    crop = crop.resize((fw, fh), Image.LANCZOS)
    fx, fy = (W - fw) // 2, 274
    # Shadow, snow-white border and rounded picture.
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([fx - 4, fy - 2, fx + fw + 4, fy + fh + 14], radius=34, fill=(4, 10, 28, 130))
    shadow = shadow.filter(ImageFilter.GaussianBlur(12))
    bg = Image.alpha_composite(bg.convert("RGBA"), shadow).convert("RGB")
    d = ImageDraw.Draw(bg)
    d.rounded_rectangle([fx - 8, fy - 8, fx + fw + 7, fy + fh + 7], radius=32, fill=(248, 251, 255))
    mask = rounded_mask((fw, fh), 25)
    bg.paste(crop, (fx, fy), mask)

    # Footer line.
    d = ImageDraw.Draw(bg)
    f_foot = find_font("bold", 24)
    draw_centered(d, "FREE ON ITCH.IO   •   WINDOWS  •  MACOS  •  LINUX  •  WEB BROWSER", f_foot, 950, NAVY, WHITE, 0, W)

    os.makedirs(os.path.dirname(out_png) or ".", exist_ok=True)
    bg.save(out_png)
    print("cover ->", out_png, bg.size)
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default="/tmp/snowball_itch_media")
    ap.add_argument("--shots", default="")
    ap.add_argument("--out", default="itch")
    ap.add_argument("--no-trailer", action="store_true")
    ap.add_argument("--no-gif", action="store_true")
    args = ap.parse_args()

    work = args.work
    shots = args.shots or os.path.join(work, "shots")
    out = args.out
    os.makedirs(out, exist_ok=True)

    failed = []
    copied = copy_screenshots(shots, out)
    if copied < len(SCREENSHOTS):
        failed.append("screenshots (%d of %d copied)" % (copied, len(SCREENSHOTS)))

    raw = os.path.join(work, "trailer_raw.avi")
    log = os.path.join(work, "trailer.log")
    if not args.no_trailer and not build_trailer(raw, log, os.path.join(out, "trailer.mp4")):
        failed.append("trailer.mp4")
    if not args.no_gif and not build_gif(raw, log, os.path.join(out, "gameplay.gif")):
        failed.append("gameplay.gif")

    cover_src = os.path.join(shots, "dungeon_aim.png")
    if not os.path.isfile(cover_src):
        cover_src = os.path.join(out, "screenshots", "03_infinite_dungeon.png")
    if not build_cover(cover_src, os.path.join(out, "cover.png")):
        failed.append("cover.png")
    if failed:
        print("itch_post: FAILED, missing: " + ", ".join(failed), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
