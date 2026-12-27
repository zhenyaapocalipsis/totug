extends SceneTree
## One reusable review sheet, painted by the actual game renderer.
const Builder=preload("res://net/board_stock_builder.gd")
const Prepared=Builder.Prepared
const Bank=preload("res://net/board_fixed_bank.gd")
const OUT="res://../../Codex outputs/boards/fixed_bank_review.png"

func _initialize():
	var bank:=Bank.new()
	if bank.error!="":quit(1);return
	var sheet:=Image.create(1322,1436,false,Image.FORMAT_RGBA8)
	sheet.fill(Color("101018"))
	PixelFont.draw_text(sheet,12,10,"FIXED BANK - 8 BOARDS - 17X17 TROOPS",Color("ece7f4"),2)
	var centers:Array=["A1","A2","A3","A9"]
	for row:int in centers.size():
		for col:int in 2:
			var players:int=2 if col==0 else 4
			var selected:Array=bank.entries[players].filter(func(item):return item.center==centers[row])
			if selected.size()!=1:push_error("Preview requires one board per group");quit(1);return
			var descriptor:Dictionary=selected[0]
			var state:=GameSetup.new_game(GameScreen.player_ids_for(players),int(descriptor.seed))
			bank.result={};bank.load_entry(descriptor,state)
			if bank.result.is_empty():push_error("Preview refused invalid entry");quit(1);return
			var drawing:Dictionary=bank.result.schematic
			var score:Array=Prepared.Strict.Rules.score(drawing)
			var at:=Vector2i(12+col*656,42+row*348)
			PixelFont.draw_text(sheet,at.x,at.y,str(players)+"P "+String(centers[row])+"  SEED "+str(int(descriptor.seed)),Color("f6df84"))
			PixelFont.draw_text(sheet,at.x,at.y+11,"BENDS "+str(int(score[3]))+"   LENGTH "+str(int(score[4])),Color("a8b7d3"))
			var image:Image=SchematicPainter.paint(drawing)
			sheet.blend_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),at+Vector2i(0,24))
	sheet.resize(sheet.get_width()*2,sheet.get_height()*2,Image.INTERPOLATE_NEAREST)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT).get_base_dir())
	var error:Error=sheet.save_png(OUT)
	bank.close()
	if error!=OK:push_error("Preview save failed");quit(1);return
	print("PREVIEW SAVED ",ProjectSettings.globalize_path(OUT));quit()
