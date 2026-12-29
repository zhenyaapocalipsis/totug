extends SceneTree

const Bank = preload("res://net/board_fixed_bank.gd")
const Builder = Bank.Builder
const Prepared = Builder.Prepared
const Alignment = Prepared.Optimizer.RingAlignment
const LEFT = ["c_n1:C3_route0", "corner180:B3_route3"]
const RIGHT = ["c_s1:C1_route1", "c_s1:C1_route3"]

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bank := Bank.new()
	if bank.error != "":
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var output := args[0] if not args.is_empty() else ""
	var fingerprint := Builder.fingerprint()
	var count := 0
	for players: int in [2, 4]:
		for row: Dictionary in bank.entries[players]:
			var state := GameSetup.new_game(GameScreen.player_ids_for(players), int(row.seed))
			bank.result = {}
			bank.load_entry(row, state)
			_check(not bank.result.is_empty(), "Load original " + String(row.file))
			if bank.result.is_empty():
				continue
			if int(row.seed) == 796129922:
				var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
					"res://../../tools/board/fixtures/pre_c8/4_796129922.json"))
				_a3_regression(state, fixture, fingerprint)
			if not output.is_empty():
				_run_board(state, row, bank.result, fingerprint, output)
				count += 1
	print("RING ALIGNMENT CONTRACT bank_runs=", count, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _a3_regression(state: GameState, bank_entry: Dictionary, fingerprint: String) -> void:
	var entry := bank_entry.duplicate(true)
	var source: Dictionary = entry.schematic
	_restore_ring(source, LEFT[0], 0, 267)
	_restore_ring(source, LEFT[1], 0, 270)
	_restore_ring(source, RIGHT[0], 1, 61)
	source.erase("prepared_optimization")
	var original := JSON.stringify(source)
	var before := Prepared.Strict.score(source)
	_check(Builder.validate(state, source), "A3 starting geometry passes every rule")
	_check(not _both_aligned(source), "A3 fixture starts with both pairs offset")
	_check(Alignment.improve(source, func(_value): return true, func(): return true).is_empty(), "Cancellation preserves A3")

	var longer := source.duplicate(true)
	_restore_ring(longer, RIGHT[0], 1, 62)
	_restore_ring(longer, RIGHT[1], 1, 62)
	_check(Prepared.Strict.score(longer)[4] == before[4] + 1 and Builder.validate(state, longer),
		"The midpoint of the right pair is valid but adds a pixel of road")
	var accepts_midpoint: Callable = func(value: Dictionary) -> bool:
		return value.rings[RIGHT[0]][1] == 62 and value.rings[RIGHT[1]][1] == 62
	var midpoint := Alignment.improve(source, accepts_midpoint, func(): return false)
	_check(midpoint.is_empty(), "Alignment rejects the longer midpoint")

	var result := _optimize(state, entry, fingerprint)
	_check(not result.is_empty(), "A3 completes in the ordinary optimizer")
	if result.is_empty():
		return
	var candidate: Dictionary = result.schematic
	var proof: Dictionary = candidate.prepared_optimization
	_check(_both_aligned(candidate), "Both A3 pairs align in the decoded result")
	for id: String in source.sites:
		if id == "corner0:B2_site1" and Prepared.Zones.vrith_beside_lolth(candidate, "corner0"):
			continue
		_check(Prepared.same_value(candidate.sites[id], source.sites[id]), "A3 preserves the city frame and slots of " + id)
	_check(Prepared.same_value(candidate.trace_ends, source.trace_ends), "A3 keeps the native graph")
	_check(proof.operations.any(func(item): return item.stage == "ring_alignment"), "The ordinary optimizer records the alignment pass")
	_check(proof.after[3] <= before[3] and proof.after[4] <= before[4], "A3 does not gain turns or road length")
	_check(JSON.stringify(source) == original, "Optimization preserves the input dictionary")
	print("A3 RESTORED PAIRS ", source.rings[LEFT[0]], " ", source.rings[LEFT[1]], " -> ",
		candidate.rings[LEFT[0]], " ", candidate.rings[LEFT[1]], "; ",
		source.rings[RIGHT[0]], " ", source.rings[RIGHT[1]], " -> ",
		candidate.rings[RIGHT[0]], " ", candidate.rings[RIGHT[1]])


func _run_board(state: GameState, row: Dictionary, entry: Dictionary, fingerprint: String, output: String) -> void:
	var result := _optimize(state, entry, fingerprint)
	_check(not result.is_empty(), "Bank optimization completes " + String(row.file))
	if result.is_empty():
		return
	var before: Dictionary = entry.schematic
	var after: Dictionary = result.schematic
	var proof: Dictionary = after.prepared_optimization
	var added := _new_pairs(before, after)
	var previous_score := Prepared.Strict.score(before)
	_check(after.trace_ends == before.trace_ends, "Native graph preserved " + String(row.file))
	_check(proof.after[3] <= previous_score[3] and proof.after[4] <= previous_score[4],
		"Bank result keeps both bounds " + String(row.file))
	var report := {"players": int(row.players), "center": row.center, "seed": int(row.seed),
		"before": previous_score, "after": proof.after, "new_pairs": added,
		"existing_pairs": Alignment.aligned_pairs(before).size(),
		"final_pairs": Alignment.aligned_pairs(after).size()}
	for operation: Dictionary in proof.operations:
		if operation.stage == "ring_alignment":
			_check(operation.after[3] <= operation.before[3] and operation.after[4] <= operation.before[4],
				"Alignment operation keeps both bounds " + String(row.file))
	report.operations = proof.operations
	if not added.is_empty() or not Prepared.same_value(previous_score, proof.after):
		var filename := "%dp_%s_%d_ring_aligned.json" % [int(row.players), row.center, int(row.seed)]
		var file := FileAccess.open(output.path_join(filename), FileAccess.WRITE)
		_check(file != null, "Save " + filename)
		if file != null:
			file.store_string(JSON.stringify(result, "", true, true))
			file.close()
			report.filename = filename
	print("RING BANK RESULT ", JSON.stringify(report, "", true, true))


func _optimize(state: GameState, entry: Dictionary, fingerprint: String) -> Dictionary:
	var result := Builder.build(state, entry, 180000, func(): return false, fingerprint)
	if not result.get("ready", false):
		print("UNSETTLED ", entry.seed, " ", result.get("error", result.get("entry", {}).get("schematic", {}).get("prepared_optimization", {})))
		return {}
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(result.entry, "", true, true))
	if not Builder.qualified(decoded.schematic) or not Builder.validate(state, decoded.schematic):
		return {}
	return decoded


func _new_pairs(before: Dictionary, after: Dictionary) -> Array:
	var added: Array = []
	for pair: Dictionary in Alignment.aligned_pairs(after):
		var a: String = pair.rings[0]
		var b: String = pair.rings[1]
		var axis: int = pair.axis
		if before.rings[a][axis] != before.rings[b][axis]:
			added.append({"rings": pair.rings, "axis": axis,
				"from": [before.rings[a], before.rings[b]], "to": [after.rings[a], after.rings[b]]})
	return added


func _restore_ring(drawing: Dictionary, id: String, axis: int, value: int) -> void:
	drawing.rings[id][axis] = value
	drawing.slots[id]["x" if axis == 0 else "y"] = value
	for edge: int in drawing.trace_ends.size():
		var end: int = drawing.trace_ends[edge].find(id)
		if end < 0:
			continue
		var path: Array = drawing.traces[edge]
		var at := 0 if end == 0 else path.size() - 2
		var other := at + (2 if end == 0 else -2)
		if path[at + axis] == path[other + axis]:
			path[other + axis] = value
		path[at + axis] = value


func _both_aligned(drawing: Dictionary) -> bool:
	return drawing.rings[LEFT[0]][0] == drawing.rings[LEFT[1]][0] and drawing.rings[RIGHT[0]][1] == drawing.rings[RIGHT[1]][1]


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
