#!/usr/bin/env python3
"""Python counterpart of benchmark/matrix_blur.dart."""

from support.comparison import run_comparison


def main(rounds: int) -> int:
    w = 48
    h = 48
    n = w * h
    src = [0.0] * n
    tmp = [0.0] * n
    dst = [0.0] * n

    for y in range(h):
        row = y * w
        for x in range(w):
            src[row + x] = ((x * 17 + y * 31) % 256) / 255.0

    checksum = 0
    for r in range(rounds):
        for y in range(h):
            row = y * w
            for x in range(2, w - 2):
                idx = row + x
                tmp[idx] = (
                    src[idx - 2]
                    + 4.0 * src[idx - 1]
                    + 6.0 * src[idx]
                    + 4.0 * src[idx + 1]
                    + src[idx + 2]
                ) * 0.0625

        for y in range(2, h - 2):
            row = y * w
            for x in range(2, w - 2):
                idx = row + x
                dst[idx] = (
                    tmp[idx - 2 * w]
                    + 4.0 * tmp[idx - w]
                    + 6.0 * tmp[idx]
                    + 4.0 * tmp[idx + w]
                    + tmp[idx + 2 * w]
                ) * 0.0625

        energy = 0.0
        for y in range(3, h - 3):
            row = y * w
            for x in range(3, w - 3):
                idx = row + x
                gx = (
                    -dst[idx - w - 1]
                    + dst[idx - w + 1]
                    - 2.0 * dst[idx - 1]
                    + 2.0 * dst[idx + 1]
                    - dst[idx + w - 1]
                    + dst[idx + w + 1]
                )
                gy = (
                    -dst[idx - w - 1]
                    - 2.0 * dst[idx - w]
                    - dst[idx - w + 1]
                    + dst[idx + w - 1]
                    + 2.0 * dst[idx + w]
                    + dst[idx + w + 1]
                )
                energy += gx * gx + gy * gy

        src[(r * 13) % n] = dst[(r * 29) % n]
        checksum += int(energy * 1000.0)
    return checksum


if __name__ == '__main__':
    run_comparison(
        'matrix_blur', main, unit='round',
        iterations=60, warmup_iterations=5,
    )
