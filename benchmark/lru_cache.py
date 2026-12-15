#!/usr/bin/env python3
"""Python counterpart of benchmark/lru_cache.dart."""

from support.comparison import run_comparison


class LruNode:
    __slots__ = ('key', 'value', 'prev', 'next')

    def __init__(self, key: str, value: int) -> None:
        self.key = key
        self.value = value
        self.prev = None
        self.next = None


class LruCache:
    __slots__ = ('capacity', 'map', 'head', 'tail', 'size')

    def __init__(self, capacity: int) -> None:
        self.capacity = capacity
        self.map = {}
        self.head = None
        self.tail = None
        self.size = 0

    def _move_to_front(self, node: LruNode) -> None:
        if node is self.head:
            return
        p = node.prev
        n = node.next
        if p is not None:
            p.next = n
        if n is not None:
            n.prev = p
        else:
            self.tail = p
        node.prev = None
        node.next = self.head
        h = self.head
        if h is not None:
            h.prev = node
        self.head = node
        if self.tail is None:
            self.tail = node

    def get(self, key: str) -> int:
        node = self.map.get(key)
        if node is None:
            return -1
        self._move_to_front(node)
        return node.value

    def put(self, key: str, value: int) -> None:
        existing = self.map.get(key)
        if existing is not None:
            existing.value = value
            self._move_to_front(existing)
            return
        node = LruNode(key, value)
        self.map[key] = node
        node.next = self.head
        h = self.head
        if h is not None:
            h.prev = node
        else:
            self.tail = node
        self.head = node
        self.size += 1

        if self.size > self.capacity:
            evict = self.tail
            if evict is not None:
                self.map.pop(evict.key, None)
                prev = evict.prev
                self.tail = prev
                if prev is not None:
                    prev.next = None
                else:
                    self.head = None
                evict.prev = None
                self.size -= 1


def main(ops: int) -> int:
    keys = [f'item_{i}' for i in range(256)]
    cache = LruCache(64)
    seed = 42
    checksum = 0
    for i in range(ops):
        seed = (seed * 1664525 + 1013904223) & 0x7fffffff
        idx = ((seed >> 4) % 48) if ((seed & 15) < 10) else ((seed >> 4) & 255)
        key = keys[idx]
        if (seed & 3) == 0:
            cache.put(key, i & 1023)
        else:
            v = cache.get(key)
            if v >= 0:
                checksum += v
            else:
                cache.put(key, (i * 7) & 1023)
                checksum += 1
    return checksum + cache.size


if __name__ == '__main__':
    run_comparison(
        'lru_cache', main, unit='op',
        iterations=60000, warmup_iterations=2000,
    )
