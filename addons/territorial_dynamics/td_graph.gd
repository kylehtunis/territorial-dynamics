class_name TdGraph
extends RefCounted
## A directed, weighted graph stored by target: the in-edges of each node are
## contiguous, in the order they were given to [method build].
##
## An edge [code]j -> i[/code] with weight [code]w >= 0[/code] means node j
## influences node i's update. Build one with [method build]; a graph never
## changes after it is built.

# In-edges of node i occupy indices [_offsets[i], _offsets[i + 1]) of
# _sources and _weights. The model reads these directly for speed; host code
# should use the getters, which return copies.
var _node_count: int = 0
var _offsets: PackedInt32Array = PackedInt32Array()
var _sources: PackedInt32Array = PackedInt32Array()
var _weights: PackedFloat64Array = PackedFloat64Array()


## Builds a graph of [param node_count] nodes from a directed edge list given as
## parallel arrays: edge k goes from [code]sources[k][/code] to
## [code]targets[k][/code] with weight [code]weights[k][/code].
## [br][br]
## Rejects (with [method @GlobalScope.push_error] and a [code]null[/code]
## result) a node count below 1, arrays of different lengths, endpoints out of
## range, self-loops, duplicate edges, and weights that are negative or not
## finite. Within a node, in-edges keep the order they have in the input.
static func build(
	node_count: int,
	sources: PackedInt32Array,
	targets: PackedInt32Array,
	weights: PackedFloat64Array,
) -> TdGraph:
	if node_count < 1:
		push_error("TdGraph.build: node_count must be at least 1, got %d" % node_count)
		return null
	var edge_count: int = sources.size()
	if targets.size() != edge_count or weights.size() != edge_count:
		push_error(
			"TdGraph.build: sources, targets and weights must have the same length, got %d, %d and %d"
			% [edge_count, targets.size(), weights.size()]
		)
		return null
	var in_degree: PackedInt32Array = PackedInt32Array()
	in_degree.resize(node_count)
	for k: int in edge_count:
		var source: int = sources[k]
		var target: int = targets[k]
		if source < 0 or source >= node_count:
			push_error("TdGraph.build: sources[%d] = %d is outside [0, %d)" % [k, source, node_count])
			return null
		if target < 0 or target >= node_count:
			push_error("TdGraph.build: targets[%d] = %d is outside [0, %d)" % [k, target, node_count])
			return null
		if source == target:
			push_error("TdGraph.build: edge %d is a self-loop on node %d" % [k, source])
			return null
		var weight: float = weights[k]
		if not is_finite(weight) or weight < 0.0:
			push_error("TdGraph.build: weights[%d] = %s must be finite and >= 0" % [k, weight])
			return null
		in_degree[target] += 1

	var offsets: PackedInt32Array = PackedInt32Array()
	offsets.resize(node_count + 1)
	for i: int in node_count:
		offsets[i + 1] = offsets[i] + in_degree[i]

	# Counting sort by target keeps the input order within each target.
	var cursor: PackedInt32Array = offsets.duplicate()
	var sorted_sources: PackedInt32Array = PackedInt32Array()
	sorted_sources.resize(edge_count)
	var sorted_weights: PackedFloat64Array = PackedFloat64Array()
	sorted_weights.resize(edge_count)
	var original_index: PackedInt32Array = PackedInt32Array()
	original_index.resize(edge_count)
	for k: int in edge_count:
		var target: int = targets[k]
		var slot: int = cursor[target]
		sorted_sources[slot] = sources[k]
		sorted_weights[slot] = weights[k]
		original_index[slot] = k
		cursor[target] = slot + 1

	# Duplicate check: within each target, mark the sources already seen.
	var seen_at: PackedInt32Array = PackedInt32Array()
	seen_at.resize(node_count)
	seen_at.fill(-1)
	for i: int in node_count:
		for e: int in range(offsets[i], offsets[i + 1]):
			var source: int = sorted_sources[e]
			if seen_at[source] == i:
				push_error(
					"TdGraph.build: edge %d duplicates an earlier edge from %d to %d (add their weights instead)"
					% [original_index[e], source, i]
				)
				return null
			seen_at[source] = i

	var graph: TdGraph = TdGraph.new()
	graph._node_count = node_count
	graph._offsets = offsets
	graph._sources = sorted_sources
	graph._weights = sorted_weights
	return graph


## The number of nodes, N.
func get_node_count() -> int:
	return _node_count


## The total number of edges.
func get_edge_count() -> int:
	return _sources.size()


## The number of in-edges of [param node], or -1 (with an error) if
## [param node] is out of range.
func get_in_degree(node: int) -> int:
	if node < 0 or node >= _node_count:
		push_error("TdGraph.get_in_degree: node %d is outside [0, %d)" % [node, _node_count])
		return -1
	return _offsets[node + 1] - _offsets[node]


## The sources of the in-edges of [param node], in stored order. Empty (with an
## error) if [param node] is out of range.
func get_in_sources(node: int) -> PackedInt32Array:
	if node < 0 or node >= _node_count:
		push_error("TdGraph.get_in_sources: node %d is outside [0, %d)" % [node, _node_count])
		return PackedInt32Array()
	return _sources.slice(_offsets[node], _offsets[node + 1])


## The weights of the in-edges of [param node], in stored order (matching
## [method get_in_sources]). Empty (with an error) if [param node] is out of
## range.
func get_in_weights(node: int) -> PackedFloat64Array:
	if node < 0 or node >= _node_count:
		push_error("TdGraph.get_in_weights: node %d is outside [0, %d)" % [node, _node_count])
		return PackedFloat64Array()
	return _weights.slice(_offsets[node], _offsets[node + 1])
