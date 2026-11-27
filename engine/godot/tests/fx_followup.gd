extends SceneTree
var passed := 0
var failed := 0
func check(ok: bool, message: String) -> void:
	if ok: passed += 1
	else: failed += 1;push_error(message)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var sound := Sfx.new()
	root.add_child(sound)
	var host := HsPlay.new()
	root.add_child(host)
	host.size=Vector2(960,540)
	host.play_bottom=Vector2(484.5,425)
	host.play("49718",HsPlay.face_of("49718"),false,true)
	host.set_process(false)
	var clip := host._main
	clip._warm=0
	for sample in [[2.39,1.0],[2.65,0.5],[2.91,0.0],[3.83,0.0]]:
		host.debug_seek(sample[0])
		check(absf(clip.tail_alpha()-sample[1])<0.001,"Ankheg tail alpha at "+str(sample[0]))
		check(absf(float(clip.under_layer._mat.get_shader_parameter("alpha"))-sample[1])<0.001,"Under layer uses smooth fade")
		host._render_card()
		if sample[0]==2.65:check(host._card._alpha>0.99,"Ankheg card remains visible while earth fades")
	clip.fade_out=[]
	clip.t=3.83
	check(clip.tail_alpha()==1.0,"Other effects retain their original opacity")
	var worm := HsPlay._Clip.new(host,"arisenonyxia","arisenonyxia",false,true)
	worm.cues=HsPlay.SCRIPTS["arisenonyxia"]["cues"]
	for time in [0.0,1.417]:
		var voice_index:=sound._next
		worm.t=time;worm._cues()
		var voice:=sound._voices[voice_index]
		check(sound._next!=voice_index and voice.playing and voice.stream.get_length()>1.0,"Purple Worm original sound dispatched at "+str(time))
		voice.stop()
	worm.free_layers();host.queue_free()
	await process_frame
	print("fx followup: passed %d, failed %d" % [passed,failed])
	quit(1 if failed else 0)
