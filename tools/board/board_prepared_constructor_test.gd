extends SceneTree
const Constructor=preload("res://core/map/prepared/constructor.gd")
const ROOT="res://../../tools/board/work/"
func _initialize():
	Constructor.CACHE=ROOT+String(OS.get_cmdline_user_args()[1]).get_base_dir()+"/constructor_cache.bin"
	var args:=OS.get_cmdline_user_args();assert(args.size()==2)
	var packet:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+args[0]))
	var state:=GameSetup.new_game(GameScreen.player_ids_for(4),int(packet.seed))
	var builder:=Constructor.new();var cold:Dictionary=builder.build(state,int(packet.budget_ms),not packet.get("force_cold",false))
	var report:Dictionary=cold.duplicate();report.erase("drawing");report.seed=packet.seed;report.players=4
	if cold.complete:
		var warm:=Constructor.new();var repeat:Dictionary=warm.build(state,int(packet.budget_ms))
		assert(repeat.complete and repeat.cache_hit and not Constructor.Search.System.better(Constructor.Strict.Rules.score(cold.drawing),Constructor.Strict.Rules.score(repeat.drawing)))
		report.warm_ms=repeat.ms;report.warm_cache_hit=repeat.cache_hit
		var game_drawing:Dictionary=warm.for_game(repeat,state)
		assert(game_drawing.grid and game_drawing.trace_rendering_revision==1 and game_drawing.system_routing.complete)
		var snapshot:Dictionary=StateView.board_snapshot(state,game_drawing)
		assert(snapshot.schematic==game_drawing)
		report.game_metadata_verified=true
		var source:Dictionary=warm.seed_drawing(state,cold.optimized_body);var damaged:Dictionary=cold.drawing.duplicate(true)
		damaged.traces[0]=[];assert(not warm.valid(damaged,source,state))
		damaged=cold.drawing.duplicate(true);var id:String=damaged.sites.keys()[0];damaged.sites[id].rect[0]+=1
		assert(not warm.valid(damaged,source,state));report.rejected_damaged_results=2
		report.score=Constructor.Strict.Rules.score(cold.drawing)
		if packet.has("preview"):
			assert(String(packet.preview).begins_with("previews/constructor_4_") and not String(packet.preview).contains(".."))
			var path:String=ProjectSettings.globalize_path(ROOT+packet.preview)
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var shown:Dictionary=cold.drawing;var shown_score:Array=report.score
			var references:Array=[warm.seed_drawing(state,true),warm.seed_drawing(state,false)]
			# Timing still describes the forced cold build above. The picture
			# preserves a better previous result only after CURRENT strict
			# validation against this exact board and its prepared city frames.
			if FileAccess.file_exists(Constructor.CACHE):
				var saved=FileAccess.open("res://../../tools/board/fixtures/constructor_cache.bin",FileAccess.READ).get_var(false)
				if saved is Dictionary:
					for old in saved.values():
						if not old is Dictionary or not old.has("sites") or not old.has("traces"):continue
						for reference:Dictionary in references:
							if old.get("trace_ends",[])!=reference.trace_ends or not Constructor.CityPolicy.valid(reference,old,Constructor.CityPolicy.zones(reference)):continue
							var score:Array=Constructor.Strict.Rules.score(old)
							if Constructor.Search.System.better(score,shown_score) and warm.valid(old,reference,state):shown=old;shown_score=score
			# The preview certificate survives eviction of the bounded runtime
			# cache. Keep one index for all displayed boards, not dated copies.
			var epoch:Dictionary=Constructor.Packets.geometry_sources();epoch.merge(Constructor.Strict.Rules.sources())
			var input:String=JSON.stringify([references[0].sites,references[1].sites,references[0].trace_ends,epoch],"",true,true).sha256_text()
			var index_path:String=path.get_base_dir()+"/index.json";var index:Dictionary={}
			if FileAccess.file_exists(index_path):index=JSON.parse_string(FileAccess.get_file_as_string(index_path))
			var preview_id:String="4/"+str(int(packet.seed));var previous:Dictionary=index.get(preview_id,{})
			var keep:bool=previous.get("input","")==input and FileAccess.file_exists(path) and previous.get("image","")==FileAccess.get_sha256(path) and Constructor.Search.System.better(previous.get("score",[]),shown_score)
			if keep:shown_score=previous.score
			else:
				assert(SchematicPainter.paint(shown).save_png(path)==OK)
				index[preview_id]={"input":input,"image":FileAccess.get_sha256(path),"score":shown_score}
				var saved_index:=FileAccess.open(index_path,FileAccess.WRITE);saved_index.store_string(JSON.stringify(index));saved_index.close()
			report.preview=path
			report.preview_score=shown_score;report.preview_from_previous_result=shown_score!=report.score
	report.packet_sha256=FileAccess.get_sha256(ROOT+args[0])
	var file:=FileAccess.open(ROOT+args[1],FileAccess.WRITE);assert(file!=null);file.store_string(JSON.stringify(report));file.close()
	print("PREPARED CONSTRUCTOR ",JSON.stringify(report));quit(0 if cold.complete else 1)
