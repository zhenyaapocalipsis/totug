extends TextureRect

signal docked

const ENTER_TIME := 0.30
const HOLD_TIME := 0.85
const EXIT_TIME := 0.38
const REFLOW_TIME := 0.12

var _motion: Tween
var _dwell: Tween
var _slot: CardView
var _feed: TurnFeed
var _departing := false
var _arriving := false
var card_id: String
var _find_choice_card: Callable
var _choice_card: CardView
var _choice_owner := ""
var _dock_start: Rect2
var _dock_rect: Rect2
var _dock_time := 0.0
var _dock_duration := ENTER_TIME
var _docked := false
var _dock_target: Rect2
var _target_candidate: Rect2
var _target_stable_frames := 0
var _reflowing := false
var _reflow_start: Rect2
var _reflow_target: Rect2
var _reflow_time := 0.0


func _init(cid: String, face: Texture2D) -> void:
	card_id = cid
	texture = face
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_process(false)


## Старт в координатах экрана, посадка в координатах слоя карты.
func enter(from: Rect2, stage: Rect2) -> void:
	_arriving = true
	global_position = from.position
	size = from.size
	var start := get_rect()
	_motion = create_tween()
	_motion.tween_method(func(t: float):
		size = start.size.lerp(stage.size, t).round()
		position = (start.get_center().lerp(stage.get_center(), t) - size * 0.5
			- Vector2(0, 14.0 * sin(t * PI))).round(),
		0.0, 1.0, ENTER_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_callback(func():
		_arriving = false
		_dock_start = get_global_rect()
		_dock_rect = _dock_start)


func park_at(slot: CardView, feed: TurnFeed) -> void:
	_slot = slot
	_feed = feed
	_slot.modulate.a = 0.0
	_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE


func hold_then_depart() -> void:
	_dwell = create_tween()
	_dwell.tween_interval(ENTER_TIME + HOLD_TIME)
	_dwell.tween_callback(depart)


func is_docking() -> bool:
	return _find_choice_card.is_valid()


func is_docked() -> bool:
	return _docked


## A new question rebuilds the thumbnail before its containers have been sorted.
## Keep the old face on screen until the new rectangle settles, then slide quickly.
func refresh_dock() -> void:
	if not is_docking() or not _docked:
		return
	var target: CardView = _find_choice_card.call()
	if target == null:
		return
	target.modulate.a = 0.0
	_reflowing = true
	_reflow_start = _dock_rect
	_reflow_target = Rect2()
	_reflow_time = 0.0
	_target_candidate = Rect2()
	_target_stable_frames = 0
	size = _dock_rect.size
	global_position = _dock_rect.position
	show()


func _follow_dock(target: CardView, rect: Rect2, delta: float) -> void:
	if not _reflowing and rect.is_equal_approx(_dock_rect):
		target.modulate.a = 1.0
		hide()
		return
	target.modulate.a = 0.0
	show()
	if rect != _target_candidate:
		_target_candidate = rect
		_target_stable_frames = 0
		_reflow_start = _dock_rect
		_reflow_target = Rect2()
		_reflow_time = 0.0
	elif delta > 0.0:
		_target_stable_frames += 1
	if _target_stable_frames < 2:
		return
	if not _reflow_target.has_area():
		_reflow_target = rect
	_reflowing = true
	_reflow_time = minf(REFLOW_TIME, _reflow_time + delta)
	var t := 1.0 - pow(1.0 - _reflow_time / REFLOW_TIME, 3.0)
	_dock_rect = Rect2(_reflow_start.position.lerp(_reflow_target.position, t).round(),
		_reflow_start.size.lerp(_reflow_target.size, t).round())
	size = _dock_rect.size
	global_position = _dock_rect.position
	if _reflow_time >= REFLOW_TIME:
		_dock_rect = rect
		_reflowing = false
		target.modulate.a = 1.0
		hide()


## Reserve the source thumbnail in the layout while the flight owns its face.
## The question and its input open only after the docked signal.
func dock_to(find_choice_card: Callable, owner: String) -> void:
	_find_choice_card = find_choice_card
	_choice_owner = owner
	_dock_start = get_global_rect()
	_dock_rect = _dock_start
	set_process(true)
	_process(0.0)


func _process(delta: float) -> void:
	if not is_docking():
		return
	var target: CardView = _find_choice_card.call()
	if target != _choice_card:
		_show_choice_card()
		_choice_card = target
		if target != null and target.owner_seat != _choice_owner:
			target.set_card_owner(_choice_owner)
	if target == null:
		visible = _arriving
		return
	var rect := target.get_global_rect()
	if not rect.has_area():
		target.modulate.a = 0.0
		visible = _arriving
		return
	if _docked:
		_follow_dock(target, rect, delta)
		return
	# Containers may take more than one sort to settle after a prompt change.
	# Lock the endpoint once; text reflow must not bend or jerk the slide.
	if rect != _target_candidate:
		_target_candidate = rect
		_target_stable_frames = 0
	elif delta > 0.0:
		_target_stable_frames += 1
	# Finish the shared play entrance before sliding to the question.
	# The source thumbnail stays hidden throughout both parts.
	if _arriving:
		target.modulate.a = 0.0
		show()
		return
	if not _dock_target.has_area():
		if _target_stable_frames < 2:
			target.modulate.a = 0.0
			show()
			return
		_dock_target = rect
	elif _target_stable_frames >= 2 and rect != _dock_target:
		_dock_start = _dock_rect
		_dock_target = rect
		_dock_time = 0.0
		_dock_duration = REFLOW_TIME
	_dock_time = minf(_dock_duration, _dock_time + delta)
	if _dock_time >= _dock_duration:
		_dock_rect = _dock_target
		if rect != _dock_target:
			size = _dock_rect.size
			global_position = _dock_rect.position
			target.modulate.a = 0.0
			show()
			return
		target.modulate.a = 1.0
		hide()
		_docked = true
		docked.emit()
		return
	var t := 1.0 - pow(1.0 - _dock_time / _dock_duration, 3.0)
	_dock_rect = Rect2(_dock_start.position.lerp(_dock_target.position, t).round(),
		_dock_start.size.lerp(_dock_target.size, t).round())
	size = _dock_rect.size
	global_position = _dock_rect.position
	target.modulate.a = 0.0
	show()


func _show_choice_card() -> void:
	if is_instance_valid(_choice_card):
		_choice_card.modulate.a = 1.0


## A newer play owns the stage immediately, even if this card was still exiting.
func finish_immediately() -> void:
	if _motion != null:
		_motion.kill()
	if _dwell != null:
		_dwell.kill()
	_find_choice_card = Callable()
	set_process(false)
	_show_choice_card()
	if is_instance_valid(_slot):
		_slot.modulate.a = 1.0
		_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	hide()
	queue_free()


func depart() -> void:
	if _departing:
		return
	_departing = true
	if _dwell != null:
		_dwell.kill()
	if is_docking():
		_find_choice_card = Callable()
		set_process(false)
		_show_choice_card()
		size = _dock_rect.size
		global_position = _dock_rect.position
		show()
	if not is_instance_valid(_slot) or not _slot.is_inside_tree():
		queue_free()
		return
	# Сводка может прокрутиться в ходе полёта. Целимся в актуальное место
	# карты и заканчиваем у края, если игрок сейчас читает старые ходы.
	var start := get_global_rect()
	if _motion != null:
		_motion.kill()
	_motion = create_tween()
	_motion.tween_method(func(t: float):
		if not is_instance_valid(_slot) or not _slot.is_inside_tree():
			modulate.a = 0.0
			return
		var target := _slot.get_global_rect()
		var visible_area := _feed.card_viewport_rect()
		var center := target.get_center()
		var visible_target := visible_area.has_point(center)
		if not visible_target:
			center = center.clamp(visible_area.position, visible_area.end)
		size = start.size.lerp(target.size, t).round()
		# Travel below the board first, then up inside the feed column.
		var corner := Vector2(center.x, start.get_center().y)
		var point := start.get_center().lerp(corner, minf(t * 2.0, 1.0))
		if t > 0.5:
			point = corner.lerp(center, (t - 0.5) * 2.0)
		global_position = (point - size * 0.5).round()
		modulate.a = 1.0 if visible_target else 1.0 - t,
		0.0, 1.0, EXIT_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_callback(func():
		if is_instance_valid(_slot):
			_slot.modulate.a = 1.0
			_slot.mouse_filter = Control.MOUSE_FILTER_PASS
			_slot.flash_arrival()
		queue_free())
