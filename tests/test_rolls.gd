extends GdUnitTestSuite


func test_order_is_a_permutation_and_rolls_are_in_unit_interval() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	for node_count: int in [1, 2, 7, 50]:
		var rolls: TdRolls = TdRolls.draw(rng, node_count)
		assert_int(rolls.order.size()).is_equal(node_count)
		var sorted: PackedInt32Array = rolls.order.duplicate()
		sorted.sort()
		for i: int in node_count:
			assert_int(sorted[i]).is_equal(i)
		assert_int(rolls.update_rolls.size()).is_equal(node_count)
		assert_int(rolls.choice_rolls.size()).is_equal(node_count)
		for i: int in node_count:
			assert_bool(rolls.update_rolls[i] >= 0.0 and rolls.update_rolls[i] < 1.0).is_true()
			assert_bool(rolls.choice_rolls[i] >= 0.0 and rolls.choice_rolls[i] < 1.0).is_true()


func test_same_seed_gives_same_arrays() -> void:
	var a: RandomNumberGenerator = RandomNumberGenerator.new()
	var b: RandomNumberGenerator = RandomNumberGenerator.new()
	a.seed = 4242
	b.seed = 4242
	var first: TdRolls = TdRolls.draw(a, 30)
	var second: TdRolls = TdRolls.draw(b, 30)
	assert_array(first.order).is_equal(second.order)
	assert_array(first.update_rolls).is_equal(second.update_rolls)
	assert_array(first.choice_rolls).is_equal(second.choice_rolls)


func test_draws_follow_the_documented_sequence() -> void:
	var node_count: int = 25
	var helper_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	helper_rng.seed = 2024
	var rolls: TdRolls = TdRolls.draw(helper_rng, node_count)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2024
	var order: PackedInt32Array = PackedInt32Array()
	for i: int in node_count:
		order.append(i)
	for i: int in range(node_count - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap
	var update_rolls: PackedFloat64Array = PackedFloat64Array()
	for i: int in node_count:
		update_rolls.append(rng.randi() / 4294967296.0)
	var choice_rolls: PackedFloat64Array = PackedFloat64Array()
	for i: int in node_count:
		choice_rolls.append(rng.randi() / 4294967296.0)

	assert_array(rolls.order).is_equal(order)
	assert_array(rolls.update_rolls).is_equal(update_rolls)
	assert_array(rolls.choice_rolls).is_equal(choice_rolls)
	# Both generators are now at the same point in their streams.
	assert_int(helper_rng.randi()).is_equal(rng.randi())


func test_rejects_bad_input_with_empty_arrays() -> void:
	var results: Array[TdRolls] = []
	await assert_error(func() -> void: results.append(TdRolls.draw(null, 3))) \
		.is_push_error("TdRolls.draw: rng must not be null")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	await assert_error(func() -> void: results.append(TdRolls.draw(rng, 0))) \
		.is_push_error("TdRolls.draw: node_count must be at least 1, got 0")
	for result: TdRolls in results:
		assert_array(result.order).is_empty()
		assert_array(result.update_rolls).is_empty()
		assert_array(result.choice_rolls).is_empty()
