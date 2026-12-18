"""Fit photo 40 from the West Atrium centreline using a rectilinear lens.

Source https://www.bigsight.jp/organizer/download/img/img-index-40.jpg
Measurements are approximate. Scale to 1200 by 800 before marking pixels.
The columns define the symmetry axis. No correction for lens distortion.
"""
from math import atan, cos, degrees, radians, sin, sqrt, tan

# Absolute offset from x=8, height, z, horizontal pixel offset, pixel row.
LANDMARKS = [
    (22, 0, 129.3, 246, 498), (22, 0, 109.8, 454, 569),
    (22, 0, 104.8, 590, 615), (0, 0, 107.3, 0, 586),
    (0, 0, 99.1, 0, 707), (2.5, 0, 129.3, 31, 498),
    (2.32, 9.43, 128.4, 28, 401), (2.32, 6.39, 128.4, 28, 439),
    (20.4, 12.43, 127.7, 240, 365), (20.4, 15, 127.7, 240, 325),
]


def error(camera):
    height, z, focal, pitch = camera
    total = 0
    for x, h, depth, u, v in LANDMARKS:
        dz, dy = depth - z, h - height
        scale = focal / (dz * cos(pitch) + dy * sin(pitch))
        row = 400 + (dz * sin(pitch) - dy * cos(pitch)) * scale
        total += (x * scale - u) ** 2 + (row - v) ** 2
    return sqrt(total / len(LANDMARKS))


def fit():
    camera = [7.6, 86.7, 476, 0.03]
    for k in range(1000):
        for i, step in enumerate([0.05, 0.05, 1, 0.001]):
            options = [camera]
            for direction in (-1, 1):
                trial = camera.copy()
                trial[i] += direction * step * 0.994 ** k
                options.append(trial)
            camera = min(options, key=error)
    return camera


if __name__ == "__main__":
    previous = [8.15, 85.9, 400 / tan(radians(75 / 2)), 0.015]
    result = fit()
    print("Height, z, focal length in pixels, pitch in radians", result)
    print("Vertical field of view in degrees", degrees(2 * atan(400 / result[2])))
    print("Landmark RMS in pixels, original and fitted", error(previous), error(result))
