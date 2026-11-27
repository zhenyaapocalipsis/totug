extends SceneTree

## Extra hex-local arrangements for boards that cannot route against a strict frame.
## Build once offline; gameplay only reads this table.
func _initialize() -> void:
	var builder := BoardData.make_builder()
	var original := BoardSchematic._load_tiles()
	var tiles := {}
	var names: Array = original["tiles"].keys()
	names.sort()
	for tile: String in names:
		if tile == "A3": continue # Its seven-city template is deliberately rigid.
		var rotations := {}
		for step in 6:
			var rotation := step*60
			var graph := builder.build(2,{"a":tile},{"a":float(rotation)},false)
			var candidates := []
			for choice in [[2,1.0],[3,1.0],[17,2.0],[29,3.0],[47,4.0],[61,5.0]]:
				var entry := BoardSchematic.tile_entry(BoardSchematic._tile_attempt(builder,graph,tile,rotation,choice[0],choice[1]))
				if entry != original["tiles"][tile][str(rotation)] and not candidates.has(entry):
					candidates.append(entry)
			rotations[str(rotation)] = candidates
		tiles[tile] = rotations
		print("VARIANT_TILE ",tile)
	var file := FileAccess.open("res://data/board/schematic_variants.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"K":BoardSchematic.K,"attempts":[[2,1],[3,1],[17,2],[29,3],[47,4],[61,5]],"tiles":tiles}))
	file.close()
	quit()
