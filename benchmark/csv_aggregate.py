#!/usr/bin/env python3
"""Python counterpart of benchmark/csv_aggregate.dart."""

from support.comparison import run_comparison


class Stats:
    __slots__ = ('key', 'count', 'total_ms', 'max_ms', 'errors')

    def __init__(self, key: str) -> None:
        self.key = key
        self.count = 0
        self.total_ms = 0
        self.max_ms = 0
        self.errors = 0


def build_rows(n: int) -> list:
    services = ['auth', 'billing', 'search', 'feed', 'media', 'edge']
    regions = ['us-east', 'us-west', 'eu-west', 'ap-south']
    rows = []
    seed = 1337
    for _ in range(n):
        seed = (seed * 1103515245 + 12345) & 0x7fffffff
        svc = services[seed % len(services)]
        reg = regions[(seed >> 4) % len(regions)]
        status = 500 if ((seed >> 8) % 17 == 0) else 200
        latency = 5 + ((seed >> 11) % 240)
        b = 128 + ((seed >> 15) % 4096)
        rows.append(f'{svc},{reg},{status},{latency},{b}')
    return rows


def main(rounds: int) -> int:
    rows = build_rows(120)
    checksum = 0
    for _ in range(rounds):
        groups = {}
        for line in rows:
            c1 = line.find(',')
            c2 = line.find(',', c1 + 1)
            c3 = line.find(',', c2 + 1)
            c4 = line.find(',', c3 + 1)
            key = line[:c2]
            status = int(line[c2 + 1:c3])
            latency = int(line[c3 + 1:c4])

            s = groups.get(key)
            if s is None:
                s = Stats(key)
                groups[key] = s
            s.count += 1
            s.total_ms += latency
            if latency > s.max_ms:
                s.max_ms = latency
            if status >= 500:
                s.errors += 1

        lst = list(groups.values())
        lst.sort(key=lambda s: (-s.total_ms, s.key))

        limit = 5 if len(lst) >= 5 else len(lst)
        for j in range(limit):
            s = lst[j]
            checksum += s.total_ms + s.max_ms * 3 + s.errors * 17 + s.count
    return checksum


if __name__ == '__main__':
    run_comparison(
        'csv_aggregate', main, unit='round',
        iterations=400, warmup_iterations=20,
    )
