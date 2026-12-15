import 'support/comparison.dart';

// O(1) doubly-linked-list + Map<String, LruNode> LRU cache with promotions,
// hits, misses, and tail evictions.
// dart compile exe benchmark/lru_cache.dart -o .dart_tool/lru_cache.exe
// .dart_tool/lru_cache.exe [ops] [samples]
const _source = r'''
class LruNode {
  LruNode(this.key, this.value);
  final String key;
  int value;
  LruNode? prev;
  LruNode? next;
}

class LruCache {
  LruCache(this.capacity);
  final int capacity;
  final Map<String, LruNode> map = <String, LruNode>{};
  LruNode? head;
  LruNode? tail;
  int size = 0;

  void _moveToFront(LruNode node) {
    if (identical(node, head)) return;
    final p = node.prev;
    final n = node.next;
    if (p != null) p.next = n;
    if (n != null) {
      n.prev = p;
    } else {
      tail = p;
    }
    node.prev = null;
    node.next = head;
    final h = head;
    if (h != null) h.prev = node;
    head = node;
    if (tail == null) tail = node;
  }

  int get(String key) {
    final node = map[key];
    if (node == null) return -1;
    _moveToFront(node);
    return node.value;
  }

  void put(String key, int value) {
    final existing = map[key];
    if (existing != null) {
      existing.value = value;
      _moveToFront(existing);
      return;
    }
    final node = LruNode(key, value);
    map[key] = node;
    node.next = head;
    final h = head;
    if (h != null) {
      h.prev = node;
    } else {
      tail = node;
    }
    head = node;
    size += 1;

    if (size > capacity) {
      final evict = tail;
      if (evict != null) {
        map.remove(evict.key);
        final prev = evict.prev;
        tail = prev;
        if (prev != null) {
          prev.next = null;
        } else {
          head = null;
        }
        evict.prev = null;
        size -= 1;
      }
    }
  }
}

int main(int ops) {
  final keys = <String>[];
  for (var i = 0; i < 256; i++) {
    keys.add('item_$i');
  }
  final cache = LruCache(64);
  var seed = 42;
  var checksum = 0;
  for (var i = 0; i < ops; i++) {
    seed = (seed * 1664525 + 1013904223) & 0x7fffffff;
    // Skewed locality: 65% hot range [0..47], 35% cold range [0..255]
    final idx = ((seed & 15) < 10) ? ((seed >> 4) % 48) : ((seed >> 4) & 255);
    final key = keys[idx];
    if ((seed & 3) == 0) {
      cache.put(key, i & 1023);
    } else {
      final v = cache.get(key);
      if (v >= 0) {
        checksum += v;
      } else {
        cache.put(key, (i * 7) & 1023);
        checksum += 1;
      }
    }
  }
  return checksum + cache.size;
}
''';

void main(List<String> args) => runComparison(
  args,
  name: 'lru_cache',
  source: _source,
  parameter: 'ops',
  unit: 'op',
  iterations: 60000,
  warmupIterations: 2000,
);
