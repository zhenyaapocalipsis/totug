extends SceneTree

const Bank = preload("res://net/board_fixed_bank.gd")
const Builder = Bank.Builder
const Formation = preload("res://core/map/prepared/c8_formation.gd")
var failures := 0
var review := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Bank.MANIFEST))
	var args := OS.get_cmdline_user_args()
	var count := 0
	for row: Dictionary in index.entries:
		if int(row.players) != 4:
			continue
		var state := GameSetup.new_game(GameScreen.player_ids_for(4), int(row.seed))
		var path: String = "res://../../tools/board/fixtures/pre_c8/" + String(row.file)
		if not _check(FileAccess.file_exists(path), "Load original board " + String(row.file)):
			continue
		var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var source: Dictionary = entry.schematic
		if not _check(Builder.validate(state, source), "Audit starting board " + String(row.file)):
			continue
		var formation := Formation.describe(source, source.tile_zones)
		if not _check(not formation.is_empty(), "Find C8 on " + String(row.file)):
			continue
		var deadline := Time.get_ticks_msec() + 20000
		var stop := func(): return Time.get_ticks_msec() >= deadline
		Builder.Factory.prepared_mutex.lock()
		var fitted := Builder.prepare_c8(state, source, stop)
		Builder.Factory.prepared_mutex.unlock()
		if not _check(not fitted.is_empty(), "Reroute C8 on " + String(row.file)):
			continue
		var decoded: Dictionary = JSON.parse_string(JSON.stringify(fitted, "", true, true))
		_check(Formation.matches(decoded, formation) and Builder.validate(state, decoded), "Audit decoded formation")
		var middle: String = formation.cities[1]
		var tile: Array = decoded.tile_zones[middle.get_slice(":",0)]
		var rect: Array = decoded.sites[middle].rect
		_check(absf(rect[1] + rect[3] * 0.5 - tile[1] - tile[3] * 0.5) <= 0.5, "Center the middle city on the tile row axis")
		_check(decoded.trace_ends == source.trace_ends and decoded.slots.size() == source.slots.size(), "Preserve native nodes and edges")
		for slot: String in source.sites:
			if not formation.cities.has(slot):
				_check(Builder.Prepared.same_value(source.sites[slot], decoded.sites[slot]), "Preserve other city " + slot)
		var drifted := decoded.duplicate(true)
		drifted.rings[formation.hub][0] += 1
		_check(not Builder.validate(state, drifted), "Reject lateral movement of the hub")
		drifted = decoded.duplicate(true)
		drifted.sites[formation.cities[0]].rect[1] += 1
		_check(not Formation.matches(drifted, formation), "Keep the upper city at the tile boundary")
		drifted = decoded.duplicate(true)
		Formation.Zones.translate_frame(drifted, middle, Vector2.DOWN)
		_check(not Formation.matches(drifted, formation) and not Builder.validate(state, drifted), "Reject vertical movement of the middle city")
		_check_mirror(decoded, formation)
		if count == 0:
			_check_optimizer(state, decoded, formation)
		count += 1
		print("C8 FORMATION ", row.file, " ", Builder.Prepared.Strict.score(source), " -> ", Builder.Prepared.Strict.score(decoded))
		if not args.is_empty():
			_add_review(row, source, decoded)
	if not args.is_empty() and failures == 0:
		var file := FileAccess.open(args[0], FileAccess.WRITE)
		if _check(file != null, "Write C8 review"):
			file.store_string("""<!doctype html><meta charset="utf-8"><title>Формация C8</title>
<style>body{background:#181825;color:#eee;font:18px system-ui;margin:2em auto;max-width:1120px;padding:0 1em}
figure{margin:0 0 1em}img{width:100%;image-rendering:pixelated}section{border-top:1px solid #605e6a}
figcaption{margin-bottom:.4em}</style><h1>Формация C8</h1>
<p>Средний город закреплён на горизонтальной оси тайла. По вертикали двигается только кружок.</p>""" + review)
			file.close()
	print("C8 FORMATION CONTRACT boards=", count, " failures=", failures)
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		push_error(message)
	return condition


func _check_optimizer(state: GameState, drawing: Dictionary, formation: Dictionary) -> void:
	var epoch := Builder.fingerprint()
	# Refit a draft saved under the previous rule, which allowed this offset.
	var old_draft := drawing.duplicate(true)
	Formation.Zones.translate_frame(old_draft, formation.cities[1], Vector2.DOWN)
	var entry := Builder.entry_for(state, old_draft, epoch)
	var optimized := Builder.build(state, entry, 6000, func(): return false, epoch, true)
	var result: Dictionary = optimized.get("entry", {}).get("schematic", {})
	if not _check(not result.is_empty(), "Ordinary optimiser returns a complete C8 drawing"):
		return
	var reports: Array = result.prepared_optimization.get("stage_reports", [])
	_check(reports.any(func(stage): return stage.stage == "c8_vertical"), "Ordinary optimiser explores vertical junction moves")
	_check(Formation.matches(result, formation) and Builder.validate(state, result), "Ordinary optimiser preserves the formation and native geometry")
	for id: String in formation.cities:
		_check(Builder.Prepared.same_value(result.sites[id], drawing.sites[id]), "Ordinary optimiser leaves C8 city frames and slots fixed")


func _check_mirror(source: Dictionary, left: Dictionary) -> void:
	var axis := int(2 * source.frame_bounds[0] + source.frame_bounds[2] - 1)
	var mirrored: Dictionary = {"sites": {}, "rings": {}, "slots": {}, "trace_ends": [], "traces": [], "tile_cells": {"c8": [4, 1]},
		"troop_diameter": source.troop_diameter}
	for id: String in left.cities + [left.hub]:
		var right := id.replace("c7:", "c8:")
		if source.sites.has(id):
			var city: Dictionary = source.sites[id].duplicate(true)
			city.rect[0] = axis - city.rect[0] - city.rect[2] + 1
			for slot: String in city.slots:
				city.slots[slot][0] = axis - city.slots[slot][0]
				mirrored.slots[slot] = {"x": city.slots[slot][0], "y": city.slots[slot][1]}
			mirrored.sites[right] = city
		else:
			mirrored.rings[right] = [axis - source.rings[id][0], source.rings[id][1]]
			mirrored.slots[right] = {"x": mirrored.rings[right][0], "y": mirrored.rings[right][1]}
	var right_zones := {"c8": source.tile_zones.c8}
	for edge: int in source.trace_ends.size():
		var ends: Array = source.trace_ends[edge]
		if not ends.has(left.hub) or not ends.any(func(id): return left.cities.has(id)):
			continue
		mirrored.trace_ends.append(ends.map(func(id): return id.replace("c7:", "c8:")))
		var path: Array = source.traces[edge]
		mirrored.traces.append([axis - path[0], path[1], axis - path[2], path[3]])
	var right := Formation.describe(mirrored, right_zones)
	if not _check(not right.is_empty() and right.axis == axis - left.axis and Formation.matches(mirrored, right), "Mirror the complete formation on the right"):
		return
	var centre: Array = mirrored.rings[right.hub]
	var moved := false
	for step: int in [-1, 1]:
		var y := int(centre[1]) + step
		if y < right.hub_y.x or y > right.hub_y.y:
			continue
		var placed := Formation.place(mirrored, right, y)
		_check(Formation.matches(placed, right) and placed.sites == mirrored.sites, "Move the mirrored junction vertically with the cities fixed")
		moved = true
	_check(moved, "Find a different junction height")


func _add_review(row: Dictionary, before: Dictionary, after: Dictionary) -> void:
	var old_score := Builder.Prepared.Strict.score(before)
	var new_score := Builder.Prepared.Strict.score(after)
	review += "<section><h2>%s · %d</h2>" % [row.center, int(row.seed)]
	for item: Array in [["До", before, old_score], ["Формация C8", after, new_score]]:
		var picture := SchematicPainter.paint(item[1])
		review += "<figure><figcaption>%s · повороты %d · длина %d px</figcaption><img src='data:image/png;base64,%s' alt='%s'></figure>" % [
			item[0], int(item[2][3]), int(item[2][4]), Marshalls.raw_to_base64(picture.save_png_to_buffer()), item[0]]
	review += "</section>"
