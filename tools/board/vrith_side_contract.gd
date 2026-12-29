extends SceneTree

const Bank = preload("res://net/board_fixed_bank.gd")
const Builder = Bank.Builder
const Prepared = Builder.Prepared
const Side = Prepared.Optimizer.VrithSide
const Zones = Side.Zones
const SEED = 1140373748
const TILE = "corner180"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var state := GameSetup.new_game(GameScreen.player_ids_for(4), SEED)
	var file := "res://../../tools/board/fixtures/pre_c8/4_1140373748.json"
	var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	var deadline := Time.get_ticks_msec() + 30000
	Builder.Factory.prepared_mutex.lock()
	var before := Builder.prepare_c8(state, entry.schematic, func(): return Time.get_ticks_msec() >= deadline)
	Builder.Factory.prepared_mutex.unlock()
	if not _check(not before.is_empty() and Builder.validate(state, before), "Start from audited A2 with fixed C8"):
		quit(1)
		return
	var links := Zones.vrith_connections(before, TILE)
	var validate := func(drawing: Dictionary): return Builder.validate(state, drawing)
	_check(Side.improve(before, func(): return true, validate).is_empty(), "Cancel the Vrith operation")
	var candidate := Side.improve(before, func(): return false, validate)
	if not _check(not candidate.is_empty(), "Find the side-by-side placement on A2"):
		quit(1)
		return
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(candidate, "", true, true))
	_check(Zones.vrith_beside_lolth(decoded, TILE) and Builder.validate(state, decoded), "Round-trip the exception through the full audit")
	_check(Prepared.same_value(before.sites[links.lolth], decoded.sites[links.lolth]), "Keep the border shrine fixed")
	_check(Prepared.Strict.score(decoded)[3] == Prepared.Strict.score(before)[3] - 1, "Remove the exterior bend")
	var seam: Array = decoded.traces[links.outer]
	var broken := decoded.duplicate(true)
	broken.traces[links.outer] = [seam[0], seam[1], seam[0] + 1, seam[1], seam[0] + 1, seam[1] + 1, seam[2], seam[1] + 1, seam[2], seam[3]]
	_check(Zones.issues(broken).has("zone_group_off_axis:" + TILE + ":0"), "Require the aligned exterior road for the exception")
	var other := decoded.duplicate(true)
	Zones.translate_frame(other, "c_s1:C3_site2", Vector2.RIGHT)
	_check(Zones.issues(other).has("zone_group_off_axis:c_s1:0"), "Unrelated tile centring still applies")

	var epoch := Builder.fingerprint()
	var result := Builder.build(state, Builder.entry_for(state, before, epoch), 120000, func(): return false, epoch, true)
	var drawing: Dictionary = result.get("entry", {}).get("schematic", {})
	if not _check(not drawing.is_empty() and result.get("ready", false), "Ordinary optimiser completes with a fresh proof"):
		quit(1)
		return
	var proof: Dictionary = drawing.prepared_optimization
	var formation := Builder.C8.describe(before, before.tile_zones)
	_check(proof.operations.any(func(item): return item.stage == "vrith_side"), "Ordinary optimiser explores both Vrith arms")
	_check(Zones.vrith_beside_lolth(drawing, TILE) and Builder.C8.matches(drawing, formation) and Builder.validate(state, drawing), "Keep B2 and C8 geometry through later passes")
	_check(drawing.trace_ends == before.trace_ends, "Preserve the exact native edge table")
	print("VRITH SIDE CONTRACT ", proof.before, " -> ", proof.after, " failures=", failures)
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		push_error(message)
	return condition
