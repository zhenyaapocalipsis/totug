extends SceneTree

func _initialize() -> void:
	var data := {"version": 2, "shaders": SkinCollection.SHADERS,
		"retired_shaders": SkinCollection.RETIRED_SHADERS,
		"arts": AltArts.TIER_OF, "retired_arts": AltArts.RETIRED_COST,
		"cost": SkinCollection.CRAFT_COST, "duplicate_dust": SkinCollection.DUPLICATE_DUST,
		"odds": SkinCollection.BOX_ODDS, "dust_by_place": SkinCollection.DUST_BY_PLACE}
	var file := FileAccess.open("res://../../server/accounts/catalog.json", FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(data, "  ", true) + "\n")
	print("ECONOMY CATALOG EXPORTED arts=", AltArts.TIER_OF.size())
	quit()
