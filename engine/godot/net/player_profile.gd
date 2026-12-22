class_name PlayerProfile
extends RefCounted

## Профиль игрока: имя и герб. Герб рисуется прямо на фишке войска — это
## картинка 13x13 (как SchematicPainter.token), рисовать можно только внутри
## кружка; ободок остаётся тёмным, а незакрашенные пиксели заливаются цветом
## места (red/blue/...), чтобы чужие войска всё равно отличались по цвету.
## Закрасить кружок целиком нельзя: не меньше MIN_SEAT_PIXELS пикселей
## остаются цветом места (решение владельца, 2026-09-25).
##
## Профиль хранится у игрока (user://profile.cfg), в сетевой игре уходит в
## комнату (NetSession._profile_up) и раздаётся всем вместе с лобби.
##
## Герб передаётся строкой: 169 пикселей по 4 байта RGBA в шестнадцатеричном
## виде (1352 знака), построчно сверху вниз. Прозрачный пиксель — 00000000.
##
## Рубашка карт (back) — имя готового рисунка (CardBack.DESIGNS), открытого в
## коллекции (SkinCollection). "" — обычная рубашка CLASSIC.

const Metrics := preload("res://core/map/board_metrics.gd")
const SIZE := Metrics.DIAMETER
const RADIUS := Metrics.RADIUS
const LEGACY_SIZE := 9
const LEGACY_LENGTH := LEGACY_SIZE * LEGACY_SIZE * 8
const NAME_MAX := 12
const EMBLEM_LENGTH := SIZE * SIZE * 8
const PATH := "user://profile.cfg"
## Keep at least the former proportion of seat colour (12 / 37).
const MIN_SEAT_PIXELS := 32
## Русские буквы (владелец, 2026-09-29): для имён и фраз чата, в шрифте есть все.
const CYRILLIC_LETTERS := "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдеёжзийклмнопрстуфхцчшщъыьэюя"
## Имя рисуется пиксельным шрифтом: только знаки, которые в нём есть.
const NAME_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 -_.'" + CYRILLIC_LETTERS

## Профили за столом: цвет места -> {name, emblem}. Их читают экраны
## (EventLogPanel.player_name, фишки на доске); ставит game_scene/лобби.
static var seats: Dictionary = {}


## Можно ли красить пиксель: он внутри цветного кружка фишки (без ободка).
## Та же формула круга, что у SchematicPainter.disc с радиусом RADIUS - 1.
static func paintable(x: int, y: int) -> bool:
	var r := RADIUS - 1
	var dx := x - RADIUS
	var dy := y - RADIUS
	return dx * dx + dy * dy <= r * r + r


## Сколько всего пикселей можно красить (97 при фишке 13x13).
static func paintable_count() -> int:
	var n := 0
	for i in SIZE * SIZE:
		if paintable(i % SIZE, i / SIZE):
			n += 1
	return n


## Сколько пикселей можно закрасить, не нарушив MIN_SEAT_PIXELS.
static func max_painted() -> int:
	return paintable_count() - MIN_SEAT_PIXELS


static func painted_count(pixels: Array[Color]) -> int:
	var n := 0
	for i in mini(pixels.size(), SIZE * SIZE):
		if pixels[i].a > 0.5 and paintable(i % SIZE, i / SIZE):
			n += 1
	return n


static func blank_emblem() -> String:
	return "0".repeat(EMBLEM_LENGTH)


## Пиксели герба (SIZE*SIZE цветов; прозрачный — Color(0,0,0,0)).
static func emblem_pixels(emblem: String) -> Array[Color]:
	var out: Array[Color] = []
	out.resize(SIZE * SIZE)
	out.fill(Color(0, 0, 0, 0))
	var clean := clean_emblem(emblem)
	if clean == "":
		return out
	var bytes := clean.hex_decode()
	for i in SIZE * SIZE:
		if bytes[i * 4 + 3] != 0:
			out[i] = Color8(bytes[i * 4], bytes[i * 4 + 1], bytes[i * 4 + 2])
	return out


static func emblem_from_pixels(pixels: Array[Color]) -> String:
	var bytes := PackedByteArray()
	bytes.resize(SIZE * SIZE * 4)
	for i in mini(pixels.size(), SIZE * SIZE):
		var c := pixels[i]
		if c.a > 0.5 and paintable(i % SIZE, i / SIZE):
			bytes[i * 4] = c.r8
			bytes[i * 4 + 1] = c.g8
			bytes[i * 4 + 2] = c.b8
			bytes[i * 4 + 3] = 255
	return bytes.hex_encode()


static func is_blank(emblem: String) -> bool:
	return clean_emblem(emblem) == "" or clean_emblem(emblem) == blank_emblem()


## Герб из чужих рук (файл, сеть): неверный или закрашенный сильнее
## max_painted() — "", иначе пиксели вне кружка стёрты, прозрачность только
## 0 или 255.
static func clean_emblem(emblem: String) -> String:
	if emblem.length() == LEGACY_LENGTH:
		return _upgrade_emblem(emblem)
	if emblem.length() != EMBLEM_LENGTH:
		return ""
	for ch in emblem:
		if not "0123456789abcdefABCDEF".contains(ch):
			return ""
	var bytes := emblem.hex_decode()
	var painted := 0
	for i in SIZE * SIZE:
		if bytes[i * 4 + 3] == 0 or not paintable(i % SIZE, i / SIZE):
			for k in 4:
				bytes[i * 4 + k] = 0
		else:
			bytes[i * 4 + 3] = 255
			painted += 1
	if painted > max_painted():
		return ""
	return bytes.hex_encode()


## Centre saved 9x9 art without stretching it or overwriting the original file.
static func _upgrade_emblem(emblem: String) -> String:
	for ch in emblem:
		if not "0123456789abcdefABCDEF".contains(ch): return ""
	var bytes := emblem.hex_decode()
	var pixels: Array[Color] = []
	pixels.resize(SIZE*SIZE)
	pixels.fill(Color(0,0,0,0))
	var painted := 0
	var offset := (SIZE-LEGACY_SIZE)/2
	for i in LEGACY_SIZE*LEGACY_SIZE:
		var x := i%LEGACY_SIZE
		var y := i/LEGACY_SIZE
		if bytes[i*4+3] == 0 or (x-4)*(x-4)+(y-4)*(y-4) > 12: continue
		painted += 1
		pixels[(y+offset)*SIZE+x+offset] = Color8(bytes[i*4],bytes[i*4+1],bytes[i*4+2])
	return emblem_from_pixels(pixels) if painted <= 25 else ""


## Любимая карта (решение владельца, 2026-09-30): выбирается в коллекции,
## видна в профиле и в карточке игрока. Любая карта игры; неизвестная — "".
static func clean_favourite(cid: String) -> String:
	return cid if cid != "" and not CardLibrary.card_data(cid).is_empty() else ""


static func save_favourite(cid: String) -> int:
	var cfg := ConfigFile.new()
	cfg.load(path())
	cfg.set_value("profile", "favourite", clean_favourite(cid))
	return save_cfg(cfg)


static func favourite() -> String:
	return String(load_local()["favourite"])


## Предпочтительный бан поиска игры: полуколода, которую игрок не хочет видеть
## в рынке ("" — без бана). Хранится у игрока и уходит с каждым поиском.
static func save_ban(deck: String) -> int:
	var cfg := ConfigFile.new()
	cfg.load(path())
	cfg.set_value("profile", "ban", deck if GameSetup.available_half_decks().has(deck) else "")
	return save_cfg(cfg)


static func ban() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(path()) != OK:
		return ""
	var deck := String(cfg.get_value("profile", "ban", ""))
	return deck if GameSetup.available_half_decks().has(deck) else ""


## Рубашка из чужих рук (файл, сеть): имя известного рисунка, кроме CLASSIC;
## иначе "" (обычная рубашка).
static func clean_back(back: String) -> String:
	var design := CardBack.clean(back)
	return "" if design == CardBack.CLASSIC else design


static func clean_name(text: String) -> String:
	var out := ""
	for ch in text.strip_edges():
		if NAME_CHARS.contains(ch) and not (ch == " " and out.ends_with(" ")):
			out += ch
	return out.strip_edges().left(NAME_MAX).strip_edges()


static func clean(profile: Dictionary) -> Dictionary:
	return {
		"name": clean_name(String(profile.get("name", ""))),
		"emblem": clean_emblem(String(profile.get("emblem", ""))),
		"back": clean_back(String(profile.get("back", ""))),
		"colour": clean_colour(String(profile.get("colour", ""))),
		"shader": SkinCollection.clean_shader(profile.get("shader", "")),
		"arts": AltArts.clean_list(profile.get("arts", "")),
		"favourite": clean_favourite(String(profile.get("favourite", ""))),
	}


## Любимый цвет места (решение владельца, 2026-09-28): один из цветов игры
## или "" — всё равно какой. В сети сервер сажает за него, если может
## (GameRoom.prefer); за одним экраном он достаётся первому месту (seat_first).
static func clean_colour(colour: String) -> String:
	return colour if GameRoom.PLAYER_IDS.has(colour) else ""


## Цвета партии за одним экраном: любимый цвет — первым (у первого места
## профиль этого компьютера). Если его нет среди цветов, он заменяет первый.
static func seat_first(ids: Array[String], colour: String) -> Array[String]:
	var out := ids.duplicate()
	if clean_colour(colour) == "" or out.is_empty():
		return out
	if out.has(colour):
		out.erase(colour)
	else:
		out.pop_front()
	out.push_front(colour)
	return out


## Тесты подменяют файл профиля своим: сетевой тест проходит через настоящий
## NetSession, и тот записал бы рейтинг тестового сервера (1000) в профиль
## игрока (так и случилось 2026-09-26 — у владельца в меню «обнулился» рейтинг).
static var path_override := ""
## Account caches are separate from the untouched pre-account profile.
static var account_path := ""
static var saved_callback := Callable()


## Файл профиля. `-- --profile=2` в строке запуска — отдельный профиль (и свой
## ключ рейтинга): так два окна на одном компьютере — два разных игрока.
static func path() -> String:
	if path_override != "":
		return path_override
	if account_path != "":
		return account_path
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			return "user://profile_%s.cfg" % clean_name(arg.get_slice("=", 1)).replace(" ", "_")
	return PATH


## Запись файла профиля. Папку игры (user://) Godot создаёт при запуске, но
## бывает, что её нет (2026-10-18: у друга владельца «error 7» = файл не найден
## при первом сохранении) — тогда создаём её сами прямо перед записью.
static func save_cfg(cfg: ConfigFile) -> int:
	ensure_dir(path())
	var target := path()
	var err := cfg.save(target + ".tmp")
	if err == OK:
		err = DirAccess.rename_absolute(ProjectSettings.globalize_path(target + ".tmp"), ProjectSettings.globalize_path(target))
	if err == OK and saved_callback.is_valid(): saved_callback.call()
	return err


## Создаёт папку, в которой лежит файл (user://... или полный путь).
static func ensure_dir(file: String) -> int:
	var dir := ProjectSettings.globalize_path(file).get_base_dir()
	return OK if DirAccess.dir_exists_absolute(dir) else DirAccess.make_dir_recursive_absolute(dir)


static func load_local() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path()) != OK:
		return {"name": "", "emblem": "", "back": "", "colour": "", "shader": "", "arts": "", "favourite": ""}
	return clean({"name": cfg.get_value("profile", "name", ""), "emblem": cfg.get_value("profile", "emblem", ""),
		"back": cfg.get_value("profile", "back", ""), "colour": cfg.get_value("profile", "colour", ""),
		"shader": SkinCollection.active_shader(), "arts": SkinCollection.active_arts(),
		"favourite": cfg.get_value("profile", "favourite", "")})


## Профиль уже создан — есть имя. Файл сам по себе не в счёт: ключ рейтинга
## (key()) записывается в него и без имени.
static func has_local() -> bool:
	return String(load_local()["name"]) != ""


## Имя, герб и любимый цвет (если он передан); ключ рейтинга, рубашка и
## запомненный рейтинг в файле не трогаются.
static func save_local(profile: Dictionary) -> int:
	var p := clean(profile)
	var cfg := ConfigFile.new()
	cfg.load(path())
	cfg.set_value("profile", "name", p["name"])
	cfg.set_value("profile", "emblem", p["emblem"])
	if profile.has("colour"):
		cfg.set_value("profile", "colour", p["colour"])
	return save_cfg(cfg)


## Колесо чата (Tab зажат): фразы по сторонам — вверх, вправо, вниз, влево
## (решение владельца, 2026-09-29: 4 фразы до 30 знаков). Правятся в профиле,
## хранятся только у игрока; в партию уходит сам текст выбранной фразы.
const PHRASE_COUNT := 4
const PHRASE_MAX := 30
const DEFAULT_PHRASES: Array[String] = ["Well played!", "Thinking...", "Oops!", "Good luck, have fun!"]


## Только знаки пиксельного шрифта (ASCII без ^ ` { и кириллица), не длиннее
## PHRASE_MAX.
static func clean_phrase(text: String) -> String:
	var out := ""
	for ch in text:
		var c := ch.unicode_at(0)
		if (c >= 32 and c <= 124 and c != 94 and c != 96 and c != 123) or CYRILLIC_LETTERS.contains(ch):
			out += ch
	return out.strip_edges().left(PHRASE_MAX).strip_edges()


## Свои фразы колеса; пустая — фраза по умолчанию на её месте.
static func load_phrases() -> Array[String]:
	var out := load_phrase_overrides()
	for i in PHRASE_COUNT:
		if out[i] == "":
			out[i] = DEFAULT_PHRASES[i]
	return out


## Empty entries remain defaults; presentation may show a translated placeholder.
static func load_phrase_overrides() -> Array[String]:
	var cfg := ConfigFile.new()
	cfg.load(path())
	var saved: Variant = cfg.get_value("chat", "phrases", [])
	var out: Array[String] = []
	for i in PHRASE_COUNT:
		var text := ""
		if saved is Array and i < (saved as Array).size():
			text = clean_phrase(str((saved as Array)[i]))
		out.append(text)
	return out


static func save_phrases(phrases: Array) -> int:
	var clean_list: Array[String] = []
	for i in PHRASE_COUNT:
		clean_list.append(clean_phrase(str(phrases[i])) if i < phrases.size() else "")
	var cfg := ConfigFile.new()
	cfg.load(path())
	cfg.set_value("chat", "phrases", clean_list)
	return save_cfg(cfg)


## Выбранная рубашка (сейчас рубашка одна — CardBack.CLASSIC, это "").
static func save_back(back: String) -> int:
	var cfg := ConfigFile.new()
	cfg.load(path())
	cfg.set_value("profile", "back", clean_back(back))
	return save_cfg(cfg)


## Секретный ключ игрока для рейтинга (RatingBook). Создаётся при первом
## обращении и больше не меняется; никому, кроме сервера, не показывается.
static func key() -> String:
	var cfg := ConfigFile.new()
	cfg.load(path())
	var k := String(cfg.get_value("rating", "key", ""))
	if k.length() < 32:
		var bytes := Crypto.new().generate_random_bytes(16)
		k = bytes.hex_encode()
		cfg.set_value("rating", "key", k)
		save_cfg(cfg)
	return k


## Рейтинг, который сервер сообщил в последний раз (-1 — ещё не играл онлайн).
## Только для показа в меню: настоящий хранится на сервере.
static func cached_rating() -> int:
	var cfg := ConfigFile.new()
	cfg.load(path())
	return int(cfg.get_value("rating", "value", -1))


## Запомнить, что сервер сообщил: {rating, games, wins} (games/wins может не быть).
static func cache_stats(stats: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path())
	cfg.set_value("rating", "value", int(stats["rating"]))
	for field in ["games", "wins"]:
		if stats.has(field):
			cfg.set_value("rating", field, int(stats[field]))
	save_cfg(cfg)


## Для карточки игрока: {rating (-1 — ещё не играл онлайн), games, wins}.
static func cached_stats() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(path())
	return {"rating": int(cfg.get_value("rating", "value", -1)), "games": int(cfg.get_value("rating", "games", 0)),
		"wins": int(cfg.get_value("rating", "wins", 0))}


# --- звание по рейтингу ------------------------------------------------------

## Звания по рейтингу (2026-09-28): новичок с START=1000 — WARRIOR.
## [нижняя граница рейтинга, название, цвет камня].
const RANKS := [
	[0, "DRIDER", "8f563b"],
	[950, "WARRIOR", "9badb7"],
	[1050, "PRIESTESS", "639bff"],
	[1150, "MATRON", "f2d23c"],
	[1250, "TYRANT", "d77bba"],
]
const UNRANKED_COLOUR := "595652"
const RANK_ICON := 7


## Номер звания (0..RANKS.size()-1); -1 — рейтинга ещё нет.
static func rank_index(rating: int) -> int:
	if rating < 0:
		return -1
	var i := 0
	for n in RANKS.size():
		if rating >= int(RANKS[n][0]):
			i = n
	return i


static func rank_title(rating: int) -> String:
	var i := rank_index(rating)
	return "UNRANKED" if i < 0 else String(RANKS[i][1])


static func rank_colour(rating: int) -> Color:
	var i := rank_index(rating)
	return Color(UNRANKED_COLOUR if i < 0 else String(RANKS[i][2]))


## Значок звания: гранёный камень-ромб 7x7 цвета звания.
static func rank_icon(rating: int) -> Image:
	var colour := rank_colour(rating)
	var img := Image.create(RANK_ICON, RANK_ICON, false, Image.FORMAT_RGBA8)
	var c := RANK_ICON / 2
	for y in RANK_ICON:
		for x in RANK_ICON:
			var d := absi(x - c) + absi(y - c)
			if d > c:
				continue
			var px := colour
			if d == c:
				px = colour.darkened(0.55)
			elif x < c and y <= c or (x == c and y < c):
				px = colour.lightened(0.35)
			img.set_pixel(x, y, px)
	img.set_pixel(c - 1, c - 1, Color.WHITE)
	return img


# --- история онлайн-партий -----------------------------------------------------

## Replay-4 (владелец, 2026-10-09): история длиннее — по ней считается сводка
## по многим партиям. Строка ~3 КБ (значки игроков), реплей ~5 КБ (gzip):
## сто партий — около мегабайта.
const HISTORY_MAX := 100


## Последние партии, новые первыми. Хранится у игрока (в файле профиля).
static func history() -> Array:
	var cfg := ConfigFile.new()
	cfg.load(path())
	var list = cfg.get_value("history", "games", [])
	return list if list is Array else []


static func add_history(entry: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path())
	var list := history()
	list.push_front(entry)
	cfg.set_value("history", "games", list.slice(0, HISTORY_MAX))
	save_cfg(cfg)


## Выжимки партий для сводки (ReplayStats.summary_for): файл реплея -> выжимка;
## дописываются в строки истории с этим реплеем.
static func set_history_summaries(by_file: Dictionary) -> void:
	if by_file.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.load(path())
	var list := history()
	for game: Dictionary in list:
		var file := String(game.get("replay", ""))
		if file != "" and by_file.has(file):
			game["summary"] = by_file[file]
	cfg.set_value("history", "games", list)
	save_cfg(cfg)


## Место в итоге партии (result — место -> {vp, won}): победитель первый;
## иначе 1 + сколько игроков победили или набрали больше.
static func place_of(own_seat: String, result: Dictionary) -> int:
	var mine: Dictionary = result[own_seat]
	if bool(mine.get("won", false)):
		return 1
	# 2 на 2 (этап Team-5): проигравшая команда — вторая, оба её игрока.
	if String(mine.get("kind", "")) == RatingBook.TEAM:
		return 2
	var place := 1
	for pid: String in result:
		var r: Dictionary = result[pid]
		if pid != own_seat and (bool(r.get("won", false)) or int(r.get("vp", 0)) > int(mine.get("vp", 0))):
			place += 1
	return place


## Строка истории из итога партии (NetSession._rating): result — место ->
## {rating, delta, vp, won}, profiles — место -> {name, emblem}.
## Место: победитель первый; иначе 1 + сколько игроков победили или набрали больше.
static func history_entry(own_seat: String, result: Dictionary, profiles: Dictionary) -> Dictionary:
	var mine: Dictionary = result[own_seat]
	var players := []
	var place := place_of(own_seat, result)
	for pid: String in result:
		var r: Dictionary = result[pid]
		var p: Dictionary = profiles.get(pid, {})
		players.append({"seat": pid, "name": String(p.get("name", "")), "emblem": String(p.get("emblem", "")),
			"vp": int(r.get("vp", 0)), "won": bool(r.get("won", false))})
	players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["won"] and not b["won"] or (a["won"] == b["won"] and a["vp"] > b["vp"]))
	return {"time": int(Time.get_unix_time_from_system()), "seat": own_seat, "place": place,
		"vp": int(mine.get("vp", 0)), "won": bool(mine.get("won", false)), "rating": int(mine["rating"]),
		"delta": int(mine.get("delta", 0)), "unrated": bool(mine.get("unrated", false)), "players": players,
		"breakdown": (mine.get("breakdown", {}) as Dictionary).duplicate(),
		"half_decks": (mine.get("half_decks", []) as Array).duplicate(), "ic_cards": int(mine.get("ic_cards", 0)),
		"kind": String(mine.get("kind", ""))}


# --- статистика по самой игре -------------------------------------------------

## Статьи VP (Scoring.breakdown) в порядке показа.
const VP_PARTS := ["sites", "total_control", "trophies", "deck", "inner_circle", "tokens"]


## Накопленное за все онлайн-партии с разбивкой VP (пункт 3, 2026-09-28):
## {games, vp, parts: статья -> сумма, decks: полуколода -> {games, wins},
##  best_vp, most_trophies, most_ic}. Средние считает экран: сумма / games.
static func totals() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(path())
	return clean_totals(cfg.get_value("totals", "all", {}))


## Суммы в полном виде (недостающие поля — нули). Так же их хранит сервер
## (ProfileBook) для чужих профилей.
static func clean_totals(t: Variant) -> Dictionary:
	var out: Dictionary = (t as Dictionary).duplicate(true) if t is Dictionary else {}
	for key in ["games", "vp", "best_vp", "most_trophies", "most_ic"]:
		out[key] = int(out.get(key, 0))
	for key in ["parts", "decks"]:
		if not out.get(key) is Dictionary:
			out[key] = {}
	return out


## Суммы t плюс партия entry (строка истории). Партия без разбивки (старый
## сервер) не в счёт.
static func merge_totals(t_in: Variant, entry: Dictionary) -> Dictionary:
	var t := clean_totals(t_in)
	var parts: Dictionary = entry.get("breakdown", {})
	if parts.is_empty():
		return t
	t["games"] += 1
	t["vp"] += int(entry.get("vp", 0))
	for key: String in VP_PARTS:
		t["parts"][key] = int(t["parts"].get(key, 0)) + int(parts.get(key, 0))
	for deck in entry.get("half_decks", []):
		var d: Dictionary = t["decks"].get(String(deck), {"games": 0, "wins": 0})
		d["games"] = int(d["games"]) + 1
		d["wins"] = int(d["wins"]) + (1 if entry.get("won", false) else 0)
		t["decks"][String(deck)] = d
	t["best_vp"] = maxi(t["best_vp"], int(entry.get("vp", 0)))
	t["most_trophies"] = maxi(t["most_trophies"], int(parts.get("trophies", 0)))
	t["most_ic"] = maxi(t["most_ic"], int(entry.get("ic_cards", 0)))
	return t


## Средние VP за партию по статьям (VP_PARTS) — оси многоугольника.
static func averages(t: Dictionary) -> Dictionary:
	var out := {}
	var games := int(t.get("games", 0))
	for key: String in VP_PARTS:
		out[key] = float((t.get("parts", {}) as Dictionary).get(key, 0)) / games if games > 0 else 0.0
	return out


## Добавить партию к накопленному.
static func add_totals(entry: Dictionary) -> void:
	var t := merge_totals(totals(), entry)
	var cfg := ConfigFile.new()
	cfg.load(path())
	cfg.set_value("totals", "all", t)
	save_cfg(cfg)


static func name_of(seat: String) -> String:
	return String((seats.get(seat, {}) as Dictionary).get("name", ""))


static func emblem_of(seat: String) -> String:
	return String((seats.get(seat, {}) as Dictionary).get("emblem", ""))


static func back_of(seat: String) -> String:
	return String((seats.get(seat, {}) as Dictionary).get("back", ""))


## Включённый шейдер игрока за столом (SkinCollection.SHADERS, "" — нет).
static func shader_of(seat: String) -> String:
	return SkinCollection.clean_shader((seats.get(seat, {}) as Dictionary).get("shader", ""))


## Включённый арт карты cid у игрока за столом ("" — оригинальный): тот, что
## игрок выбрал в коллекции, пришёл с его профилем.
static func art_of(seat: String, cid: String) -> String:
	var list := String((seats.get(seat, {}) as Dictionary).get("arts", ""))
	return String(AltArts.list_to_map(list).get(cid, ""))
