extends SceneTree
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=preload("res://core/map/prepared/constructor.gd")
var failed:bool=false

func check(condition:bool,message:String="Release contract failed"):
	if not condition:failed=true;push_error(message)

func _initialize():
	check(GameScreen.TURN_SECONDS==90.0 and GameScreen.TURN_BONUS_SECONDS==10.0 and GameScreen.TURN_MAX_SECONDS==300.0,"Timer settings missing from release")
	var bundle=JSON.parse_string(FileAccess.get_file_as_string("res://data/board/prepared_stock_bootstrap.json"))
	check(bundle is Dictionary and bundle.geometry_signature==Builder.bootstrap_signature(),"Compiled release changed the geometry signature")
	check(bundle.entries.size()==2)
	for entry:Dictionary in bundle.entries:
		var players:int=int(entry.players)
		var state:=GameSetup.new_game(GameScreen.player_ids_for(players),int(entry.seed))
		check(Builder.qualified(entry.schematic) and Builder.validate(state,entry.schematic),"Compiled starter failed full audit")
		check(Prepared.Strict.EntryPolicy.straight_lead_issues(entry.schematic).is_empty())
		var image:Image=SchematicPainter.paint(entry.schematic)
		check(not image.is_empty())
		print("RELEASE SMOKE players=",players," seed=",entry.seed," score=",Prepared.Strict.Rules.score(entry.schematic)," image=",image.get_size())
		var cold:Dictionary=Prepared.new().build(state,500,false,false)
		check(cold.has("complete"),"Compiled cold constructor did not return a result")
		print("RELEASE COLD players=",players," complete=",cold.complete," reason=",cold.get("reason",""))
	check(BoardStock.SERVER_TARGET==1000)
	# This release must carry the owner's complete reusable bank. A missing
	# JSON include filter must not silently restore the old background stock.
	var bank_path:String="res://data/board/fixed_bank/manifest.json"
	check(FileAccess.file_exists(bank_path),"The reusable board bank is not included in this release")
	if FileAccess.file_exists(bank_path):
		var stock:=BoardStock.new("user://fixed_bank_release_unused/")
		check(stock.fixed_bank!=null and stock.pools.is_empty(),"Release started legacy generation pools")
		if stock.fixed_bank!=null:
			check(stock.fixed_bank.error=="","Release bank manifest failed validation")
			for players:int in [2,4]:check(stock.fixed_bank.entries[players].size()>=4,"Release bank is below the approved initial capacity")
		stock.close()
	print("RELEASE SMOKE ","FAILED" if failed else "PASSED","; protocol=",NetSession.PROTOCOL," timer=90/+10/max300 editor=",OS.has_feature("editor"))
	quit(1 if failed else 0)
