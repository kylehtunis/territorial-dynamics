extends GdUnitTestSuite

const Support = preload("res://tests/support/td_test_support.gd")


func test_build_stores_in_edges_by_target_in_input_order() -> void:
	# Edges into node 2 appear in the input as 0, then 3, then 1.
	var graph: TdGraph = TdGraph.build(
		4,
		PackedInt32Array([0, 2, 3, 1, 0]),
		PackedInt32Array([2, 1, 2, 2, 3]),
		PackedFloat64Array([0.5, 1.0, 2.0, 3.0, 4.0]),
	)
	assert_object(graph).is_not_null()
	assert_int(graph.get_node_count()).is_equal(4)
	assert_int(graph.get_edge_count()).is_equal(5)
	assert_int(graph.get_in_degree(0)).is_equal(0)
	assert_int(graph.get_in_degree(1)).is_equal(1)
	assert_int(graph.get_in_degree(2)).is_equal(3)
	assert_int(graph.get_in_degree(3)).is_equal(1)
	assert_array(graph.get_in_sources(2)).is_equal(PackedInt32Array([0, 3, 1]))
	assert_array(graph.get_in_weights(2)).is_equal(PackedFloat64Array([0.5, 2.0, 3.0]))
	assert_array(graph.get_in_sources(0)).is_empty()


func test_build_allows_nodes_without_edges() -> void:
	var graph: TdGraph = TdGraph.build(3, PackedInt32Array(), PackedInt32Array(), PackedFloat64Array())
	assert_object(graph).is_not_null()
	assert_int(graph.get_node_count()).is_equal(3)
	assert_int(graph.get_edge_count()).is_equal(0)


func test_build_allows_both_directions_and_zero_weights() -> void:
	var graph: TdGraph = TdGraph.build(
		2, PackedInt32Array([0, 1]), PackedInt32Array([1, 0]), PackedFloat64Array([0.0, 2.5])
	)
	assert_object(graph).is_not_null()
	assert_array(graph.get_in_weights(1)).is_equal(PackedFloat64Array([0.0]))
	assert_array(graph.get_in_weights(0)).is_equal(PackedFloat64Array([2.5]))


func test_getters_return_copies() -> void:
	var graph: TdGraph = Support.graph_from(2, [Vector3(0, 1, 1.0)])
	var sources: PackedInt32Array = graph.get_in_sources(1)
	sources[0] = 1
	assert_array(graph.get_in_sources(1)).is_equal(PackedInt32Array([0]))


func test_build_rejects_node_count_below_one() -> void:
	await _assert_build_fails(
		0, [], [], [], "TdGraph.build: node_count must be at least 1, got 0"
	)


func test_build_rejects_arrays_of_different_lengths() -> void:
	await _assert_build_fails(
		3, [0, 1], [1], [1.0, 1.0],
		"TdGraph.build: sources, targets and weights must have the same length, got 2, 1 and 2"
	)
	await _assert_build_fails(
		3, [0], [1], [1.0, 1.0],
		"TdGraph.build: sources, targets and weights must have the same length, got 1, 1 and 2"
	)


func test_build_rejects_endpoints_out_of_range() -> void:
	await _assert_build_fails(3, [0, 3], [1, 0], [1.0, 1.0], "TdGraph.build: sources[1] = 3 is outside [0, 3)")
	await _assert_build_fails(3, [-1], [1], [1.0], "TdGraph.build: sources[0] = -1 is outside [0, 3)")
	await _assert_build_fails(3, [0], [7], [1.0], "TdGraph.build: targets[0] = 7 is outside [0, 3)")
	await _assert_build_fails(3, [0], [-2], [1.0], "TdGraph.build: targets[0] = -2 is outside [0, 3)")


func test_build_rejects_self_loops() -> void:
	await _assert_build_fails(3, [0, 1], [1, 1], [1.0, 1.0], "TdGraph.build: edge 1 is a self-loop on node 1")


func test_build_rejects_duplicate_edges() -> void:
	await _assert_build_fails(
		3, [0, 2, 0], [1, 1, 1], [1.0, 1.0, 0.5],
		"TdGraph.build: edge 2 duplicates an earlier edge from 0 to 1 (add their weights instead)"
	)


func test_build_rejects_negative_or_non_finite_weights() -> void:
	await _assert_build_fails(2, [0], [1], [-0.5], "TdGraph.build: weights[0] = -0.5 must be finite and >= 0")
	await _assert_build_fails(2, [0], [1], [INF], "TdGraph.build: weights[0] = inf must be finite and >= 0")
	await _assert_build_fails(2, [0], [1], [NAN], "TdGraph.build: weights[0] = nan must be finite and >= 0")


func test_getters_reject_nodes_out_of_range() -> void:
	var graph: TdGraph = Support.graph_from(2, [Vector3(0, 1, 1.0)])
	var results: Array = []
	await assert_error(func() -> void: results.append(graph.get_in_degree(2))) \
		.is_push_error("TdGraph.get_in_degree: node 2 is outside [0, 2)")
	await assert_error(func() -> void: results.append(graph.get_in_sources(-1))) \
		.is_push_error("TdGraph.get_in_sources: node -1 is outside [0, 2)")
	await assert_error(func() -> void: results.append(graph.get_in_weights(5))) \
		.is_push_error("TdGraph.get_in_weights: node 5 is outside [0, 2)")
	assert_int(results[0]).is_equal(-1)
	assert_array(results[1]).is_equal(PackedInt32Array())
	assert_array(results[2]).is_equal(PackedFloat64Array())


func _assert_build_fails(
	node_count: int, sources: Array, targets: Array, weights: Array, message: String
) -> void:
	var results: Array = []
	await assert_error(
		func() -> void: results.append(TdGraph.build(
			node_count, PackedInt32Array(sources), PackedInt32Array(targets), PackedFloat64Array(weights)
		))
	).is_push_error(message)
	assert_int(results.size()).is_equal(1)
	assert_object(results[0]).is_null()
