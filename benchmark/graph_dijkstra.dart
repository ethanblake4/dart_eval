import 'support/comparison.dart';

// Shortest-path routing via Dijkstra's algorithm with a binary min-heap.
// dart compile exe benchmark/graph_dijkstra.dart -o .dart_tool/graph_dijkstra.exe
// .dart_tool/graph_dijkstra.exe [queries] [samples]
const _source = r'''
class Edge {
  Edge(this.to, this.weight);
  final int to;
  final int weight;
}

class MinHeap {
  final List<int> nodes = <int>[];
  final List<int> dists = <int>[];

  bool get isNotEmpty => nodes.isNotEmpty;

  void push(int node, int dist) {
    nodes.add(node);
    dists.add(dist);
    var i = nodes.length - 1;
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (dists[parent] <= dist) break;
      nodes[i] = nodes[parent];
      dists[i] = dists[parent];
      i = parent;
    }
    nodes[i] = node;
    dists[i] = dist;
  }

  int popNode() {
    final top = nodes[0];
    final lastNode = nodes.removeLast();
    final lastDist = dists.removeLast();
    final n = nodes.length;
    if (n > 0) {
      var i = 0;
      while (true) {
        final left = (i << 1) + 1;
        if (left >= n) break;
        final right = left + 1;
        var smallest = left;
        if (right < n && dists[right] < dists[left]) {
          smallest = right;
        }
        if (lastDist <= dists[smallest]) break;
        nodes[i] = nodes[smallest];
        dists[i] = dists[smallest];
        i = smallest;
      }
      nodes[i] = lastNode;
      dists[i] = lastDist;
    }
    return top;
  }
}

int dijkstra(List<List<Edge>> graph, int source) {
  final n = graph.length;
  final inf = 1 << 30;
  final dist = List<int>.filled(n, inf);
  final visited = List<int>.filled(n, 0);
  dist[source] = 0;
  final heap = MinHeap();
  heap.push(source, 0);
  while (heap.isNotEmpty) {
    final u = heap.popNode();
    if (visited[u] != 0) continue;
    visited[u] = 1;
    final du = dist[u];
    final edges = graph[u];
    for (var i = 0; i < edges.length; i++) {
      final e = edges[i];
      final nd = du + e.weight;
      if (nd < dist[e.to]) {
        dist[e.to] = nd;
        heap.push(e.to, nd);
      }
    }
  }
  var total = 0;
  for (var i = 0; i < n; i++) {
    final d = dist[i];
    if (d < inf) total += d * (i + 1);
  }
  return total;
}

int main(int queries) {
  const n = 250;
  final graph = <List<Edge>>[];
  for (var i = 0; i < n; i++) {
    graph.add(<Edge>[]);
  }
  var seed = 135792468;
  int nextRand() {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return seed;
  }

  for (var u = 0; u < n; u++) {
    graph[u].add(Edge((u + 1) % n, 1 + (nextRand() % 20)));
    for (var k = 0; k < 5; k++) {
      final v = nextRand() % n;
      if (v != u) {
        graph[u].add(Edge(v, 1 + (nextRand() % 100)));
      }
    }
  }

  var checksum = 0;
  for (var q = 0; q < queries; q++) {
    checksum += dijkstra(graph, (q * 17) % n);
  }
  return checksum;
}
''';

void main(List<String> args) => runComparison(
  args,
  name: 'graph_dijkstra',
  source: _source,
  parameter: 'queries',
  unit: 'query',
  iterations: 200,
  warmupIterations: 5,
);
