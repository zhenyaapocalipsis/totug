class_name BoardStock
extends RefCounted
## Запас готовых чертежей доски на выделенном сервере (владелец, 2026-10-12).
## На одном ядре VPS прокладка трасс не укладывалась в ROUTE_BUDGET_MS, и
## онлайн-доска 4p выходила по-старому. Пока сервер простаивает, он строит
## чертежи заранее, без спешки, и оставляет только те, что легли в сетку;
## партия берёт сид вместе с готовым чертежом и стартует сразу.
## Доска зависит только от сида и числа игроков: GameSetup.new_game раскладывает
## гексы первым делом, до колод и режима, — раздача с этим сидом даёт ту же
## доску (раскладку всё равно сверяем: same_layout).

const SIZE := 2                  # чертежей в запасе на каждое число игроков
const COUNTS: Array[int] = [2, 4]
const BUDGET_MS := BoardSchematic.NO_BUDGET   # на один чертёж в запас — без спешки
const Persistent=preload("res://net/board_stock_pool.gd")
const FixedBank=preload("res://net/board_fixed_bank.gd")
const SERVER_TARGET:=1000
var persistent:RefCounted=null
var fixed_bank:RefCounted=null
var pools:Dictionary={}
var _next_pool:int=4
var _requested:int=4

var _ready := {}       # число игроков -> [{"seed", "layout", "schematic"}]
var _task := -1
var _building := {}    # что строится сейчас: {"players", "seed", "layout"}
var _result := {}      # чертёж из фоновой задачи
var _rng := RandomNumberGenerator.new()
var _failures:Dictionary={}
var _retry_after:Dictionary={}

# Dedicated-server capacity is independent of the player's local reserve.
static func server_settings()->Dictionary:
	return {"target":clampi(int(ProjectSettings.get_setting("board/server_stock_target",SERVER_TARGET)),2,Persistent.MAX_TARGET)}


func _init(directory:String="",options:Dictionary={}) -> void:
	_rng.randomize()
	# Activated atomically by the complete offline manifest. Existing caches
	# and completion history are preserved, but never filter this reusable bank.
	if directory!="" and FileAccess.file_exists(FixedBank.MANIFEST) and not options.has("builder") and not options.has("fingerprint"):
		fixed_bank=FixedBank.new();persistent=fixed_bank;return
	for n: int in COUNTS:
		_ready[n] = []
	if directory!="":
		persistent=Persistent.new(directory,options);pools[4]=persistent
		var two:Dictionary=options.duplicate();two.players=2
		pools[2]=Persistent.new(directory.trim_suffix("/")+"/two/",two)


## Готовый чертёж на players игроков: {"seed", "layout", "schematic"} или пусто.
func take(players: int) -> Dictionary:
	if fixed_bank!=null:return fixed_bank.take(players)
	if persistent!=null:
		request(players)
		return pools[players].take() if pools.has(players) else {}
	var list: Array = _ready.get(players, [])
	return list.pop_front() if not list.is_empty() else {}


func count(players: int) -> int:
	if fixed_bank!=null:return fixed_bank.count(players)
	if persistent!=null:return pools[players].count() if pools.has(players) else 0
	return (_ready.get(players, []) as Array).size()

func request(players:int):
	if fixed_bank!=null:fixed_bank.request(players);return
	if not players in COUNTS:return
	_requested=players
	if not pools.has(players) or count(players)>0:return
	for other:int in pools:
		var pool:RefCounted=pools[other]
		var warming:bool=pool.building.has("bootstrap") or pool.building.get("descriptor",{}).get("fingerprint","")==pool.epoch
		if pool.task>=0 and (other!=players or not warming and pools[players].has_ready_candidate()):pool.yield_to_request()

func complete_layout(layout:Dictionary)->bool:
	if fixed_bank!=null:return true
	var players:int=int(layout.get("player_count",0))
	return pools[players].complete_layout(Persistent.Builder.layout_key(layout)) if pools.has(players) else false

func release_layout(layout:Dictionary):
	if fixed_bank!=null:return
	var players:int=int(layout.get("player_count",0))
	if pools.has(players):pools[players].release(Persistent.Builder.layout_key(layout))

func reserve_layout(layout:Dictionary):
	if fixed_bank!=null:return
	var players:int=int(layout.get("player_count",0))
	if pools.has(players):pools[players].store.reserve(Persistent.Builder.layout_key(layout))


## Раскладка партии та же, что у чертежа из запаса.
static func same_layout(entry: Dictionary, state: GameState) -> bool:
	if entry.get("independent_deal",false):return String(entry.get("layout",""))==Persistent.Builder.layout_key(state.layout)
	return String(entry.get("layout", "")) == JSON.stringify(state.layout)


## Каждый кадр сервера: забрать достроенный чертёж, начать следующий.
## Строится по одному за раз — ядро одно.
func tick() -> void:
	if fixed_bank!=null:fixed_bank.tick();return
	if persistent!=null:
		# One construction worker across both sizes, including warm-up.
		for pool:RefCounted in pools.values():
			if pool.task>=0:pool.tick();return
		var first:int=_requested if pools.has(_requested) and count(_requested)==0 else _next_pool
		# Warm both sizes before spending a construction slice on the next
		# background board. Switching tables must not wait behind that slice.
		for players:int in [first,6-first]:
			if count(players)==0 and pools[players].has_ready_candidate():
				pools[players].tick()
				if pools[players].task>=0:_next_pool=6-players;return
		for players:int in [first,6-first]:
			pools[players].tick()
			if pools[players].task>=0:_next_pool=6-players;return
		return
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_finish_result(Time.get_ticks_msec())
	for n: int in COUNTS:
		if count(n) < SIZE and Time.get_ticks_msec()>=int(_retry_after.get(n,0)):
			_start(n)
			return


## A stale catalogue must not create one failed worker every frame or
## starve other player counts. Retry with bounded exponential backoff;
## any successfully validated board restores the normal schedule.
func _finish_result(now:int)->void:
	var players:int=int(_building.players)
	if bool(_result.get("grid",false)) and not _result.has("quality_issues"):
		_ready[players].append({"seed":_building.seed,"layout":_building.layout,"schematic":_result})
		_failures.erase(players);_retry_after.erase(players)
	else:
		var failures:int=mini(7,int(_failures.get(players,0))+1)
		_failures[players]=failures;_retry_after[players]=now+mini(60000,1000*(1<<failures))
	_result={}


func _start(players: int) -> void:
	var seed_value := _rng.randi()
	var ids: Array[String] = []
	ids.assign(GameRoom.PLAYER_IDS.slice(0, players))
	# раздача трогает общие статические поля правил — она здесь, в главном потоке;
	# в фоне только чертёж (как в NetSession._start_room)
	var state := GameSetup.new_game(ids, seed_value)
	BoardSchematic.warm_up(state)
	_building = {"players": players, "seed": seed_value, "layout": JSON.stringify(state.layout)}
	_task = WorkerThreadPool.add_task(_build.bind(state))


func _build(state: GameState) -> void:
	_result = BoardSchematic.build(state, true, BUDGET_MS)


## Сервер закрывается: фоновую задачу дождаться (бросить поток нельзя).
func close() -> void:
	if fixed_bank!=null:fixed_bank.close();return
	if persistent!=null:
		for pool:RefCounted in pools.values():pool.close()
		return
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
