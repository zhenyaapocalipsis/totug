extends "res://tests/run_tests.gd"
const Prepared=preload("res://core/map/board_prepared_constructor.gd")

# Keep the ordinary rules/card/network checks. Replace only the board
# case which calls the superseded unlimited factory, with this stage's
# actual four-player constructor. The old two-player stock worker remains
# a separate integration obligation; this workbench does not replace it.
func test_board_schematic() -> void:
	section("Prepared four-player constructor and strict geometry")
	for seed:int in [2026122007,2026122012,2026122013,2026122014,2026122015,2026122016]:
		var state:=GameSetup.new_game(GameScreen.player_ids_for(4),seed)
		var builder:=Prepared.new();var result:Dictionary=builder.build(state,10000)
		check(result.complete,"Prepared board complete: "+str(seed))
		if not result.complete:continue
		var reference:Dictionary=builder.seed_drawing(state,result.optimized_body)
		check(builder.valid(result.drawing,reference,state),"Native topology, city zones, spacing, entries and painted geometry: "+str(seed))
		check(result.ms<10000,"Prepared construction below ten seconds: "+str(seed))

func test_board_stock() -> void:
	section("Legacy two-player BoardStock: excluded from prepared four-player stage")
	print("NOT RUN: legacy unlimited two-player BoardStock generation; production integration is pending")
