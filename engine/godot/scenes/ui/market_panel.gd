class_name MarketPanel
extends PanelContainer

## Маркет: 8 открытых карт дисплея плюс общие стопки — House Guard и
## Priestess of Lolth (рулбук стр. 4 шаг 3 и стр. 13). Стопки лежат СВОИМИ
## местами, а не в слотах дисплея, и не пополняются из колоды маркета,
## поэтому показаны отдельным рядом с остатком стопки.
##
## Колонка узкая, карты мелкие и тянутся под доступное место; прочитать карту
## можно наведением (CardPreview). Прокрутки нет: она резала карты пополам.
##
## Слоты живут всю партию: панель не сносит карты и не строит их заново, а
## перекладывает в уже стоящий слот другую карту. Поэтому купленную карту
## видно — на её месте новая ВЪЕЗЖАЕТ со вспышкой (CardView.flash_arrival), а
## не бесшумно подменяется. Заодно щелчок больше не может уйти в узел, который
## уже помечен на удаление, но до конца кадра ещё лежит в дереве.

signal market_card_clicked(index: int)
signal supply_card_clicked(card_id: String)
## Щелчок по карте, когда карта задала вопрос "выбери карту на рынке" —
## это ответ на вопрос (номер карты), а не покупка.
signal choice_clicked(index: int)

## Слот карты маркета — мелкое лицо карты целиком, пиксель в пиксель
## (решение владельца, 2026-09-22: карты рынка не обрезаются). Слоты не
## тянутся. Рынок в два столбца (решение владельца, 2026-09-24): дисплей —
## четыре ряда, под ним отдельный ряд общих стопок.
const L10n := preload("res://scenes/localization.gd")
const GameText := preload("res://scenes/game_text.gd")

const SLOT := Vector2i(CardView.MINI_SIZE)
## Отступ панели ровно в пиксель.
const PAD := 1
## Слотов дисплея столько же, сколько карт в маркете. Ghost — верхнюю
## сожранную карту, которую можно купить (Ghost, Relentless Nightmare), —
## показывает стопка DEVOUR (GameScreen, владелец 2026-11-03): в ряду стопок
## рынка она растила рынок, и таблица игроков схлопывалась так, что игрока
## нельзя было выбрать целью.
const DISPLAY_SLOTS := Market.DISPLAY_SIZE
const COLUMNS := 2
const CARD_GAP := 2
const SECTION_GAP := 0
## Ширина панели: два слота, промежутки между ними и рамка. По ней же
## GameScreen задаёт ширину всей правой колонки.
const WIDTH := SLOT.x * COLUMNS + CARD_GAP * (COLUMNS - 1) + PAD * 2
## Фишки на карте рынка (Blue Slaad, Performer Maestro): ромбик шпиона и
## фишки войск размером как в текущем банке досок, с пикселем зазора.
const SPY_SIDE := 10.0
const Metrics := preload("res://core/map/board_metrics.gd")
const TOKEN_PITCH := Metrics.TROOP_PITCH
const TOKENS_PER_ROW := int((CardView.MINI_ART.z-CardView.MINI_ART.x-1)/TOKEN_PITCH)
const TOKEN_ROWS := int((CardView.MINI_ART.w-CardView.MINI_ART.y-1)/TOKEN_PITCH)

## Картинки фишек войск по цвету и эмблеме хозяина.
var _half_decks: Array = []
var _token_cache: Dictionary = {}

var _grid: GridContainer
var _supply_row: GridContainer
## Надпись MARKET: по наведению — из каких полуколод собран рынок партии.
var _title: SpineLabel
## По слоту на карту дисплея; по слоту на общую стопку.
var _cards: Array[CardView] = []
var _empties: Array[Control] = []
var _boxes: Array[Control] = []
var _supply_cards: Array[CardView] = []
var _supply_counts: Array[Label] = []
## Сейчас на рынке отвечают на вопрос карты (см. choice_clicked).
var _choosing := false


func _init() -> void:
	L10n.events.changed.connect(_refresh_half_decks)
	add_theme_stylebox_override("panel", GameScreen.zone_style(PAD))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", SECTION_GAP)
	add_child(col)

	var market_row := HBoxContainer.new()
	market_row.add_theme_constant_override("separation", CARD_GAP)
	market_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(market_row)
	_title = SpineLabel.new()
	market_row.add_child(_title)
	L10n.bind(_title, "market.title")

	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", CARD_GAP)
	_grid.add_theme_constant_override("v_separation", 0)
	market_row.add_child(_grid)

	for i in range(DISPLAY_SLOTS):
		var box := _make_slot()
		_grid.add_child(box)
		_boxes.append(box)
		_cards.append(null)
		_empties.append(box.get_child(0))

	var supply_section := HBoxContainer.new()
	supply_section.add_theme_constant_override("separation", CARD_GAP)
	supply_section.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(supply_section)
	var supply_title := SpineLabel.new()
	supply_section.add_child(supply_title)
	L10n.bind(supply_title, "market.supply")
	_supply_row = GridContainer.new()
	_supply_row.columns = COLUMNS
	_supply_row.add_theme_constant_override("h_separation", CARD_GAP)
	supply_section.add_child(_supply_row)
	for cid: String in Supplies.PURCHASABLE:
		var slot := Control.new()
		slot.custom_minimum_size = SLOT
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_supply_row.add_child(slot)
		var card := CardView.new(cid, SLOT.x, SLOT.y)
		card.hover_full = true
		card.frame_outset = -0.5
		card.set_live(true)
		card.set_anchors_preset(Control.PRESET_FULL_RECT)
		card.refused.connect(func(_cid: String): card.shake_refusal())
		card.pressed.connect(func(clicked: String): supply_card_clicked.emit(clicked))
		_supply_cards.append(card)
		slot.add_child(card)
		var count := Label.new()
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(count)
		count.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		count.offset_top = -11
		count.offset_bottom = 0
		count.offset_left = 3
		count.add_theme_color_override("font_outline_color", PixelTheme.BG)
		count.add_theme_constant_override("outline_size", 2)
		_supply_counts.append(count)

	# Стопку Insane Outcast в маркете не показываем вовсе (решение владельца,
	# 2026-09-19): её не вербуют, карты раздают её сами при розыгрыше.


## Полуколоды рынка этой партии (board_snapshot "half_decks") — подсказкой при
## наведении на MARKET (владелец, 2026-10-19). Одна полуколода дважды — "×2".
func set_half_decks(decks: Array) -> void:
	_half_decks = decks.duplicate()
	_refresh_half_decks()


func _refresh_half_decks() -> void:
	var decks := _half_decks
	var lines := PackedStringArray()
	var seen: Array = []
	for deck in decks:
		if seen.has(deck):
			continue
		seen.append(deck)
		var n := decks.count(deck)
		var message := SetupScreen.deck_message(String(deck))
		lines.append(L10n.text(message.l10n_key, message.get("parameters", {})) + (" ×%d" % n if n > 1 else ""))
	_title.tooltip_text = L10n.text("market.halves", {"decks": "\n".join(lines)}) if not lines.is_empty() else ""
	_title.mouse_filter = Control.MOUSE_FILTER_PASS if not lines.is_empty() else Control.MOUSE_FILTER_IGNORE


func update_from_view(view: Dictionary) -> void:
	var market: Dictionary = view["market"]
	var display: Array = market["display"]
	var legal: Dictionary = view.get("legal", {})
	var affordable: Array = legal.get("recruit_market", [])
	# Вопрос "выбери карту на рынке" (devour): кликаются и подсвечены золотом
	# только карты-варианты (решение владельца, 2026-09-27). Варианты сервер
	# присылает только решающему, так что у остальных рынок просто заперт.
	var pd: Dictionary = view.get("pending_decision", {})
	_choosing = String(pd.get("tag", "")) == "market" and not (pd.get("legal_options", []) as Array).is_empty()
	if _choosing:
		affordable = pd["legal_options"]
	L10n.bind(_title, "market.deck", {"count": int(market["deck_size"])}, "detail")

	var market_spies: Dictionary = view.get("market_spies", {})
	var market_troops: Dictionary = view.get("market_troops", {})
	var costs: Array = view.get("market_costs", [])
	for i in range(DISPLAY_SLOTS):
		var cid: String = String(display[i]) if i < display.size() else ""
		_fill_slot(i, cid, affordable.has(i))
		if cid != "":
			_cards[i].set_cost_now(int(costs[i]) if i < costs.size() else -1)
		_mark_spy(i, String(market_spies.get(i, market_spies.get(str(i), ""))))
		_mark_troops(i, market_troops.get(i, market_troops.get(str(i), {})))

	var supplies: Dictionary = view.get("supplies", {})
	var affordable_supply: Array = legal.get("recruit_supply", [])
	for k in range(Supplies.PURCHASABLE.size()):
		var sid: String = Supplies.PURCHASABLE[k]
		var left: int = int(supplies.get(sid, 0))
		_supply_counts[k].text = "×%d" % left
		_supply_cards[k].set_clickable(left > 0 and affordable_supply.has(sid), false)
		_supply_counts[k].add_theme_color_override("font_color",
			PixelTheme.TEXT if left > 0 else PixelTheme.DANGER)


## Где на экране лежит карта слота — чтобы от неё запустить полёт в сброс.
## Пустой прямоугольник, если слота с таким номером нет или он пуст.
func card_rect(index: int) -> Rect2:
	var i := index
	if i < 0 or i >= _cards.size() or _cards[i] == null or not _cards[i].visible:
		return Rect2()
	return _cards[i].get_global_rect()


## Какая карта лежит в слоте — её копию запускают в полёт.
func card_id_at(index: int) -> String:
	var i := index
	if i < 0 or i >= _cards.size() or _cards[i] == null or not _cards[i].visible:
		return ""
	return _cards[i].card_id


## То же для карты общей стопки.
func supply_rect(cid: String) -> Rect2:
	var k: int = Supplies.PURCHASABLE.find(cid)
	if k < 0:
		return Rect2()
	return _supply_cards[k].get_global_rect()


## Кладёт в слот карту cid (пустая строка — слот пуст). Если карта в слоте
## сменилась, новая въезжает со вспышкой.
func _fill_slot(i: int, cid: String, can_buy: bool) -> void:
	if cid == "":
		_empties[i].visible = true
		if _cards[i] != null:
			_cards[i].visible = false
		return
	_empties[i].visible = false
	var card := _ensure_card(i, cid)
	card.visible = true
	if card.card_id != cid:
		card.set_card(cid)
		card.flash_arrival()
	card.set_clickable(can_buy)


## Карта слота, созданная при первой надобности. Пересоздаётся, только если у
## новой карты лицо другого рода (пиксельное против запасной вёрстки из
## надписей) — переложить такое в уже готовый узел нельзя.
func _ensure_card(i: int, cid: String) -> CardView:
	var card: CardView = _cards[i]
	if card != null and card.is_pixel() != (CardView.mini_texture(cid) != null):
		_boxes[i].remove_child(card)
		card.queue_free()
		card = null
	if card == null:
		card = CardView.new(cid, SLOT.x, SLOT.y)
		card.frame_outset = -0.5
		card.hover_full = true   # полная карта по наведению, без Alt
		card.set_live(true)   # цена со скидкой и живой текст (CardLive)
		card.set_anchors_preset(Control.PRESET_FULL_RECT)
		# Не хватает Influence — карта дёргается и краснеет, вместо того чтобы
		# молча ничего не сделать.
		card.refused.connect(func(_cid: String): card.shake_refusal())
		var index := i
		card.pressed.connect(func(_cid: String):
			if _choosing:
				choice_clicked.emit(index)
			else:
				market_card_clicked.emit(index))
		_boxes[i].add_child(card)
		_cards[i] = card
		card.flash_arrival()
	return card


## FAR REALM (Blue Slaad): шпион игрока owner на карте слота ("" — нет).
## Настоящий ромбик шпиона цвета хозяина, как на доске, в левом верхнем углу
## арта (в углу карты закрывал бы цену); соперник покупает её только за 3 Power.
func _mark_spy(i: int, owner: String) -> void:
	var mark: Control = _boxes[i].get_node_or_null("MarketSpy")
	if owner == "":
		if mark != null:
			mark.visible = false
		return
	if mark == null:
		mark = Control.new()
		mark.name = "MarketSpy"
		mark.mouse_filter = Control.MOUSE_FILTER_PASS  # ради подсказки
		mark.position = Vector2(CardView.MINI_ART.x + 1, CardView.MINI_ART.y + 1)
		mark.size = Vector2(SPY_SIDE, SPY_SIDE)
		mark.draw.connect(func(): _draw_spy_token(mark))
		_boxes[i].add_child(mark)
	_boxes[i].move_child(mark, -1)
	mark.set_meta("owner", owner)
	L10n.bind(mark, "market.spy", {"name": GameText.player_message(owner)}, "tooltip_text")
	mark.visible = true
	mark.queue_redraw()


## Ромбик шпиона, как рисует доска (BoardPanel._draw_spies): цвет хозяина,
## тёмный контур.
static func _draw_spy_token(mark: Control) -> void:
	var d := SPY_SIDE * 0.5
	var at := Vector2(d, d)
	var diamond := PackedVector2Array([
		at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0)])
	var inner := PackedVector2Array([
		at + Vector2(0, -d + 1), at + Vector2(d - 1, 0), at + Vector2(0, d - 1), at + Vector2(-d + 1, 0)])
	mark.draw_colored_polygon(diamond, Color(0.04, 0.03, 0.06))
	mark.draw_colored_polygon(inner, BoardPanel.colour(String(mark.get_meta("owner")), Color(0.7, 0.7, 0.7)))


## CHULT (Performer Maestro): войска игроков на карте слота — {игрок: n}.
## Настоящие фишки войск, как на схеме доски (цвет и эмблема хозяина), рядом в
## левом нижнем углу арта, лишние — рядом выше; своим дешевле, чужим дороже.
func _mark_troops(i: int, troops: Dictionary) -> void:
	var mark: Control = _boxes[i].get_node_or_null("MarketTroops")
	if troops.is_empty():
		if mark != null:
			mark.visible = false
		return
	if mark == null:
		mark = Control.new()
		mark.name = "MarketTroops"
		mark.mouse_filter = Control.MOUSE_FILTER_PASS  # ради подсказки
		mark.draw.connect(func(): _draw_troop_tokens(mark))
		_boxes[i].add_child(mark)
	_boxes[i].move_child(mark, -1)
	var tokens: Array = []
	var total := 0
	for pid in troops:
		total += int(troops[pid])
	var crowded := total > TOKENS_PER_ROW * TOKEN_ROWS
	for pid in troops:
		var count := int(troops[pid])
		if crowded:
			tokens.append([String(pid), count])
		else:
			for k in count:
				tokens.append([String(pid), 1])
	var rows := ceili(float(tokens.size()) / TOKENS_PER_ROW)
	var cols := mini(tokens.size(), TOKENS_PER_ROW)
	mark.size = Vector2(cols * TOKEN_PITCH - 1, rows * TOKEN_PITCH - 1)
	mark.position = Vector2(CardView.MINI_ART.x + 1, CardView.MINI_ART.w - 1 - mark.size.y)
	mark.set_meta("tokens", tokens)
	L10n.bind(mark, "market.troops", {}, "tooltip_text")
	mark.visible = true
	mark.queue_redraw()


## Фишки рядами снизу вверх; картинки фишек — те же, что у схемы доски.
func _draw_troop_tokens(mark: Control) -> void:
	var tokens: Array = mark.get_meta("tokens", [])
	for k in tokens.size():
		var pid := String(tokens[k][0])
		var colour := BoardPanel.troop_colour(pid)
		var emblem := "" if pid == GameState.WHITE else PlayerProfile.emblem_of(pid)
		var key := colour.to_html() + emblem
		if not _token_cache.has(key):
			_token_cache[key] = ImageTexture.create_from_image(SchematicPainter.token(colour, emblem))
		var row := k / TOKENS_PER_ROW
		var col := k % TOKENS_PER_ROW
		var at := Vector2(col * TOKEN_PITCH, mark.size.y + 1 - (row + 1) * TOKEN_PITCH)
		mark.draw_texture(_token_cache[key], at)
		var count := int(tokens[k][1])
		if count > 1:
			var text := str(count)
			var font := mark.get_theme_default_font()
			var width := ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelTheme.SIZE).x)
			var x := at.x + Metrics.TROOP_DIAMETER - width
			var bottom := at.y + Metrics.TROOP_DIAMETER
			mark.draw_rect(Rect2(x - 1, bottom - PixelTheme.SIZE, width + 1, PixelTheme.SIZE), PixelTheme.PANEL_LO)
			mark.draw_string(font, Vector2(x, bottom - 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelTheme.SIZE, PixelTheme.TEXT)


## Пустой слот: подложка с надписью «empty». Карта кладётся поверх неё.
static func _make_slot() -> Control:
	var box := Control.new()
	box.custom_minimum_size = SLOT
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var empty := PanelContainer.new()
	empty.set_anchors_preset(Control.PRESET_FULL_RECT)
	empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	empty.add_theme_stylebox_override("panel",
		PixelTheme.box(PixelTheme.PANEL_LO, PixelTheme.BORDER, 1, 1, 1))
	var label := Label.new()
	L10n.bind(label, "market.empty")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", PixelTheme.TEXT_OFF)
	empty.add_child(label)
	box.add_child(empty)
	return box
