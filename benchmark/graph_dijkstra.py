from support.comparison import run_comparison


class Edge:
    __slots__ = ('to', 'weight')

    def __init__(self, to: int, weight: int) -> None:
        self.to = to
        self.weight = weight


class MinHeap:
    def __init__(self) -> None:
        self.nodes: list[int] = []
        self.dists: list[int] = []

    def push(self, node: int, dist: int) -> None:
        nodes = self.nodes
        dists = self.dists
        nodes.append(node)
        dists.append(dist)
        i = len(nodes) - 1
        while i > 0:
            parent = (i - 1) >> 1
            if dists[parent] <= dist:
                break
            nodes[i] = nodes[parent]
            dists[i] = dists[parent]
            i = parent
        nodes[i] = node
        dists[i] = dist

    def pop_node(self) -> int:
        nodes = self.nodes
        dists = self.dists
        top = nodes[0]
        last_node = nodes.pop()
        last_dist = dists.pop()
        n = len(nodes)
        if n > 0:
            i = 0
            while True:
                left = (i << 1) + 1
                if left >= n:
                    break
                right = left + 1
                smallest = left
                if right < n and dists[right] < dists[left]:
                    smallest = right
                if last_dist <= dists[smallest]:
                    break
                nodes[i] = nodes[smallest]
                dists[i] = dists[smallest]
                i = smallest
            nodes[i] = last_node
            dists[i] = last_dist
        return top


def dijkstra(graph: list[list[Edge]], source: int) -> int:
    n = len(graph)
    inf = 1 << 30
    dist = [inf] * n
    visited = [0] * n
    dist[source] = 0
    heap = MinHeap()
    heap.push(source, 0)
    while heap.nodes:
        u = heap.pop_node()
        if visited[u] != 0:
            continue
        visited[u] = 1
        du = dist[u]
        for e in graph[u]:
            nd = du + e.weight
            if nd < dist[e.to]:
                dist[e.to] = nd
                heap.push(e.to, nd)
    total = 0
    for i in range(n):
        d = dist[i]
        if d < inf:
            total += d * (i + 1)
    return total


def main(queries: int) -> int:
    n = 250
    graph: list[list[Edge]] = [[] for _ in range(n)]
    seed = 135792468

    def next_rand() -> int:
        nonlocal seed
        seed = (seed * 1103515245 + 12345) & 0x7fffffff
        return seed

    for u in range(n):
        graph[u].append(Edge((u + 1) % n, 1 + (next_rand() % 20)))
        for _ in range(5):
            v = next_rand() % n
            if v != u:
                graph[u].append(Edge(v, 1 + (next_rand() % 100)))

    checksum = 0
    for q in range(queries):
        checksum += dijkstra(graph, (q * 17) % n)
    return checksum


if __name__ == '__main__':
    run_comparison(
        'graph_dijkstra', main, unit='query',
        iterations=200, warmup_iterations=5,
    )
