class_name GameServer
extends RefCounted

## Авторитетный сервер партии (этап 6, host-authoritative модель).
##
## Клиент шлёт только Intent — GameServer его валидирует, применяет к
## GameState и возвращает события + персональные срезы (StateView) для
## каждого игрока. Весь RNG — на сервере (state.rng); клиент не знает и не
## должен знать содержимое колод/маркета до открытия.
##
## EffectResolver живёт здесь, а не в GameState: это единственный кусок
## состояния партии, который не сериализуется целиком между intent'ами —
## пока resolver ждёт решения (is_waiting()), сервер принимает только
## Intent.Type.MAKE_DECISION от того самого игрока, кому адресован prompt.

enum Error {
	OK,
	GAME_OVER,
	NOT_YOUR_TURN,
	AWAITING_DECISION,     # резолвер ждёт decision — годится только MAKE_DECISION
	NO_DECISION_PENDING,   # пришёл MAKE_DECISION, а решать сейчас нечего
	INVALID_ACTION,        # правило отказало (нет ресурсов, не та цель, и т.п.)
	PAUSED,                # сетевая партия на паузе (кто-то отключился или нажал паузу)
}

## Намерения, после которых партия может перестать быть спокойной (is_quiet).
## Deploy и покупки вопросов не задают.
const RISKY := [Intent.Type.PLAY_CARD, Intent.Type.END_TURN,
	Intent.Type.ACTION_ASSASSINATE, Intent.Type.ACTION_RETURN_SPY]

var state: GameState
var resolver: EffectResolver

## Если end_turn() приостановился на отложенном "at end of turn" эффекте —
## здесь хранится, чей это был ход, чтобы после resume() доиграть
## finish_end_of_turn() и передать ход дальше. Пусто, когда конец хода не
## обрабатывается прямо сейчас.
var _end_turn_pending_for: String = ""


## Муллиган рынка перед стартовой расстановкой. false — только для партий из
## журнала, начатых до муллигана (GameRoom.restore).
var with_mulligan := true
## false — apply_intent не собирает срезы игроков (views пустой). Реплей
## перематывает сотни ходов подряд, а срез нужен только в конце (ReplayBook).
var build_views := true


## Для clone() (этап Bot-2): последняя "спокойная" точка партии (is_quiet)
## и принятые после неё намерения. Копия посреди розыгрыша карты собирается
## так: копия этой точки + повтор намерений (стек резолвера с объектами
## эффектов скопировать напрямую нельзя). _checkpoint_fresh — точка снята
## до подготовки партии (её сервер надо создавать обычным путём).
## track=false — копии, на которых бот играет в уме: им точки не нужны.
var _track := true
var _checkpoint: GameState
var _checkpoint_fresh := true
var _since: Array[Intent] = []


## fresh=false — сервер для копии из спокойной точки: подготовка и начало
## первого хода уже были, повторять их нельзя (доход хода начислился бы дважды).
func _init(game_state: GameState, mulligan: bool = true, fresh: bool = true, track: bool = true) -> void:
	state = game_state
	with_mulligan = mulligan
	_track = track
	resolver = EffectResolver.new()
	if not fresh:
		_first_turn_started = true
		return
	if _track:
		_checkpoint = StateCopy.copy_state(state)
	_start_setup_if_needed()
	_start_first_turn_if_ready()


## Ничего не отложено: нет вопроса, недоигранного конца хода и эффектов
## "At end of turn" — состояние партии целиком лежит в GameState.
func is_quiet() -> bool:
	if not _first_turn_started or resolver.is_waiting() or _end_turn_pending_for != "":
		return false
	for pid: String in state.turn_order:
		if not state.players[pid].pending_end_of_turn.is_empty():
			return false
	return true


## Быстрая копия без повтора ходов, даже если партия не спокойная (для
## планировщика хода BotPlan). Только когда вопроса нет. Эффекты "At end of
## turn" у копии ОБЩИЕ с оригиналом — заканчивать ход на ней нельзя (BotPlan
## и не заканчивает: конец хода — последний шаг плана, его не применяют).
func copy_now() -> GameServer:
	var copy := GameServer.new(StateCopy.copy_state(state), with_mulligan, false, false)
	copy.build_views = false
	return copy


## Точная копия партии (вместе со скрытым: руки, порядок колод, RNG), на
## которой можно играть дальше, не трогая эту. Без срезов игрокам и без
## своих точек для копий — для скорости.
func clone() -> GameServer:
	if is_quiet():
		var copy := GameServer.new(StateCopy.copy_state(state), with_mulligan, false, false)
		copy.build_views = false
		return copy
	var replay := GameServer.new(StateCopy.copy_state(_checkpoint), with_mulligan, _checkpoint_fresh, false)
	replay.build_views = false
	for intent: Intent in _since:
		replay.apply_intent(intent)
	return replay


## Начало хода (TurnEngine.start_turn: бонус A2, Influence за маркеры, сброс
## Focus) раньше вызывалось только в тестах — в настоящей партии эти ресурсы
## не начислялись вовсе. Первый ход стартует, когда расставлены стартовые войска.
var _first_turn_started := false


func _start_first_turn_if_ready() -> void:
	if _first_turn_started or resolver.is_waiting() or state.game_over:
		return
	_first_turn_started = true
	TurnEngine.start_turn(state, state.current_player(), resolver)


## Если GameSetup.new_game был вызван с interactive_start=true, стартовые
## войска ещё не расставлены — вместо этого state.starting_site_candidates
## непустой. Заводим по одному ChooseStartingSite на игрока, в порядке хода:
## первый в очереди пушится последним (apply сам его пушит и сразу гоняет
## резолвер), поэтому решает первым turn_order[0], как и полагается первому
## ходящему. Дальше это обычный pending decision — MAKE_DECISION проходит тем
## же путём, что и любой карточный выбор (см. _apply).
## Перед сайтами — муллиган рынка (MulliganMarket) в том же порядке хода и
## замыкающий его эффект, который вмешивает убранные карты в колоду.
func _start_setup_if_needed() -> void:
	if state.starting_site_candidates.is_empty():
		return
	var order: Array[String] = state.turn_order
	if not with_mulligan:
		for i in range(order.size() - 1, 0, -1):
			resolver.push(ChooseStartingSite.new(), order[i])
		resolver.apply(ChooseStartingSite.new(), order[0], state)
		return
	for i in range(order.size() - 1, -1, -1):
		resolver.push(ChooseStartingSite.new(), order[i])
	resolver.push(MulliganMarket.new(true), order[0])
	for i in range(order.size() - 1, 0, -1):
		resolver.push(MulliganMarket.new(), order[i])
	resolver.apply(MulliganMarket.new(), order[0], state)


## Точка входа для сети/тестов. Возвращает:
##   {error: GameServer.Error, events: Array[Dictionary], views: Dictionary[pid -> Dictionary]}
## events — только то, что породил ЭТОТ вызов (resolver.events очищается
## перед применением intent'а). views — персональный StateView каждого
## игрока, актуальный ПОСЛЕ применения (или без изменений, если intent
## был отклонён).
func apply_intent(intent: Intent) -> Dictionary:
	resolver.events.clear()
	# Спокойная точка перед намерением, которое может её нарушить (вопрос
	# карты, отложенный эффект, реакция Shield Guardian, конец хода).
	if _track and intent.type in RISKY and is_quiet():
		_checkpoint = StateCopy.copy_state(state)
		_checkpoint_fresh = false
		_since.clear()
	var err: int = _apply(intent)
	if _track and err == Error.OK:
		_since.append(intent)
	# Контроль над локацией с маркером или ярус A2 мог появиться только что —
	# Influence/Power сразу.
	if err == Error.OK and _first_turn_started and not state.game_over:
		if not resolver.is_waiting():
			if state.market.repair_empty_slots() and state.market.is_deck_empty():
				GameEnd.trigger(state, "market_empty")
		TurnEngine.grant_control_income(state, state.current_player(), resolver)
	return {
		"error": err,
		"events": resolver.events.duplicate(),
		"views": _build_views(),
	}


## В старых журналах Гидра выбирала лучший маркер сама, поэтому ответа нет.
func apply_recorded_intent(intent: Intent) -> Dictionary:
	var pd := resolver.pending
	if pd == null or pd.tag != IxtalCards.MARKER_AGAIN_TAG:
		return apply_intent(intent)
	if intent.type == Intent.Type.MAKE_DECISION and intent.player_id == pd.player_id \
			and intent.answer is String and pd.legal_options.has(intent.answer):
		return apply_intent(intent)
	var automatic := apply_intent(Intent.make_decision(pd.player_id, pd.data["default_site"]))
	var result := apply_intent(intent)
	result["events"] = automatic["events"] + result["events"]
	return result


## Режим бога в хотсите (GodMode): правка партии мимо правил. Возвращает то
## же, что apply_intent. Передать ход можно только в спокойной точке (нет
## вопроса карты и недоигранного конца хода).
func apply_god(action: Dictionary) -> Dictionary:
	resolver.events.clear()
	var err: int = Error.OK
	if state.game_over:
		err = Error.GAME_OVER
	elif String(action.get("op", "")) == "set_turn" and not is_quiet():
		err = Error.AWAITING_DECISION
	elif not GodMode.apply(state, action, resolver):
		err = Error.INVALID_ACTION
	if err == Error.OK:
		if _first_turn_started:
			TurnEngine.grant_control_income(state, state.current_player(), resolver)
		# Копии для бота (clone) начинаются с новой точки: намерения до правки
		# на изменённой партии уже не повторить.
		if _track and is_quiet():
			_checkpoint = StateCopy.copy_state(state)
			_checkpoint_fresh = false
			_since.clear()
	return {"error": err, "events": resolver.events.duplicate(), "views": _build_views()}


## Сетевая партия: игрок player_id отключился и не вернулся вовремя — партия
## кончается прямо сейчас, по текущему счёту (решение владельца, 2026-09-27).
## Недорешённый вопрос карты и отложенный конец хода отбрасываются. Возвращает
## то же, что apply_intent.
func abandon(player_id: String) -> Dictionary:
	resolver = EffectResolver.new()
	_end_turn_pending_for = ""
	GameEnd.abandon(state, player_id)
	resolver.log_event("game_abandoned", {"player_id": player_id})
	return {"error": Error.OK, "events": resolver.events.duplicate(), "views": _build_views()}


func _build_views() -> Dictionary:
	var views: Dictionary = {}
	if not build_views:
		return views
	for pid: String in state.players.keys():
		views[pid] = StateView.for_player_with_pending(state, pid, resolver.pending)
	return views


func _apply(intent: Intent) -> int:
	if state.game_over:
		return Error.GAME_OVER

	if resolver.is_waiting():
		if intent.type != Intent.Type.MAKE_DECISION:
			return Error.AWAITING_DECISION
		if intent.player_id != resolver.pending.player_id:
			return Error.NOT_YOUR_TURN
		# A delayed market-mulligan reply can arrive after this player has
		# advanced to choosing a starting site. Reject it without consuming
		# the new question or deploying a troop at an invalid location.
		if resolver.pending.tag == "starting_site" and (not intent.answer is String or not resolver.pending.legal_options.has(intent.answer)):
			return Error.INVALID_ACTION
		resolver.resume(state, intent.answer)
		if not resolver.is_waiting() and _end_turn_pending_for != "":
			_finish_pending_end_turn()
		_start_first_turn_if_ready()
		return Error.OK

	if intent.type == Intent.Type.MAKE_DECISION:
		return Error.NO_DECISION_PENDING

	if intent.player_id != state.current_player():
		return Error.NOT_YOUR_TURN

	match intent.type:
		Intent.Type.PLAY_CARD:
			# Kara-Tur: карту с Retain можно сыграть или удержать — сначала вопрос.
			if IoniaCards.can_retain(state, intent.player_id, intent.card_id):
				resolver.apply(IoniaCards.play_or_retain(intent.card_id), intent.player_id, state, intent.card_id)
				return Error.OK
			# Событие пишем до розыгрыша, чтобы в журнале оно шло перед эффектами карты.
			if state.players[intent.player_id].deck.hand.has(intent.card_id):
				resolver.log_event("play_card", {"player_id": intent.player_id, "card_id": intent.card_id})
			if not TurnEngine.play_card(state, intent.player_id, intent.card_id, resolver):
				return Error.INVALID_ACTION
			return Error.OK

		Intent.Type.ACTION_ASSASSINATE:
			var victim := String(state.troops.get(intent.slot_id, ""))
			if ShieldGuard.can_react(state, intent.player_id, victim, true, false):
				# Жертва может ответить Shield Guardian: Power тратится сразу,
				# убийство — только если она откажется.
				if not Actions.can_assassinate(state, intent.player_id, intent.slot_id):
					return Error.INVALID_ACTION
				state.players[intent.player_id].power -= Actions.assassinate_cost(state)
				FreljordCards.spent_power(state, intent.player_id, Actions.assassinate_cost(state))
				var slot := intent.slot_id
				var hit := func(s, pid, r):
					Actions.kill_at(s, pid, slot)
					r.log_event("assassinate", {"player_id": pid, "slot_id": slot, "victim": victim})
					BandleCards.after_kill(s, pid, slot, r, false)
				resolver.apply(ShieldGuard.new(victim, CallbackEffect.new(hit), "the assassination", true, false), intent.player_id, state)
				return Error.OK
			if not Actions.assassinate(state, intent.player_id, intent.slot_id):
				return Error.INVALID_ACTION
			resolver.log_event("assassinate", {"player_id": intent.player_id, "slot_id": intent.slot_id, "victim": victim})
			BandleCards.after_kill(state, intent.player_id, intent.slot_id, resolver, false, true)
			return Error.OK

		Intent.Type.ACTION_DEPLOY:
			var vp_before: int = state.players[intent.player_id].vp_tokens
			var empty_barracks: bool = state.stock(intent.player_id).troops_in_barracks <= 0
			if not Actions.deploy(state, intent.player_id, intent.slot_id):
				return Error.INVALID_ACTION
			if empty_barracks:
				# Пустой барак: действие дало VP вместо войска (рулбук стр. 12).
				resolver.log_event("gain_vp", {"player_id": intent.player_id,
					"amount": state.players[intent.player_id].vp_tokens - vp_before})
				return Error.OK
			resolver.log_event("deploy", {"player_id": intent.player_id, "slot_id": intent.slot_id})
			return Error.OK

		Intent.Type.ACTION_RECRUIT:
			var cost: int = CardLibrary.card_cost(Actions.ghost_market_card(state, intent.player_id)) if intent.market_index == Market.DEVOURED_TOP_INDEX else Actions.market_cost(state, intent.market_index)
			if cost < 0:
				return Error.INVALID_ACTION
			var bought: String = Actions.ghost_market_card(state, intent.player_id) \
				if intent.market_index == Market.DEVOURED_TOP_INDEX else String(state.market.display[intent.market_index])
			if not Actions.recruit(state, intent.player_id, intent.market_index, cost):
				return Error.INVALID_ACTION
			resolver.log_event("recruit", {"player_id": intent.player_id, "market_index": intent.market_index, "card_id": bought})
			PiltoverCards.after_buy(state, intent.player_id, bought, resolver)
			MercenaryCards.after_buy(state, intent.player_id, resolver)
			ShurimaCards.on_recruit(state, intent.player_id, bought, resolver, true)
			IoniaCards.on_recruit(state, intent.player_id, resolver, true)
			BandleCards.on_recruit(state, intent.player_id, bought, resolver, true)
			return Error.OK

		Intent.Type.ACTION_RECRUIT_SUPPLY:
			if not Actions.recruit_from_supply(state, intent.player_id, intent.card_id):
				return Error.INVALID_ACTION
			resolver.log_event("recruit_supply", {"player_id": intent.player_id, "card_id": intent.card_id})
			PiltoverCards.after_buy(state, intent.player_id, intent.card_id, resolver)
			MercenaryCards.after_buy(state, intent.player_id, resolver)
			IoniaCards.on_recruit(state, intent.player_id, resolver, true)
			BandleCards.on_recruit(state, intent.player_id, intent.card_id, resolver, true)
			return Error.OK

		Intent.Type.ACTION_RETURN_SPY:
			if ShieldGuard.can_react(state, intent.player_id, intent.spy_owner, false, false):
				if not Actions.can_return_enemy_spy(state, intent.player_id, intent.site_id, intent.spy_owner):
					return Error.INVALID_ACTION
				state.players[intent.player_id].power -= Actions.return_spy_cost(state)
				FreljordCards.spent_power(state, intent.player_id, Actions.return_spy_cost(state))
				var site := intent.site_id
				var spy_owner := intent.spy_owner
				var returner := intent.player_id
				var hit := func(s, pid, r):
					Actions.remove_spy(s, site, spy_owner, returner, r)
					r.log_event("return_spy", {"player_id": pid, "site_id": site, "spy_owner": spy_owner})
				resolver.apply(ShieldGuard.new(spy_owner, CallbackEffect.new(hit), "the spy's return", false, false), intent.player_id, state)
				return Error.OK
			if not Actions.return_enemy_spy(state, intent.player_id, intent.site_id, intent.spy_owner, resolver):
				return Error.INVALID_ACTION
			resolver.log_event("return_spy", {"player_id": intent.player_id, "site_id": intent.site_id, "spy_owner": intent.spy_owner})
			return Error.OK

		Intent.Type.END_TURN:
			var pid: String = intent.player_id
			TurnEngine.end_turn(state, pid, resolver)
			if resolver.is_waiting():
				_end_turn_pending_for = pid
				return Error.OK
			_advance_turn_and_log(pid)
			return Error.OK

	return Error.INVALID_ACTION


## Довести конец хода до конца после того, как последний "at end of turn"
## decision был разрешён через resume() внутри MAKE_DECISION.
func _finish_pending_end_turn() -> void:
	var pid: String = _end_turn_pending_for
	# Остальные отложенные эффекты (например, второй promote) — по очереди.
	if TurnEngine.run_deferred_end_of_turn(state, pid, resolver):
		return
	_end_turn_pending_for = ""
	TurnEngine.finish_end_of_turn(state, pid, resolver)
	_advance_turn_and_log(pid)


func _advance_turn_and_log(finished_player_id: String) -> void:
	var ended: bool = GameEnd.advance_turn(state)
	resolver.log_event("turn_ended", {"player_id": finished_player_id, "game_over": ended})
	if not ended:
		TurnEngine.start_turn(state, state.current_player(), resolver)
