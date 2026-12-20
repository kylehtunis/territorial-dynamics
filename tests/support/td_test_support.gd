extends RefCounted
## Shared helpers for the test suites: small graphs, random cases, and the
## check that a call pushes an error and returns its documented failure value.


## A graph from (source, target, weight) triples.
static func graph_from(node_count: int, edges: Array[Vector3]) -> TdGraph:
	var sources: PackedInt32Array = PackedInt32Array()
	var targets: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat64Array = PackedFloat64Array()
	for edge: Vector3 in edges:
		sources.append(int(edge.x))
		targets.append(int(edge.y))
		weights.append(edge.z)
	return TdGraph.build(node_count, sources, targets, weights)


## A random directed graph: each ordered pair (j, i), j != i, is an edge with
## probability [param density], with a weight in [0.1, 2].
static func random_graph(rng: RandomNumberGenerator, node_count: int, density: float) -> TdGraph:
	var sources: PackedInt32Array = PackedInt32Array()
	var targets: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat64Array = PackedFloat64Array()
	for i: int in node_count:
		for j: int in node_count:
			if j != i and rng.randf() < density:
				sources.append(j)
				targets.append(i)
				weights.append(rng.randf_range(0.1, 2.0))
	return TdGraph.build(node_count, sources, targets, weights)


static func random_states(rng: RandomNumberGenerator, node_count: int, faction_count: int) -> PackedInt32Array:
	var states: PackedInt32Array = PackedInt32Array()
	states.resize(node_count)
	for i: int in node_count:
		states[i] = rng.randi_range(0, 2 * faction_count)
	return states


static func random_values(rng: RandomNumberGenerator, count: int, low: float, high: float) -> PackedFloat64Array:
	var values: PackedFloat64Array = PackedFloat64Array()
	values.resize(count)
	for k: int in count:
		values[k] = rng.randf_range(low, high)
	return values


static func filled(count: int, value: float) -> PackedFloat64Array:
	var values: PackedFloat64Array = PackedFloat64Array()
	values.resize(count)
	values.fill(value)
	return values


static func identity_order(node_count: int) -> PackedInt32Array:
	var order: PackedInt32Array = PackedInt32Array()
	order.resize(node_count)
	for i: int in node_count:
		order[i] = i
	return order


## The largest absolute difference between two equally long arrays (INF if
## their lengths differ).
static func max_difference(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	if a.size() != b.size():
		return INF
	var worst: float = 0.0
	for k: int in a.size():
		worst = maxf(worst, absf(a[k] - b[k]))
	return worst
