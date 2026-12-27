extends SceneTree

const Model=preload("editor_model.gd")
const Canvas=preload("editor_canvas.gd")
const OUT="res://../../tools/board/work/manual_boards"
const BG=Color("#10151d")
const PANEL=Color("#202a36")
const TEXT=Color("#e5edf5")
const MUTED=Color("#a8b8c8")
const ACCENT=Color("#86dcc0")
const ERROR=Color("#ffb0ac")

class EditorBackground extends ColorRect:
	var keyboard:Callable

	func _shortcut_input(event:InputEvent)->void:
		keyboard.call(event)

var bank:=Model.Bank.new()
var rows:Array[Dictionary]=[]
var model:=Model.new()
var canvas:Canvas
var board_picker:OptionButton
var road_picker:OptionButton
var path_edit:TextEdit
var route_panel:VBoxContainer
var selected_label:Label
var coordinates:Label
var status:Label
var summary:Label
var issues:TextEdit
var undo_button:Button
var redo_button:Button
var export_button:Button
var file_dialog:FileDialog
var confirm:ConfirmationDialog
var active_row:=0
var audit:Dictionary={}
var saved:Dictionary={}
var pending:Callable
var file_action:String
var folder:String


func _initialize()->void:
	_run.call_deferred()


func _run()->void:
	if bank.error!="":
		push_error(bank.error)
		quit(1)
		return
	for name:String in ["SharpScale","WindowKeys","MusicPlayer"]:
		var game_only:=root.get_node_or_null(name)
		if game_only!=null:game_only.free()
	for players:int in [2,4]:
		for row:Dictionary in bank.entries[players]:rows.append(row)
	rows.sort_custom(func(a,b):return a.players<b.players if a.players!=b.players else a.center<b.center)
	folder=ProjectSettings.globalize_path(OUT).simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	root.title="Редактор досок"
	root.mode=Window.MODE_WINDOWED
	root.min_size=Vector2i(1050,650)
	var area:=DisplayServer.screen_get_usable_rect()
	if area.size.x>=root.min_size.x and area.size.y>=root.min_size.y:
		root.size=Vector2i(mini(area.size.x-40,1440),mini(area.size.y-70,850))
		root.position=area.position+(area.size-root.size)/2
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	auto_accept_quit=false
	root.close_requested.connect(func():_confirm_if_dirty(quit))
	_build_ui()
	_set_board(0)
	if not model.view.is_empty():print("Board editor ready: ",rows.size()," bank drawings")


func _build_ui()->void:
	var background:=EditorBackground.new()
	background.keyboard=_shortcuts
	background.color=BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	var pad:=MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side:String in ["left","right","top","bottom"]:pad.add_theme_constant_override("margin_"+side,14)
	var theme:=Theme.new()
	theme.default_font_size=15
	theme.set_color("font_color","Label",TEXT)
	pad.theme=theme
	background.add_child(pad)
	var page:=VBoxContainer.new()
	page.add_theme_constant_override("separation",10)
	pad.add_child(page)
	var toolbar:=HBoxContainer.new()
	toolbar.add_theme_constant_override("separation",8)
	page.add_child(toolbar)
	board_picker=OptionButton.new()
	board_picker.custom_minimum_size.x=168
	for row:Dictionary in rows:board_picker.add_item("%d игрока · %s" % [row.players,row.center])
	board_picker.item_selected.connect(_request_board)
	toolbar.add_child(board_picker)
	_button(toolbar,"Открыть…",_open)
	_button(toolbar,"Черновик…",func():_save_dialog(false))
	export_button=_button(toolbar,"Экспорт…",func():_save_dialog(true),ACCENT)
	undo_button=_button(toolbar,"Отменить",_undo)
	redo_button=_button(toolbar,"Повторить",_redo)
	var space:=Control.new()
	space.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	toolbar.add_child(space)
	var tile_toggle:=CheckButton.new()
	tile_toggle.text="Границы тайлов"
	tile_toggle.button_pressed=true
	tile_toggle.toggled.connect(func(on):
		canvas.zones_visible=on
		canvas.queue_redraw())
	toolbar.add_child(tile_toggle)
	_button(toolbar,"Вписать",func():canvas.fit())

	var split:=HSplitContainer.new()
	split.size_flags_vertical=Control.SIZE_EXPAND_FILL
	page.add_child(split)
	canvas=Canvas.new()
	canvas.custom_minimum_size=Vector2(590,380)
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	canvas.selection_changed.connect(_refresh_selection)
	canvas.changed.connect(_refresh)
	canvas.action_failed.connect(_message.bind(true))
	canvas.pointer_changed.connect(func(p):coordinates.text="X %d   Y %d" % [floori(p.x),floori(p.y)])
	split.add_child(canvas)
	var sidebar:=PanelContainer.new()
	sidebar.custom_minimum_size.x=322
	var style:=StyleBoxFlat.new()
	style.bg_color=PANEL
	style.content_margin_left=12
	style.content_margin_right=12
	style.content_margin_top=10
	style.content_margin_bottom=10
	sidebar.add_theme_stylebox_override("panel",style)
	split.add_child(sidebar)
	var settings:=VBoxContainer.new()
	settings.add_theme_constant_override("separation",7)
	sidebar.add_child(settings)
	var modes:=HBoxContainer.new()
	settings.add_child(modes)
	var group:=ButtonGroup.new()
	var nodes:=_mode_button(modes,group,"Объекты",false)
	_mode_button(modes,group,"Трассы",true)
	nodes.set_pressed_no_signal(true)
	selected_label=_label(settings,"",TEXT)
	route_panel=VBoxContainer.new()
	route_panel.add_theme_constant_override("separation",6)
	settings.add_child(route_panel)
	road_picker=OptionButton.new()
	road_picker.fit_to_longest_item=false
	road_picker.clip_text=true
	road_picker.item_selected.connect(func(index):canvas.select_edge(index-1))
	route_panel.add_child(road_picker)
	path_edit=TextEdit.new()
	path_edit.placeholder_text="Координаты вершин, x, y"
	path_edit.custom_minimum_size.y=105
	route_panel.add_child(path_edit)
	var path_actions:=HBoxContainer.new()
	route_panel.add_child(path_actions)
	_button(path_actions,"Применить точки",_apply_points)
	_button(path_actions,"Перерисовать",_begin_route)
	_label(route_panel,"Щёлкните трассу для выбора. Потяните вершину или прямой участок.",MUTED)
	_button(settings,"Проверить доску",_refresh)
	summary=_label(settings,"",ACCENT)
	issues=TextEdit.new()
	issues.editable=false
	issues.add_theme_color_override("font_readonly_color",TEXT)
	issues.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	issues.custom_minimum_size.y=90
	issues.size_flags_vertical=Control.SIZE_EXPAND_FILL
	settings.add_child(issues)
	var footer:=HBoxContainer.new()
	page.add_child(footer)
	status=_label(footer,"",MUTED)
	status.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	coordinates=_label(footer,"",MUTED)
	coordinates.custom_minimum_size.x=110

	file_dialog=FileDialog.new()
	file_dialog.access=FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters=PackedStringArray(["*.json ; Чертежи и черновики"])
	file_dialog.file_selected.connect(_file_selected)
	root.add_child(file_dialog)
	confirm=ConfirmationDialog.new()
	confirm.title="Несохранённые правки"
	confirm.dialog_text="Продолжить без сохранения текущих правок?"
	confirm.ok_button_text="Продолжить"
	confirm.cancel_button_text="Остаться"
	confirm.confirmed.connect(func():pending.call())
	root.add_child(confirm)


func _label(parent:Control,caption:String,colour:Color)->Label:
	var node:=Label.new()
	node.text=caption
	node.add_theme_color_override("font_color",colour)
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(node)
	return node


func _button(parent:Control,caption:String,action:Callable,colour:=TEXT)->Button:
	var btn:=Button.new()
	btn.text=caption
	btn.add_theme_color_override("font_color",colour)
	btn.custom_minimum_size.y=32
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn


func _mode_button(parent:Control,group:ButtonGroup,caption:String,roads:bool)->Button:
	var btn:=_button(parent,caption,func():
		canvas.road_mode=roads
		canvas.select_edge(-1)
		canvas.grab_focus()
		_default_hint())
	btn.toggle_mode=true
	btn.button_group=group
	return btn


func _confirm_if_dirty(action:Callable)->void:
	if Model.Prepared.same_value(model.draft_data(),saved):
		action.call()
	else:
		pending=action
		confirm.popup_centered()


func _request_board(index:int)->void:
	board_picker.select(active_row)
	if index!=active_row:_confirm_if_dirty(_set_board.bind(index))


func _set_board(index:int,next:RefCounted=null,mark_saved:=true)->void:
	if next==null:
		next=Model.new()
		if not next.load_board(bank,rows[index]):
			_message("Не удалось загрузить доску из банка.",true)
			return
	model=next
	saved=model.draft_data() if mark_saved else {}
	active_row=index
	board_picker.select(index)
	road_picker.clear()
	road_picker.add_item("Выберите трассу")
	for i:int in model.view.trace_ends.size():
		var ends:Array=model.view.trace_ends[i]
		road_picker.add_item("%d · %s → %s" % [i+1,_name(ends[0]),_name(ends[1])])
	canvas.load_view(model)
	_refresh()
	_default_hint()


func _name(id:String)->String:
	if model.view.sites.has(id):return model.view.sites[id].name
	return id


func _refresh_selection()->void:
	route_panel.visible=canvas.road_mode
	var index:=canvas.edge
	road_picker.select(index+1)
	path_edit.editable=index>=0
	path_edit.text=""
	if index>=0:
		var lines:=PackedStringArray()
		for p:Vector2 in Model.path_points(model.view.traces[index]):lines.append("%d, %d" % [p.x,p.y])
		path_edit.text="\n".join(lines)
		selected_label.text="Трасса %d" % (index+1)
	elif canvas.picked.size()==1:
		var id:String=canvas.picked[0]
		selected_label.text=_name(id)
		var pin:Array=model.view.edge_sites.get(id,[false,false])
		if pin.has(true):selected_label.text+=" · закреплена "+("X и Y" if pin[0] and pin[1] else ("X" if pin[0] else "Y"))
	elif canvas.picked.size()>1:
		selected_label.text="Выбрано объектов: %d" % canvas.picked.size()
	else:
		selected_label.text="Выберите трассу" if canvas.road_mode else "Выберите город или кружок"


func _refresh()->void:
	audit=model.audit()
	canvas.report=audit
	canvas.refresh()
	_refresh_selection()
	undo_button.disabled=model.past.is_empty()
	redo_button.disabled=model.future.is_empty()
	export_button.disabled=not audit.exportable
	summary.text="Геометрия прошла проверку" if audit.valid else "Есть нарушения"
	if not audit.score.is_empty():
		summary.text+="\nПовороты %d → %d   Длина %.0f → %.0f" % [model.before[3],audit.score[3],model.before[4],audit.score[4]]
	summary.add_theme_color_override("font_color",ACCENT if audit.valid else ERROR)
	issues.text="\n\n".join(audit.issues) if not audit.issues.is_empty() else "Игровые связи, тайлы, входы и пиксельные зазоры проверены."


func _undo()->void:
	canvas.cancel_route()
	model.undo()
	_refresh()


func _redo()->void:
	canvas.cancel_route()
	model.redo()
	_refresh()


func _apply_points()->void:
	if canvas.edge<0:return
	var points:=PackedVector2Array()
	for line:String in path_edit.text.split("\n",false):
		var pair:=line.split(",")
		if pair.size()!=2 or not pair[0].strip_edges().is_valid_int() or not pair[1].strip_edges().is_valid_int():
			_message("Введите две целые координаты через запятую на каждой строке.",true)
			return
		points.append(Vector2(pair[0].to_int(),pair[1].to_int()))
	var candidate:Dictionary=model.replace_route(canvas.edge,points)
	if candidate.is_empty():
		_message("Нужны хотя бы две разные точки внутри холста. Максимум 128 вершин.",true)
		return
	canvas.cancel_route()
	if model.commit(candidate):
		_refresh()
		_default_hint()


func _begin_route()->void:
	if canvas.edge<0:
		_message("Сначала выберите трассу.",true)
		return
	canvas.begin_route()
	_message("Щёлкните начало, затем промежуточные точки и конец. Tab меняет порядок поворота, Shift задаёт прямой отрезок, Esc отменяет.")


func _default_hint()->void:
	_message("Колесо — масштаб, средняя кнопка — панорама. "+("Вершины трасс можно перетащить." if canvas.road_mode else "Shift + щелчок — выбрать несколько, стрелки — сдвиг на пиксель."))


func _message(message:String,is_error:=false)->void:
	status.add_theme_color_override("font_color",ERROR if is_error else MUTED)
	status.text=message


func _open()->void:
	file_action="open"
	file_dialog.title="Открыть чертёж или черновик"
	file_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.current_dir=folder
	file_dialog.popup_centered_ratio(0.7)


func _save_dialog(checked:bool)->void:
	if checked and not audit.exportable:return
	file_action="export" if checked else "draft"
	file_dialog.title="Экспорт проверенного чертежа" if checked else "Сохранить черновик"
	file_dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.current_dir=folder
	file_dialog.current_file="%d_%s_%d_%s.json" % [model.descriptor.players,model.descriptor.center,model.descriptor.seed,"checked" if checked else "draft"]
	file_dialog.popup_centered_ratio(0.7)


func _file_selected(path:String)->void:
	if file_action=="open":
		_confirm_if_dirty(_read.bind(path))
		return
	if path.simplify_path().get_base_dir().nocasecmp_to(folder)!=0 or path.get_extension().to_lower()!="json":
		_message("Сохраняйте JSON в папку manual_boards, предложенную редактором.",true)
		return
	var data:Dictionary=model.checked_data() if file_action=="export" else model.draft_data()
	if data.is_empty():
		_message("Экспорт доступен после успешной проверки.",true)
		return
	var write_error:=_write_json(path,data)
	if write_error!=OK:
		_message("Ошибка записи: "+error_string(write_error),true)
		return
	saved=model.draft_data()
	_message("Сохранено · "+path)


static func _write_json(path:String,data:Dictionary)->Error:
	var temporary:=path+".pending"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data,"",true,true))
	var error:=file.get_error()
	file.close()
	if error==OK:error=DirAccess.rename_absolute(temporary,path)
	if error!=OK:DirAccess.remove_absolute(temporary)
	return error


func _read(path:String)->void:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>2000000:
		_message("Не удалось прочитать файл чертежа.",true)
		return
	var data=JSON.parse_string(file.get_as_text())
	if data is Dictionary:
		for index:int in rows.size():
			var row:Dictionary=rows[index]
			if row.seed!=data.get("seed") or row.players!=data.get("players"):continue
			var next:=Model.new()
			if not next.load_board(bank,row):break
			var candidate:=next.candidate_from(data)
			if candidate.is_empty():break
			next.commit(candidate)
			_set_board(index,next)
			_message("Открыто · "+path)
			return
	_message("Файл повреждён или относится к другой версии доски.",true)


func _shortcuts(event:InputEvent)->void:
	if not event is InputEventKey or not event.pressed or event.echo or not event.ctrl_pressed or file_dialog==null:return
	if file_dialog.visible or confirm.visible:return
	if event.keycode in [KEY_Z,KEY_Y] and path_edit.has_focus():return
	match event.keycode:
		KEY_O:_open()
		KEY_S:_save_dialog(event.shift_pressed)
		KEY_Z:
			if event.shift_pressed:_redo()
			else:_undo()
		KEY_Y:_redo()
		_:return
	root.set_input_as_handled()
