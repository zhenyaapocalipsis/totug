extends SceneTree
## Read-only publication gate, run against the actual exported or source game.
const Bank=preload("res://net/board_fixed_bank.gd")
const Builder=preload("res://net/board_stock_builder.gd")
var failures:int=0

func check(condition:bool,message:String):
	if not condition:failures+=1;push_error(message)

func _initialize():run.call_deferred()

func run():
	var bank:=Bank.new()
	check(bank.error=="","Bank manifest is incomplete or invalid")
	if failures:quit(1);return
	var layouts:Dictionary={}
	var expected:int=bank.entries[2].size()+bank.entries[4].size()
	for players:int in [2,4]:
		for row:Dictionary in bank.entries[players]:
			var state:=GameSetup.new_game(GameScreen.player_ids_for(players),int(row.seed))
			var began:int=Time.get_ticks_msec()
			bank.result={};bank.load_entry(row,state)
			check(Time.get_ticks_msec()-began<10000,"Board load exceeded 10 seconds: "+str(players)+"/"+str(row.seed))
			check(not bank.result.is_empty(),"Full native/pixel audit failed: "+str(players)+"/"+str(row.seed))
			if bank.result.is_empty():continue
			var drawing:Dictionary=bank.result.schematic
			_check_lolth(drawing,row.seed)
			if int(row.seed)==796129922:
				check(drawing.rings["corner180:B3_route3"][0]==drawing.rings["c_n1:C3_route0"][0],"A3 vertical ring alignment")
				check(drawing.rings["c_s1:C1_route1"][1]==drawing.rings["c_s1:C1_route3"][1],"A3 horizontal ring alignment")
			check(not layouts.has(bank.result.layout),"Duplicate native layout: "+str(row.seed))
			layouts[bank.result.layout]=true
		# Exercise the common runtime provider and repeated completion. Fixed
		# boards remain reusable; no user cache, optimiser or history is touched.
		var stock:=BoardStock.new("user://fixed_bank_audit_unused/")
		check(stock.fixed_bank!=null and stock.pools.is_empty(),"Runtime started the old generation pools")
		for game:int in 4:
			var started:int=Time.get_ticks_msec()
			stock.request(players)
			while stock.count(players)==0 and Time.get_ticks_msec()-started<10000:
				stock.tick();await process_frame
			var entry:Dictionary=stock.take(players)
			check(not entry.is_empty(),"Fixed-bank start exceeded 10 seconds")
			if entry.is_empty():break
			var ids:Array[String]=GameScreen.player_ids_for(players)
			for mode:String in GameSetup.MODES:
				var state:=GameSetup.new_game(ids,999+game,[],false,true,true,mode,false,[],[],[],int(entry.seed))
				check(BoardStock.same_layout(entry,state),"Game mode changed the selected bank layout")
			var state:=GameSetup.new_game(ids,int(entry.seed))
			check(stock.complete_layout(state.layout),"Completed bank board became unavailable")
			stock.release_layout(state.layout)
		stock.close()
	bank.close()
	check(layouts.size()==expected,"Bank contains duplicate or missing native layouts")
	print("FIXED BANK FULL AUDIT boards=",layouts.size()," failures=",failures)
	quit(1 if failures else 0)


func _check_lolth(drawing:Dictionary,seed:int)->void:
	for site:Dictionary in drawing.sites.values():
		if site.name!="Lolth Shrine":continue
		var xs:Dictionary={}
		var ys:Dictionary={}
		for point:Array in site.slots.values():
			xs[point[0]]=true
			ys[point[1]]=true
		check(site.slots.size()==4 and xs.size()==2 and ys.size()==2,"Lolth troop spaces must form a 2 by 2 square: "+str(seed))
