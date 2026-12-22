class_name RatingBook
extends RefCounted

## Рейтинг онлайн-партий (решение владельца, 2026-12-22): его ведёт только
## выделенный сервер. Игрока узнаём по секретному ключу из его профиля
## (PlayerProfile.key) — чужое имя взять можно, чужой рейтинг нет. Сервер
## хранит не сам ключ, а его хеш: это и есть номер учётной записи.
##
## Во всех режимах — принцип Gremlins: проигравшие платят за отставание по VP,
## победители делят потери и получают бонус за более сильных соперников.
## 2v2 считается как дуэль команд (средние рейтинги, общие итоговые VP).

const START := 1000
const SCORE_SCALE := 20.0
const BONUS_MAX := 10.0
const BONUS_RATING_GAP := 400.0
const PATH := "user://ratings.json"

## Учётная запись -> {name, rating, games, wins}.
var accounts: Dictionary = {}
## Занятые имена (решение владельца, 2026-09-26: имя в сети у каждого своё).
## Имя в нижнем регистре -> учётная запись. Отдельный файл рядом с рейтингами
## (ratings_names.json), чтобы не менять формат ratings.json.
var names: Dictionary = {}
var _path := PATH
var _names_path := ""
## Мировые рекорды (RecordBook) — свой файл рядом (ratings_records.json).
var records: RecordBook
## Друзья и почта (FriendBook) — тоже свой файл рядом (ratings_friends.json).
var friends: FriendBook
## Профили для чужих глаз (ProfileBook) — ratings_profiles.json.
var profiles: ProfileBook


func _init(path: String = PATH) -> void:
	_path = path
	_names_path = path.get_basename() + "_names.json"
	accounts = _read(_path)
	names = _read(_names_path)
	records = RecordBook.new(path.get_basename() + "_records.json")
	friends = FriendBook.new(path.get_basename() + "_friends.json")
	profiles = ProfileBook.new(path.get_basename() + "_profiles.json")


static func _read(file_path: String) -> Dictionary:
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func save() -> void:
	_write(_path, accounts)


static func _write(file_path: String, data: Dictionary) -> void:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))


## Занять имя за учётной записью. false — имя уже занято другой записью.
## Прежнее имя этой записи освобождается: сменил имя — старое снова свободно.
## Регистр не важен (Vasya = VASYA). Пустое имя и игрок без ключа — не
## занимают ничего.
func claim_name(account: String, player_name: String) -> bool:
	var id := name_id(player_name)
	if id == "" or account == "":
		return true
	var owner := String(names.get(id, ""))
	if owner == account:
		return true
	if owner != "":
		return false
	for old: String in names.keys():
		if names[old] == account:
			names.erase(old)
	names[id] = account
	_write(_names_path, names)
	return true


## Учётная запись уже известна серверу: играла рейтинговую партию или заняла
## имя. Неизвестная — новая (этап Sec-2: новых с одного IP в сутки — немного).
## У записи всегда не больше одного имени: claim_name освобождает прежнее.
func knows(account: String) -> bool:
	return accounts.has(account) or names.values().has(account)


## Кириллические буквы, которые выглядят как латинские (после to_lower).
const LOOKALIKES := {"а": "a", "в": "b", "е": "e", "ё": "e", "к": "k", "м": "m", "н": "h", "о": "o",
	"р": "p", "с": "c", "т": "t", "у": "y", "х": "x"}


## Ключ имени для занятости: без регистра, а русские буквы-двойники считаются
## латинскими — иначе «Вов» кириллицей выдавал бы себя за чужого «Bob».
static func name_id(player_name: String) -> String:
	var id := ""
	for ch in player_name.strip_edges().to_lower():
		id += String(LOOKALIKES.get(ch, ch))
	return id


## Номер учётной записи по ключу игрока ("" — ключа нет или он негодный).
static func account_of(key: String) -> String:
	if key.length() < 16:
		return ""
	return key.sha256_text()


## kind: "" — обычный рейтинг, TEAM ("2v2") — отдельный рейтинг командных партий
## (этап Team-5): поля rating_2v2, games_2v2, wins_2v2 той же учётной записи.
const TEAM := "2v2"


static func _field(name: String, kind: String) -> String:
	return name if kind == "" else "%s_%s" % [name, kind]


func rating_of(account: String, kind: String = "") -> int:
	return int((accounts.get(account, {}) as Dictionary).get(_field("rating", kind), START))


## Для карточки игрока: {rating, games, wins}. Новичок — START и нули.
func stats_of(account: String, kind: String = "") -> Dictionary:
	var entry: Dictionary = accounts.get(account, {})
	return {"rating": int(entry.get(_field("rating", kind), START)), "games": int(entry.get(_field("games", kind), 0)),
		"wins": int(entry.get(_field("wins", kind), 0))}


## Таблица лидеров (владелец, 2026-10-11): первые n по рейтингу (при равенстве —
## больше партий), registered — сколько тиранов сыграли хоть одну рейтинговую
## партию (только они и есть в accounts), mine — место account, если он там есть.
## team — та же таблица по рейтингу 2v2 (этап Team-5).
func leaderboard(n: int, account: String = "") -> Dictionary:
	var out := _table(n, account, "")
	out["registered"] = accounts.size()
	out["records"] = records.public_table()
	out["team"] = _table(n, account, TEAM)
	return out


## Первые n по рейтингу вида kind (только сыгравшие в нём хоть одну партию)
## и место account: {top, mine?}.
func _table(n: int, account: String, kind: String) -> Dictionary:
	var games := _field("games", kind)
	var order: Array = accounts.keys().filter(func(a): return int(accounts[a].get(games, 0)) > 0)
	order.sort_custom(func(a: String, b: String) -> bool:
		var ra := rating_of(a, kind)
		var rb := rating_of(b, kind)
		if ra != rb:
			return ra > rb
		return int(accounts[a].get(games, 0)) > int(accounts[b].get(games, 0)))
	var top := []
	for i in mini(n, order.size()):
		var row := stats_of(order[i], kind)
		row["name"] = String((accounts[order[i]] as Dictionary).get("name", ""))
		row["me"] = order[i] == account
		top.append(row)
	var out := {"top": top}
	var rank := order.find(account)
	if rank >= 0:
		out["mine"] = stats_of(account, kind)
		out["mine"]["rank"] = rank + 1
	return out


## 2v2: средний рейтинг и общий счёт команды; изменение одинаково у союзников.
## scores уже содержит командные VP у каждого союзника: повторно не суммируем.
static func team_deltas(ratings: Dictionary, scores: Dictionary, teams: Dictionary, winners: Array) -> Dictionary:
	var sum := {}
	var count := {}
	var score := {}
	for seat in ratings:
		var t := String(teams[seat])
		sum[t] = float(sum.get(t, 0.0)) + float(ratings[seat])
		count[t] = int(count.get(t, 0)) + 1
		score[t] = int(scores[seat])
	var team_ratings := {}
	for t: String in sum:
		team_ratings[t] = float(sum[t]) / float(count[t])
	var winning_teams := []
	for seat in winners:
		if teams.has(seat) and not winning_teams.has(teams[seat]):
			winning_teams.append(teams[seat])
	var change := score_deltas(team_ratings, score, winning_teams)
	var out := {}
	for seat in ratings:
		out[seat] = change[String(teams[seat])]
	return out


## База проигравшего: -20 * 4/N * clamp((VP победителя - свои VP) / VP победителя, 0, 1).
## Его рейтинг на потерю не влияет. Округляем потери, затем делим их сумму
## между победителями: база строго сохраняет сумму рейтинга даже при ничьих.
## Бонус победителя: 10/(N-1) * сумма clamp((рейтинг проигравшего - свой)/400, 0, 1).
## Это новые очки, не дополнительное списание. Максимум — 10 за матч.
## winners берём из правил: мгновенная победа возможна и с меньшими VP
## (с соперника с равным/большим счётом базовые очки тогда не снимаются).
## При неположительных VP делитель 1, доля потери ограничена единицей.
static func score_deltas(ratings: Dictionary, scores: Dictionary, winners: Array) -> Dictionary:
	var seats: Array = ratings.keys()
	var out := {}
	var winning_seats := []
	for seat in seats:
		out[seat] = 0
		if winners.has(seat):
			winning_seats.append(seat)
	if seats.size() < 2 or winning_seats.is_empty() or winning_seats.size() == seats.size():
		return out
	for seat in seats:
		if not scores.has(seat):
			return out
	winning_seats.sort()
	var winner_score := float(scores[winning_seats[0]])
	var pool := 0
	for seat in seats:
		if winning_seats.has(seat):
			continue
		var gap := clampf((winner_score - float(scores[seat])) / maxf(1.0, winner_score), 0.0, 1.0)
		var loss := roundi(SCORE_SCALE * 4.0 / float(seats.size()) * gap)
		out[seat] = -loss
		pool += loss
	# Нечётный остаток — по стабильному порядку мест, независимо от порядка словаря.
	var share := floori(float(pool) / float(winning_seats.size()))
	for i in winning_seats.size():
		var seat = winning_seats[i]
		var bonus := 0.0
		for other in seats:
			if not winning_seats.has(other):
				bonus += clampf((float(ratings[other]) - float(ratings[seat])) / BONUS_RATING_GAP, 0.0, 1.0)
		bonus *= BONUS_MAX / float(seats.size() - 1)
		out[seat] = share + (1 if i < pool % winning_seats.size() else 0) + roundi(bonus)
	return out


## Записать партию. players: место -> {account, name}; scores: место -> VP;
## winners — места победителей. Возвращает место -> {rating, delta, games,
## wins}. Партия не
## идёт в рейтинг ({}), если у кого-то нет учётной записи или один человек
## сидит за двумя цветами (два окна на одном компьютере).
## rated = false — партия из лобби (владелец, 2026-10-11): рейтинг, партии и
## победы не меняются, файл не трогается; итог несёт delta 0 и unrated.
func record(players: Dictionary, scores: Dictionary, winners: Array, rated := true,
		teams: Dictionary = {}) -> Dictionary:
	# 2 на 2 (этап Team-5): teams — место -> команда; свой рейтинг 2v2.
	var kind := TEAM if not teams.is_empty() else ""
	var seen := {}
	var ratings := {}
	for seat in players:
		var account := String(players[seat]["account"])
		if account == "" or seen.has(account):
			return {}
		seen[account] = true
		ratings[seat] = rating_of(account, kind)
	if not rated:
		var same := {}
		for seat in players:
			same[seat] = stats_of(String(players[seat]["account"]), kind)
			same[seat]["delta"] = 0
			same[seat]["unrated"] = true
			if kind != "":
				same[seat]["kind"] = kind
		return same
	var deltas := team_deltas(ratings, scores, teams, winners) if kind == TEAM else score_deltas(ratings, scores, winners)
	var out := {}
	for seat in players:
		var account := String(players[seat]["account"])
		var entry: Dictionary = accounts.get(account, {"rating": START, "games": 0, "wins": 0})
		entry["name"] = String(players[seat]["name"])
		entry[_field("rating", kind)] = int(ratings[seat]) + int(deltas[seat])
		entry[_field("games", kind)] = int(entry.get(_field("games", kind), 0)) + 1
		entry[_field("wins", kind)] = int(entry.get(_field("wins", kind), 0)) + (1 if winners.has(seat) else 0)
		accounts[account] = entry
		out[seat] = stats_of(account, kind)
		out[seat]["delta"] = deltas[seat]
		if kind != "":
			out[seat]["kind"] = kind
	save()
	return out
