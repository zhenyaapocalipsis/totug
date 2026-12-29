extends SceneTree

const Bank = preload("res://net/board_fixed_bank.gd")
const Builder = Bank.Builder
const Prepared = Builder.Prepared
const Corners = Prepared.Optimizer.MarkedCorners
const SEED = 1140373748
const ROAD = ["c_n1:C4_site3", "c_n1:C4_route3", "a:A2_site1"]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var state := GameSetup.new_game(GameScreen.player_ids_for(4), SEED)
	var file := "res://../../tools/board/fixtures/pre_c8/4_1140373748.json"
	var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	var deadline := Time.get_ticks_msec() + 30000
	Builder.Factory.prepared_mutex.lock()
	var source := Builder.prepare_c8(state, entry.schematic, func(): return Time.get_ticks_msec() >= deadline)
	Builder.Factory.prepared_mutex.unlock()
	if not _check(not source.is_empty() and Builder.validate(state, source), "A2 with fixed C8 starts valid"):
		quit(1)
		return
	var serialized := JSON.stringify(source)
	var score := Prepared.Strict.score(source)
	var first: int = source.trace_ends.find(ROAD.slice(0, 2))
	var last: int = source.trace_ends.find([ROAD[2], ROAD[1]])
	var road := {"nodes": ROAD, "edges": [first, last]}
	_check(first >= 0 and last >= 0 and Corners.Rules.local_score(source, road)[1] == 2, "Reported A2 road starts with two bends")
	var validate := func(drawing: Dictionary): return Builder.validate(state, drawing)
	_check(Corners.improve(source, Time.get_ticks_msec() + 1000, func(): return true, validate).is_empty(), "Cancellation preserves the drawing")

	var tensor_deadline := Time.get_ticks_msec() + 25000
	var selected := Corners.Tensor.select(source, func(): return Time.get_ticks_msec() >= tensor_deadline)
	_check(selected.has("prepared_tensor_selection") and Builder.validate(state, selected), "Road pass runs at the 17px bank dimensions")

	var epoch := Builder.fingerprint()
	var improved := Builder.build(state, Builder.entry_for(state, source, epoch), 120000, func(): return false, epoch, true)
	var output: Dictionary = improved.get("entry", {})
	if not _check(not output.is_empty(), "Ordinary optimiser produces a complete A2 drawing"):
		quit(1)
		return
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(output, "", true, true))
	var drawing: Dictionary = decoded.schematic
	var proof: Dictionary = drawing.prepared_optimization
	var formation := Builder.C8.describe(source, source.tile_zones)
	_check(proof.operations.any(func(operation): return operation.stage == "marked_corners"), "Ordinary optimiser uses the new corner search")
	_check(proof.operations.any(func(operation): return operation.stage == "roads"), "Native road pass shortens the drawing further")
	_check(Corners.Rules.local_score(drawing, road)[1] == 1, "Caer Sidi and Gallenghast join at one marked bend")
	_check(proof.after[3] < score[3] and proof.after[4] <= 2488, "A2 meets the score of the manually improved drawing")
	_check(Builder.validate(state, drawing) and Builder.C8.matches(drawing, formation), "Native graph, fixed C8 formation and raster audits pass")
	_check(drawing.trace_ends == source.trace_ends and JSON.stringify(source) == serialized, "Native graph and input drawing are preserved")
	_check(Builder.qualified(drawing), "A2 has a completed proof at the current revision")
	print("MARKED CORNERS CONTRACT ", score, " -> ", proof.after, " failures=", failures)
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		push_error(message)
	return condition
