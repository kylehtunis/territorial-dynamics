extends GdUnitTestSuite


func test_layout_puts_factionless_first_then_strong_and_weak_per_faction() -> void:
	assert_int(TdState.FACTIONLESS).is_equal(0)
	assert_int(TdState.make(3, 0, true)).is_equal(1)
	assert_int(TdState.make(3, 0, false)).is_equal(2)
	assert_int(TdState.make(3, 1, true)).is_equal(3)
	assert_int(TdState.make(3, 1, false)).is_equal(4)
	assert_int(TdState.make(3, 2, true)).is_equal(5)
	assert_int(TdState.make(3, 2, false)).is_equal(6)


func test_inspection_round_trips_make() -> void:
	for faction_count: int in range(1, 5):
		for faction: int in faction_count:
			for strong: bool in [true, false]:
				var state: int = TdState.make(faction_count, faction, strong)
				assert_int(TdState.faction_of(faction_count, state)).is_equal(faction)
				assert_bool(TdState.is_strong(faction_count, state)).is_equal(strong)
				assert_bool(TdState.is_weak(faction_count, state)).is_equal(not strong)


func test_factionless_has_no_faction_and_no_strength() -> void:
	assert_int(TdState.faction_of(2, TdState.FACTIONLESS)).is_equal(-1)
	assert_bool(TdState.is_strong(2, TdState.FACTIONLESS)).is_false()
	assert_bool(TdState.is_weak(2, TdState.FACTIONLESS)).is_false()


func test_candidates() -> void:
	assert_int(TdState.candidate_count(1)).is_equal(3)
	assert_int(TdState.candidate_count(4)).is_equal(9)
	assert_array(TdState.candidate_order(2)).is_equal(PackedInt32Array([0, 1, 2, 3, 4]))


func test_rejects_faction_count_below_one() -> void:
	var results: Array = []
	var message: String = "TdState.%s: faction_count must be at least 1, got 0"
	await assert_error(func() -> void: results.append(TdState.make(0, 0, true))) \
		.is_push_error(message % "make")
	await assert_error(func() -> void: results.append(TdState.faction_of(0, 0))) \
		.is_push_error(message % "faction_of")
	await assert_error(func() -> void: results.append(TdState.is_strong(0, 1))) \
		.is_push_error(message % "is_strong")
	await assert_error(func() -> void: results.append(TdState.is_weak(0, 2))) \
		.is_push_error(message % "is_weak")
	await assert_error(func() -> void: results.append(TdState.candidate_count(0))) \
		.is_push_error(message % "candidate_count")
	await assert_error(func() -> void: results.append(TdState.candidate_order(-1))) \
		.is_push_error("TdState.candidate_order: faction_count must be at least 1, got -1")
	assert_array(results).is_equal([-1, -1, false, false, -1, PackedInt32Array()])


func test_make_rejects_faction_out_of_range() -> void:
	var results: Array = []
	await assert_error(func() -> void: results.append(TdState.make(2, 2, true))) \
		.is_push_error("TdState.make: faction 2 is outside [0, 2)")
	await assert_error(func() -> void: results.append(TdState.make(2, -1, false))) \
		.is_push_error("TdState.make: faction -1 is outside [0, 2)")
	assert_array(results).is_equal([-1, -1])


func test_inspection_rejects_state_out_of_range() -> void:
	var results: Array = []
	await assert_error(func() -> void: results.append(TdState.faction_of(2, 5))) \
		.is_push_error("TdState.faction_of: state 5 is outside [0, 5)")
	await assert_error(func() -> void: results.append(TdState.is_strong(2, -1))) \
		.is_push_error("TdState.is_strong: state -1 is outside [0, 5)")
	await assert_error(func() -> void: results.append(TdState.is_weak(1, 3))) \
		.is_push_error("TdState.is_weak: state 3 is outside [0, 3)")
	assert_array(results).is_equal([-1, false, false])
