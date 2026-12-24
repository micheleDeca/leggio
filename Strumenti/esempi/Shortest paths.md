# Shortest paths

## 🗺️ The problem

A graph has **nodes** and **edges**, and each edge has a weight: a distance, a time, a price. The shortest path from $s$ to $t$ is the one with the smallest total weight, not the one with the fewest edges.

$$d(s, t) = \min_{p \,:\, s \leadsto t} \sum_{(u, v) \in p} w(u, v)$$

Every part of a shortest path is itself a shortest path. This property, called **optimal substructure**, is what makes all the algorithms below work.

## 🌊 Breadth-first search

If all the edges weigh the same, breadth-first search is enough. It visits the nodes in layers: first the neighbours of the source, then the neighbours of the neighbours, and so on.

- It uses a **queue**: first in, first out.
- The first time it reaches a node, it has found the shortest way there.
- It takes $O(V + E)$ time, because it looks at every node and every edge once.

<aside>
⚠️ With different weights this is no longer true: a path with more edges can be cheaper than a direct one.
</aside>

## 🧭 Dijkstra's algorithm

Dijkstra keeps a tentative distance for every node and always picks the closest one that has not been settled yet. Then it **relaxes** the edges that leave it:

$$d(v) \leftarrow \min\bigl(d(v),\; d(u) + w(u, v)\bigr)$$

Once a node is settled its distance never changes. This is only true if no weight is negative: a negative edge found later could make a settled node closer.

```python
import heapq

def dijkstra(graph, source):
    dist, queue = {source: 0}, [(0, source)]
    while queue:
        d, u = heapq.heappop(queue)
        if d > dist[u]:
            continue                      # an old entry: skip it
        for v, w in graph[u]:
            if d + w < dist.get(v, float("inf")):
                dist[v] = d + w
                heapq.heappush(queue, (dist[v], v))
    return dist
```

With a binary heap it takes $O((V + E) \log V)$ time.

## 🔁 Bellman-Ford

Bellman-Ford accepts negative weights. It relaxes **every** edge, $V - 1$ times: a shortest path has at most $V - 1$ edges, so that is always enough.

If one more round still improves something, the graph contains a **negative cycle**: going around it forever lowers the total, and a shortest path does not exist.

## ⚖️ Which one to use

| Algorithm | Weights | Time |
| --- | --- | --- |
| Breadth-first search | all equal | $O(V + E)$ |
| Dijkstra | not negative | $O((V + E) \log V)$ |
| Bellman-Ford | any, no negative cycles | $O(V \cdot E)$ |

<aside>
🎯 **Exam one-liner:** Dijkstra is greedy and trusts the closest node, Bellman-Ford trusts nobody and checks every edge again.
</aside>
