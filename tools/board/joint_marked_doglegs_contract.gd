extends SceneTree

const Bank = preload("res://net/board_fixed_bank.gd")
const Builder = Bank.Builder
const Prepared = Builder.Prepared
const Corners = Prepared.Optimizer.MarkedCorners
const SEED = 1140373748
const ROAD = ["c_n1:C4_site3", "c_n1:C4_route2", "c_s1:C3_site2"]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../../tools/board/fixtures/pre_c8/4_1140373748.json"))
	var state := GameSetup.new_game(GameScreen.player_ids_for(4), SEED)
	var deadline := Time.get_ticks_msec() + 30000
	Builder.Factory.prepared_mutex.lock()
	var before := Builder.prepare_c8(state, raw.schematic, func(): return Time.get_ticks_msec() >= deadline)
	Builder.Factory.prepared_mutex.unlock()
	if not _check(not before.is_empty() and Builder.validate(state, before), "Start from audited A2 with fixed C8"):
		quit(1)
		return
	var road := _road(before)
	if not _check(not road.is_empty() and Corners.Rules.local_score(before, road)[1] == 3, "The reported route starts with three bends"):
		quit(1)
		return
	var unchanged := JSON.stringify(before)
	var epoch := Builder.fingerprint()
	var result := Builder.build(state, Builder.entry_for(state, before, epoch), 120000, func(): return false, epoch, true)
	var entry: Dictionary = result.get("entry", {})
	if not _check(not entry.is_empty() and result.get("ready", false), "Ordinary optimiser completes with a fresh proof"):
		quit(1)
		return
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(entry, "", true, true))
	var drawing: Dictionary = decoded.schematic
	var proof: Dictionary = drawing.prepared_optimization
	var formation := Builder.C8.describe(before, before.tile_zones)
	_check(proof.operations.any(func(item): return item.stage == "marked_doglegs"), "Ordinary optimiser explores the two-bend road")
	_check(Corners.Rules.local_score(drawing, road)[1] == 2, "The Caer Sidi–Iron Wastes road loses its extra bend")
	_check(drawing.sites["c_s1:C3_site1"].rect[1] > before.sites["c_s1:C3_site1"].rect[1], "Move neighbouring Xal Veldrin to open the lane")
	_check(Builder.validate(state, drawing) and Builder.C8.matches(drawing, formation), "C8, frame, native map and painted clearance pass")
	_check(Prepared.Optimizer.VrithSide.Zones.vrith_beside_lolth(drawing, "corner180"), "Keep the straight connections through Vrith")
	_check(drawing.trace_ends == before.trace_ends and JSON.stringify(before) == unchanged, "Preserve the exact edge table and the input drawing")
	print("MARKED DOGLEG CONTRACT ", proof.before, " -> ", proof.after, " failures=", failures)
	quit(1 if failures else 0)


func _road(drawing: Dictionary) -> Dictionary:
	var reversed := ROAD.duplicate()
	reversed.reverse()
	for road: Dictionary in Corners.Tensor.Chains.chains(drawing):
		if road.nodes == ROAD or road.nodes == reversed:
			return road
	return {}


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		push_error(message)
	return condition
