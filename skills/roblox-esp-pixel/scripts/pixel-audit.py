"""Pixel audit for ESP boxes in a lossless screenshot, from roblox-esp-skills.

    python capture.py shot.png
    python pixel-audit.py shot.png --color 255,0,255 [--marked out.png]

Before capturing, give the box inline a key color nothing else on screen uses (magenta by default)
and turn chams and box fill off, so the inline and its outline sit on the map. The audit then finds
every box drawn in that color and checks, per box:

  inline      every pixel of the stroke (--inline px) is exactly the key color: no gap, no soft pixel
  outline     the bands just outside and just inside (--outline px each) are pure black (0, 0, 0):
              a gray pixel fails
  thickness   no key-colored pixel off the ring (a 2 px or doubled edge fails)
  sides       left and right sides the same length, top and bottom the same length
  corners     for corner boxes: the 8 arms, opposite arms the same length
  bar         when a health bar sits left of the box: its black background is as tall as the outline

Boxes that touch another box or the screen edge are reported as skipped, not failed.
Exit code 1 when any audited box fails. --marked writes a copy with failed pixels in red.
"""
import argparse
import sys
from collections import deque

import numpy as np
from PIL import Image

BLACK = (0, 0, 0)


def parse_color(text):
    parts = [int(p) for p in text.split(",")]
    if len(parts) != 3:
        raise argparse.ArgumentTypeError("color is r,g,b")
    return tuple(parts)


def components(mask):
    """8-connected components of a boolean mask: list of arrays of (y, x)."""
    seen = np.zeros(mask.shape, dtype=bool)
    h, w = mask.shape
    out = []
    ys, xs = np.nonzero(mask)
    for sy, sx in zip(ys, xs):
        if seen[sy, sx]:
            continue
        queue = deque([(sy, sx)])
        seen[sy, sx] = True
        pixels = []
        while queue:
            y, x = queue.popleft()
            pixels.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        queue.append((ny, nx))
        out.append(np.array(pixels))
    return out


def ring(x0, y0, x1, y1):
    """Pixels of the 1 px rectangle outline from (x0, y0) to (x1, y1), inclusive."""
    pts = set()
    for x in range(x0, x1 + 1):
        pts.add((y0, x))
        pts.add((y1, x))
    for y in range(y0, y1 + 1):
        pts.add((y, x0))
        pts.add((y, x1))
    return pts


def band(x0, y0, x1, y1, width):
    """Pixels within `width` px inside the edges of the rectangle (x0, y0)-(x1, y1), inclusive."""
    pts = set()
    for i in range(width):
        if x1 - i < x0 + i or y1 - i < y0 + i:
            break
        pts |= ring(x0 + i, y0 + i, x1 - i, y1 - i)
    return pts


def is_black(px):
    return px[0] == 0 and px[1] == 0 and px[2] == 0


def run_lengths(line_mask):
    """Lengths of the runs of True from each end of a 1D mask."""
    n = len(line_mask)
    start = 0
    while start < n and line_mask[start]:
        start += 1
    end = 0
    while end < n and line_mask[n - 1 - end]:
        end += 1
    return start, end


def audit_box(img, exact, comp, key, inline_w=1, side=1):
    h, w = exact.shape
    ys, xs = comp[:, 0], comp[:, 1]
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
    report = {"rect": (x0, y0, x1 - x0 + 1, y1 - y0 + 1), "problems": [], "bad": set()}
    if x0 < 3 or y0 < 3 or x1 > w - 4 or y1 > h - 4:
        report["skip"] = "touches the screen edge"
        return report

    inline = band(x0, y0, x1, y1, inline_w)
    # a corner box has its four corners and nothing at the middle of each side
    mids = [(y0, (x0 + x1) // 2), (y1, (x0 + x1) // 2), ((y0 + y1) // 2, x0), ((y0 + y1) // 2, x1)]
    corners = [(y0, x0), (y0, x1), (y1, x0), (y1, x1)]
    candidate = set(map(tuple, comp))
    corner = all(c in candidate for c in corners) and not any(m in candidate for m in mids)
    report["kind"] = "corner" if corner else "full"

    comp_set = set(map(tuple, comp))
    extra = comp_set - inline
    def near_ring(p):
        y, x = p
        inside_x, inside_y = x0 - 2 <= x <= x1 + 2, y0 - 2 <= y <= y1 + 2
        return inside_x and inside_y and (x <= x0 + 2 or x >= x1 - 2 or y <= y0 + 2 or y >= y1 - 2)

    far = [p for p in extra if not near_ring(p)]  # a thick edge stays by the ring; a second box does not
    if len(far) > len(inline) * 0.1:
        report["skip"] = "several boxes overlap into one shape"
        return report
    if extra:
        report["problems"].append(f"{len(extra)} key-colored px off the {inline_w} px stroke (thick or doubled edge)")
        report["bad"] |= extra

    if not corner:
        soft = [p for p in inline if not exact[p]]
        if soft:
            report["problems"].append(f"{len(soft)} inline px missing or blended")
            report["bad"] |= set(soft)
        outer = band(x0 - side, y0 - side, x1 + side, y1 + side, side)
        inner = band(x0 + inline_w, y0 + inline_w, x1 - inline_w, y1 - inline_w, side)
        for name, pts in (("outer outline", outer), ("inner outline", inner)):
            gray = [p for p in pts if not is_black(img[p])]
            if gray:
                worst = max(int(img[p].max()) for p in gray)
                report["problems"].append(f"{len(gray)} {name} px not pure black (brightest {worst})")
                report["bad"] |= set(gray)
        left = int(exact[y0:y1 + 1, x0].sum())
        right = int(exact[y0:y1 + 1, x1].sum())
        top = int(exact[y0, x0:x1 + 1].sum())
        bottom = int(exact[y1, x0:x1 + 1].sum())
        if left != right:
            report["problems"].append(f"left side {left} px, right side {right} px")
        if top != bottom:
            report["problems"].append(f"top side {top} px, bottom side {bottom} px")
    else:
        top_l, top_r = run_lengths(exact[y0, x0:x1 + 1])
        bot_l, bot_r = run_lengths(exact[y1, x0:x1 + 1])
        left_t, left_b = run_lengths(exact[y0:y1 + 1, x0])
        right_t, right_b = run_lengths(exact[y0:y1 + 1, x1])
        horizontal = {top_l, top_r, bot_l, bot_r}
        vertical = {left_t, left_b, right_t, right_b}
        report["arms"] = {"horizontal": sorted(horizontal), "vertical": sorted(vertical)}
        if len(horizontal) > 1:
            report["problems"].append(f"horizontal arms differ: {top_l} {top_r} {bot_l} {bot_r}")
        if len(vertical) > 1:
            report["problems"].append(f"vertical arms differ: {left_t} {left_b} {right_t} {right_b}")
        if 0 in horizontal or 0 in vertical:
            report["problems"].append("a corner arm is missing")
        # each arm pixel needs black on both sides of the stroke, and black past each arm's end
        arm_px = [p for p in inline if exact[p]]
        gray = set()
        for y, x in arm_px:
            for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= ny < h and 0 <= nx < w and not exact[ny, nx] and not is_black(img[ny, nx]):
                    gray.add((ny, nx))
        if gray:
            report["problems"].append(f"{len(gray)} px around the arms not pure black")
            report["bad"] |= gray

    # health bar: a black column block left of the box, as tall as the outline
    bar_x = None
    for x in range(x0 - side - 2, max(x0 - side - 12, 0), -1):
        column = img[y0 - side:y1 + side + 1, x]
        if all(is_black(px) for px in column[[0, -1]]):
            bar_x = x
            break
    if bar_x is not None:
        col = img[:, bar_x]
        top = y0 - side
        while top > 0 and is_black(col[top - 1]):
            top -= 1
        bottom = y1 + side
        while bottom < h - 1 and is_black(col[bottom + 1]):
            bottom += 1
        if top != y0 - side or bottom != y1 + side:
            report["problems"].append(
                f"health bar outline spans y {top}..{bottom}, box outline spans {y0 - side}..{y1 + side}"
            )
    return report


def corner_piece(comp):
    """A corner box arm pair is an L: 3 of its bounding box corners set. Returns TL, TR, BL, BR or None."""
    ys, xs = comp[:, 0], comp[:, 1]
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    if x1 - x0 < 1 or y1 - y0 < 1:
        return None
    pts = set(map(tuple, comp))
    tl, tr, bl, br = (y0, x0) in pts, (y0, x1) in pts, (y1, x0) in pts, (y1, x1) in pts
    if tl and tr and bl and br:
        return None
    if tl and tr and bl:
        return "TL"
    if tl and tr and br:
        return "TR"
    if tl and bl and br:
        return "BL"
    if tr and bl and br:
        return "BR"
    return None


def group_corners(pieces):
    """Four L pieces whose outer edges line up form one corner box: return their union per box."""
    def bbox(c):
        return c[:, 1].min(), c[:, 0].min(), c[:, 1].max(), c[:, 0].max()

    by_kind = {"TL": [], "TR": [], "BL": [], "BR": []}
    for kind, comp in pieces:
        by_kind[kind].append(comp)
    boxes = []
    for tl in by_kind["TL"]:
        x0, y0, _, _ = bbox(tl)
        tr = next((c for c in by_kind["TR"] if bbox(c)[1] == y0 and bbox(c)[2] > x0), None)
        bl = next((c for c in by_kind["BL"] if bbox(c)[0] == x0 and bbox(c)[3] > y0), None)
        if tr is None or bl is None:
            continue
        x1, y1 = bbox(tr)[2], bbox(bl)[3]
        br = next((c for c in by_kind["BR"] if bbox(c)[2] == x1 and bbox(c)[3] == y1), None)
        if br is None:
            continue
        boxes.append(np.concatenate([tl, tr, bl, br]))
    return boxes


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("image")
    parser.add_argument("--color", type=parse_color, default=(255, 0, 255), help="inline key color r,g,b")
    parser.add_argument("--min", type=int, default=6, help="smallest box side to audit, px")
    parser.add_argument("--inline", type=int, default=1, help="inline stroke width, px (Box.Thickness)")
    parser.add_argument("--outline", type=int, default=1, help="black outline px on each side (Box.OutlineWidth)")
    parser.add_argument("--marked", help="write a copy with failed pixels in red")
    args = parser.parse_args()

    img = np.array(Image.open(args.image).convert("RGB")).astype(np.int16)
    key = np.array(args.color, dtype=np.int16)
    exact = np.all(img == key, axis=2)
    # candidates: the key color at any strength, blended over black or the map (a half-pixel box
    # draws a 2 px stroke at half intensity): close to the line from black to the key color
    k = key.astype(np.float32)
    f = img.astype(np.float32)
    strength = (f @ k) / float(k @ k)
    residual = np.linalg.norm(f - strength[..., None] * k, axis=2)
    near = (strength > 0.3) & (residual < 45)

    comps = [c for c in components(near) if len(c) >= 8]
    boxes, pieces = [], []
    for comp in comps:
        kind = corner_piece(comp)
        if kind:
            pieces.append((kind, comp))
            continue
        ys, xs = comp[:, 0], comp[:, 1]
        if xs.max() - xs.min() + 1 >= args.min and ys.max() - ys.min() + 1 >= args.min:
            boxes.append(comp)
    boxes += group_corners(pieces)

    rects = []
    for comp in boxes:
        rects.append((comp[:, 1].min(), comp[:, 0].min(), comp[:, 1].max(), comp[:, 0].max()))

    failed = audited = skipped = 0
    marked = img.copy().astype(np.uint8) if args.marked else None
    for i, comp in enumerate(boxes):
        x0, y0, x1, y1 = rects[i]
        overlap = any(
            j != i and not (x1 + 3 < a or b + 3 < x0 or y1 + 3 < c or d + 3 < y0)
            for j, (a, c, b, d) in enumerate(rects)
        )
        if overlap:
            skipped += 1
            print(f"box at {x0},{y0} {x1 - x0 + 1}x{y1 - y0 + 1}: skipped, overlaps another box")
            continue
        r = audit_box(img, exact, comp, key, args.inline, args.outline)
        if "skip" in r:
            skipped += 1
            print(f"box at {r['rect'][0]},{r['rect'][1]} {r['rect'][2]}x{r['rect'][3]}: skipped, {r['skip']}")
            continue
        audited += 1
        x, y, w, h = r["rect"]
        extra = f" arms {r['arms']}" if "arms" in r else ""
        if r["problems"]:
            failed += 1
            print(f"FAIL {r['kind']} box at {x},{y} {w}x{h}{extra}")
            for p in r["problems"]:
                print(f"     - {p}")
            if marked is not None:
                for py, px in r["bad"]:
                    marked[py, px] = (255, 0, 0)
        else:
            print(f"ok   {r['kind']} box at {x},{y} {w}x{h}{extra}")

    print(f"{audited} audited, {failed} failed, {skipped} skipped")
    if marked is not None:
        Image.fromarray(marked).save(args.marked)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
