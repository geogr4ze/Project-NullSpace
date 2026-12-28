"""Verify the conservative half-visible enemy hull limits against the authored art.

Run from the repository root with Python 3, NumPy and Pillow.
The in-game implementation has no Python dependency.
"""
from pathlib import Path
import math
import re

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ANGLES = np.radians(np.arange(360))
DIRECTIONS = np.stack([np.cos(ANGLES), np.sin(ANGLES)], axis=1)


def sprite_cells(path: Path) -> tuple[np.ndarray, float]:
    """Return opaque native pixel centers in world units and their padded radius.

    Requires a centered, 32x32-block RGBA pixel-art sprite. Fail if artwork geometry
    changes, so the visibility limits must be recalculated instead of silently drifting.
    """
    alpha = np.array(Image.open(path).convert("RGBA"))[:, :, 3]
    height, width = alpha.shape
    blocks = alpha.reshape(height // 32, 32, width // 32, 32)
    assert np.all(blocks == blocks[:, 0:1, :, 0:1]), path
    assert np.all((alpha == 0) | (alpha == 255)), path
    y, x = np.where(blocks[:, 0, :, 0] > 0)
    points = np.stack([
        (x * 32 + 16 - width / 2) * 0.098,
        (y * 32 + 16 - height / 2) * 0.099,
    ], axis=1)
    # Include the full pixel, plus the maximum two-pixel-per-axis laser impact vibration.
    return points, math.hypot(32 * 0.098, 32 * 0.099) / 2 + math.hypot(2.0, 2.0)


def relay_cells(state: int) -> tuple[np.ndarray, float]:
    """Return procedural Harvester hull cells, including each prong configuration.

    Reconstruct the same mirrored rows/chambers as enemy7_visual.gd. Include the
    maximum axial firing shake and laser impact vibration in the visibility margin.
    """
    source = (ROOT / "scripts/visuals/enemy7_visual.gd").read_text()
    rows = re.findall(r'"([a-zA-Z.]+)"', source.split("const HULL_ROWS:")[1]
                      .split("const PALETTE:")[0])
    cells = set()
    for row, half in enumerate(rows):
        for x, symbol in enumerate(half):
            if symbol != ".":
                cells.update([(x, row - 18), (-x, row - 18)])
    offset = 2 if state == 1 else 0 if state == 2 else 1
    for side in (-1, 1):
        for step in range(7):
            x, y = side * (4 + offset + step // 3), -8 + step
            cells.update([(x, y), (x - side, y + 1)])
            if step > 2:
                cells.add((x - side * 2, y + 1))
    for x, y in [(-5, 1), (5, 1), (0, 9)]:
        cells.update((i, j) for i in range(x - 2, x + 3) for j in range(y, y + 7))
    points = np.array([(-(y + 0.5) * 3, x * 3) for x, y in cells])
    return points, math.hypot(3, 3) / 2 + math.hypot(2.0, 2.0) + 1.5


def dreadnaught_cells() -> tuple[np.ndarray, float]:
    """Return the union of the boss's authored opaque four-pixel hull rectangles."""
    source = (ROOT / "scripts/visuals/enemy8_visual.gd").read_text()
    rects = re.findall(r"Rect2i\((-?\d+), (-?\d+), (\d+), (\d+)\)",
                       source.split("const DARK")[0])
    cells = set()
    for raw in rects:
        x, y, w, h = map(int, raw)
        cells.update((i, j) for i in range(x, x+w) for j in range(y, y+h))
    points = np.array([(4*(x+0.5), 4*(y+0.5)) for x, y in cells])
    return points, math.hypot(4, 4) / 2 + math.hypot(2, 2)


def required_limits(frames: list[tuple[np.ndarray, float]]) -> tuple[int, int]:
    """Return safe integer side and diagonal distances for all frames and rotations.

    For each 5% loss budget from 0 to 50%, take the worst projection quantile.
    A half-degree angular padding makes the one-degree samples conservative.
    On two perpendicular edges, assign loss budgets totaling at most 50%; the
    maximum adjacent-budget sum yields a sufficient straight corner bevel.
    Full native pixel cells are counted, not just their centers.
    """
    quantiles = []
    for points, radius in frames:
        projections = np.sort(points @ DIRECTIONS.T, axis=0)[::-1]
        padding = radius + np.linalg.norm(points, axis=1).max() * math.pi / 360 + 0.01
        quantiles.append([
            projections[len(points) * index // 20].max() + padding
            for index in range(11)
        ])
    worst = np.max(quantiles, axis=0)
    return math.ceil(worst[-1]), math.ceil(max(worst[i] + worst[9 - i] for i in range(10)))


def main() -> None:
    """Verify the checked-in runtime constants; exit nonzero on any unsafe margin."""
    source = (ROOT / "scripts/combat/enemy_hull_bounds.gd").read_text()
    constants = [(int(a), int(b)) for a, b in re.findall(r"Vector2i\((\d+), (\d+)\)", source)]
    assert len(constants) == 8
    for enemy in range(1, 9):
        if enemy == 8:
            frames = [dreadnaught_cells()]
        elif enemy == 7:
            frames = [relay_cells(state) for state in range(3)]
        else:
            assets = ROOT / "assets/enemies"
            paths = sorted(assets.glob(f"enemy{enemy}_skin.png"))
            paths += sorted(assets.glob(f"enemy{enemy}/enemy{enemy}_skin_*.png"))
            frames = [sprite_cells(path) for path in paths]
        required = required_limits(frames)
        actual = constants[enemy - 1]
        assert all(a >= b for a, b in zip(actual, required)), (enemy, actual, required)
        print(f"Enemy {enemy}: certified side/corner limits {actual}, required {required}")


if __name__ == "__main__":
    main()
