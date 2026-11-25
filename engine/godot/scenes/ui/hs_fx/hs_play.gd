class_name HsPlay
extends Control

## Розыгрыш карты как в Hearthstone (решения владельца 2026-10-19/20): без витрины и
## без затемнения; нажатую карту рука прячет сразу, и идёт эффект Hearthstone, затем в
## центре доски на секунду проявляется миниатюра карты и гаснет — и только потом игра
## показывает действия карты (released). Действия карты (вытеснение, возврат шпиона, VP)
## тоже играют эффекты HS — на месте цели (action). Всё время розыгрыша, пока карта не
## отыграла все действия, по краям экрана висит дымка эффекта розыгрыша (fog_on/fog_off).
##
## Эффекты — запечённые кадры (assets/hs_fx/baked/<имя>/): Unity рисует оригинальные
## префабы Hearthstone из файлов игры его же шейдерами, частицами и Timeline, с камеры
## доски HS, и пишет кадры 960x540 с premultiplied-альфой (hs_unity, HsRender; рецепт —
## hs_unity/recipes/<имя>.json). Дорожка f### рисуется над картой, u### — под ней
## (подложка и горящий контур появления карты). Текстуры HS под его макет (рамка карты,
## портрет героя) при запекании заменены своими.

## Акт появления закончился, карта погасла: можно показывать действия и вопросы.
signal released
## Сдвиг «камеры» (тряска камеры Hearthstone) в пикселях экрана: доска сдвигается так же,
## как кадры эффектов (BoardPanel.camera_offset); дымка по краям экрана стоит.
signal camera_offset(offset: Vector2)

const BAKED := "res://assets/hs_fx/baked/"
const SOUNDS := "res://assets/hs_fx/"
## Расчётный экран: кадры запечены под него.
const DESIGN := Vector2(960, 540)
## Сколько кадров вперёд подгружать в фоне (кадры идут 60 в секунду, WebP распаковывается
## несколько миллисекунд).
const AHEAD := 12
## Сколько первых кадров должно быть готово до старта часов эффекта.
const WARM := 8
## Пикселей экрана 960x540 на единицу мира HS на уровне доски (камера доски HS: высота
## 19.6, вертикальный угол обзора 34.87).
const PX_PER_UNIT := 44.1

## Карта -> сценарий.
const RECIPES := {"49908": "ysera", "49302": "benedictus", "48315": "fizzlebang", "48316": "blackempire", "48325": "kara", "48328": "zayle", "48329": "renferal", "48339": "akama", "48400": "nefarius", "48403": "murozond", "48419": "yshaarj_lt", "48425": "farseerwo", "48426": "worldbreaker", "48429": "herenn", "48433": "vyranoth", "48500": "ragnaros_gf", "48501": "kiljaeden", "48513": "xavius", "48514": "umbra", "48535": "archimonde", "48538": "nythendra", "48539": "moldara", "48600": "inara", "48626": "mutanus", "48630": "yshaarj", "48631": "ravitz", "48632": "azshara_ocean", "48700": "kithix", "48701": "azalina", "48705": "blackblood", "48710": "magmaw", "48713": "scabbs", "48715": "staff_endbringer", "48721": "elizagoreblade", "48728": "tichondrius", "48732": "broxigar", "48733": "soulburnervaria", "48738": "sylvanastheaccused", "49003": "gennworgenking", "49004": "sunsapperlynessa", "49015": "medivhthehallowed", "49017": "commanderbeatrix", "49019": "tyrande", "49022": "ursol", "49113": "azurequeensindrago", "49114": "thunderbringer", "49117": "blooddoctorthalena", "49118": "siredenathrius", "49120": "blightfang", "49121": "thejailer", "49122": "chronolordepoch", "49211": "chronogor", "49212": "ayalotuskingpin", "49213": "mathiasshaw", "49215": "norgannon", "49216": "daveberard", "49218": "omen", "49219": "mastermindyoggsaro", "49220": "endtimemurozond", "49300": "chillinvoljin", "49301": "morchie", "49304": "remornialivingblad", "49305": "bonelordfrostwhisp", "49402": "ladydarkvein", "49407": "karovthebroken", "49412": "staffoftrickery", "49413": "altruistheoutcast", "49416": "drestagath", "49417": "logoshbloodfighter", "49418": "nzothdreamsend", "49514": "amitutkeeperofamit", "49515": "archvillainrafaam", "49516": "ghuun", "49517": "wrathion", "49518": "moroes", "49520": "bloodqueenlanathel", "49521": "fyrakktheblazing", "49522": "captaincrowley", "49613": "overlorddrakuru", "49614": "bearonglashear", "49615": "hodirfatherofgiant", "49616": "rasfrostwhisper", "49617": "kelthuzad", "49618": "thaddiusmonstrosit", "49620": "thelichking", "49634": "irida", "49635": "zerontu", "49636": "neerufireblade", "49712": "titanographerosk", "49713": "arisenonyxia", "49714": "ultraxion", "49715": "kaelthas", "49716": "velenleaderoftheex", "49717": "theeternalhold", "49718": "gormtheworldeater", "49719": "timeadmralhooktail", "49800": "arannathrillseeker", "49801": "chronikar", "49803": "mugzee", "49806": "baronessvashj", "49811": "anachronos", "49815": "overseerfrigidara", "49821": "archwitchwillow", "49822": "krogcraterking", "49900": "jacedarkweaver", "49903": "argustheemeraldsta", "49904": "princemalchezaar", "49906": "eternus", "49909": "nablyathewatcher", "50001": "sargerasthedestroy", "50002": "theexodar", "50003": "isorath", "50007": "nozdormubronzeaspe", "50008": "the8handsfrombeyon", "50100": "razidir", "50101": "beaststalkertavish", "50102": "timethiefrafaam", "50104": "maruutstonebinder", "50105": "theunknowableone", "50108": "shudderblock", "48629": "ignistheeternalflame", "48633": "grandmagisterrommath", "48639": "alakirthewindsoftime", "48725": "nexusprinceshaffar", "49018": "thorimstormlord", "49021": "ebyssian", "49020": "lumia", "49016": "kologarn", "49119": "vexallus", "49115": "tenwuoftheredsmoke", "49116": "godfreythebetrayer", "49214": "kazakusgolemshaper", "49217": "xortothbreakerofstar", "49303": "exarchmaladaar", "49513": "archmagekalec", "49519": "uluutheeverdrifter", "49720": "chronolorddeios", "49711": "ozumat", "49807": "ulfar", "49820": "thelivingplague", "49902": "morchok", "49905": "sathrovarr", "49901": "eldernadox", "50004": "malygosthespellweave", "50000": "chogallmastermind", "50006": "trastathsoulparasite", "50005": "galakrondazerothsend", "50103": "dirdrarebelcaptain", "50107": "golganneththethund", "50106": "kingsbane"}
## Сценарий: frames — папка кадров розыгрыша; sounds — папка звуков; card — появление
## карты в своём размере: face (full — полноформатная, mini — миниатюра; горящий контур
## в кадрах запечён под неё), reveal (секунда), sweep (проявляется снизу вверх), hold
## (стоит), out (гаснет), center (центр на экране 960x540 — центр квада Quad_CardGlow);
## cues — звуки [секунда, файл, громкость 0..1, высота тона (1)]; shakers — тряска камеры HS (дорожка
## CameraShaker2 в Timeline спелла): [с, по, амплитуда (единицы мира HS), кривая силы
## [[доля клипа, сила], ...], интервал смены точки, с]; fog — дымка розыгрыша (FOGS) и
## секунда её появления; actions — эффекты действий карты: событие -> frames, anchor
## (точка удара в кадрах на экране 960x540 — по центру огня в кадрах), follow (xy — кадр сдвигается в точку цели,
## y — только по высоте), cues, shakers, lead (через сколько секунд может начаться
## следующее действие).
## Перенос назначений владельца (HsFx-56..80): «сетки жетона HS спрятаны» — как в HsBrowser,
## прячутся только сетки жетона и интерфейса карты HS (hideMeshRx в рецепте), а шлейфы, разрезы,
## частицы внутри узла жетона и трещины в земле остаются; виньетки на весь экран спрятаны.
const SCRIPTS := {
	# === HsFx-103+: 30 последних эффектов (2026-11-25) ===
	# Ignis, the Eternal Flame (TTN_751) — выбрано в HsBrowser, запечено 2026-11-25.
	"ignistheeternalflame": {"frames": "ignistheeternalflame", "sounds": "ignistheeternalflame",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Ignis_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[0, 1, 0.05, [[0, 0], [1, 1]], 0.075], [1, 3.05, 0.07, [[0, 0.26], [0.12, 0.96], [0.21, 0.22], [1, 0]], 0.075]]},
	# Grand Magister Rommath (RLK_803) — выбрано в HsBrowser, запечено 2026-11-25.
	"grandmagisterrommath": {"frames": "grandmagisterrommath", "sounds": "grandmagisterrommath",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "GrandMagisterRommath_CustomSummon_Sound", 1]]},
	# Al'Akir, the Winds of Time (WON_092h, герой) — выбрано в HsBrowser, запечено 2026-11-25.
	"alakirthewindsoftime": {"frames": "alakirthewindsoftime", "sounds": "alakirthewindsoftime",
		"card": {"face": "mini", "reveal": 3.25, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "WONFX_AlAkir_Hero_CustomSummon_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[2.783, 5.133, 0.19, [[0, 1], [1, 0]], 0.075], [2.25, 2.7, 0.07, [[0, 0], [1, 1]], 0.075]]},
	# Nexus-Prince Shaffar (GDB_143) — выбрано в HsBrowser, запечено 2026-11-25.
	"nexusprinceshaffar": {"frames": "nexusprinceshaffar", "sounds": "nexusprinceshaffar",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "NexusPrinceShaffar_CustomSummon_Cast_Sound", 0.5], [1.5, "NexusPrinceShaffar_CustomSummon_Impact_Sound", 0.5]],
		# CameraShaker2
		"shakers": [[1.5, 1.833, 0.1, [[0, 1], [1, 0]], 0.075], [0.35, 1.117, 0.2, [[0, 0], [1, 1]], 0.075]]},
	# Thorim, Stormlord (TTN_835) — выбрано в HsBrowser, запечено 2026-11-25.
	"thorimstormlord": {"frames": "thorimstormlord", "sounds": "thorimstormlord",
		"card": {"face": "mini", "reveal": 1.52, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ThorimStormlord_CustomSummon_Sound", 0.8], [1.05, "ThorimStormlord_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.083, 2.017, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Ebyssian (CATA_553t) — выбрано в HsBrowser, запечено 2026-11-25.
	"ebyssian": {"frames": "ebyssian", "sounds": "ebyssian",
		"card": {"face": "mini", "reveal": 1.85, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CATAFX_533t_Ebyssian_CustomSummon_Sound", 0.7], [1.38, "CATAFX_533t_Ebyssian_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.35, 3.15, 0.1, [[0, 1], [1, 0]], 0.075]]},
	# Lumia (GDB_144) — выбрано в HsBrowser, запечено 2026-11-25.
	"lumia": {"frames": "lumia", "sounds": "lumia",
		"card": {"face": "mini", "reveal": 1.05, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "GDB_144_Lumia_CustomSummon_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0, 0.583, 0.07, [[0, 0.26], [0.12, 0.53], [0.45, 0.27], [0.68, 0.02], [1, 0]], 0.075], [0.583, 0.983, 0.1, [[0, 0.12], [0.21, 0.47], [0.54, 0.45], [0.86, 0.19], [1, 0]], 0.0911], [0.983, 1.783, 0.035, [[0, 0.26], [0.26, 0.4], [0.4, 0.22], [0.68, 0.02], [1, 0]], 0.129]]},
	# Kologarn (TTN_330) — выбрано в HsBrowser, запечено 2026-11-25.
	"kologarn": {"frames": "kologarn", "sounds": "kologarn",
		"card": {"face": "mini", "reveal": 0.95, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Kologarn_CustomSummon_Cast_Sound", 0.8], [0.483, "Kologarn_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0.483, 2.117, 0.5, [[0, 0], [0.03, 0.99], [0.16, 0.12], [0.5, 0]], 0.0708]]},
	# Vexallus (RLK_541) — выбрано в HsBrowser, запечено 2026-11-25.
	"vexallus": {"frames": "vexallus", "sounds": "vexallus",
		"card": {"face": "mini", "reveal": 1.9, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Vexallus_CustomSummon_sound", 1]],
		# CameraShaker2
		"shakers": [[0.15, 1.967, 0.07, [[0, 0], [0.36, 0.45], [0.41, 0.99], [0.6, 0.81], [0.99, 0]], 0.075]]},
	# Tenwu of the Red Smoke (DMF_071) — выбрано в HsBrowser, запечено 2026-11-25.
	"tenwuoftheredsmoke": {"frames": "tenwuoftheredsmoke", "sounds": "tenwuoftheredsmoke",
		"card": {"face": "mini", "reveal": 1.42, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TenwuOfTheRedSmoke_CustomSummon_Sound", 0.8], [0.95, "TenwuOfTheRedSmoke_CustomSummon_Impact_Sound", 0.7]]},
	# Godfrey, the Betrayer (JAIL_509) — выбрано в HsBrowser, запечено 2026-11-25.
	"godfreythebetrayer": {"frames": "godfreythebetrayer", "sounds": "godfreythebetrayer",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "JAILFX_Godfrey_CustomSummon_Sound", 0.5], [1, "JAILFX_Godfrey_CustomSummon_Impact_Sound", 0.5]]},
	# Kazakus, Golem Shaper (BAR_079) — выбрано в HsBrowser, запечено 2026-11-25.
	"kazakusgolemshaper": {"frames": "kazakusgolemshaper", "sounds": "kazakusgolemshaper",
		"card": {"face": "mini", "reveal": 1.37, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "KazakusGolemShaper_CustomSummon_sound", 0.8], [0.85, "ArchsporeMsshifn_CustomSummon_Impact_Sound", 0.8]],
		# CameraShakerAction (FSM)
		"shakers": [[0.2, 0.9, 0.1, [[0, 0], [0.02, 1.01], [0.26, 0.2], [0.7, 0]], 0.075]]},
	# Xor'toth, Breaker of Stars (GDB_118) — выбрано в HsBrowser, запечено 2026-11-25.
	"xortothbreakerofstar": {"frames": "xortothbreakerofstar", "sounds": "xortothbreakerofstar",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Xortoth_CustomSummon_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.133, 2.983, 0.1, [[0, 0.09], [0.35, 0.2], [0.4, 0.58], [0.56, 0.18], [0.99, 0]], 0.075]]},
	# Exarch Maladaar (GDB_470) — выбрано в HsBrowser, запечено 2026-11-25.
	"exarchmaladaar": {"frames": "exarchmaladaar", "sounds": "exarchmaladaar",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ExarchMaladaar_CustomSummon", 0.9]],
		# CameraShaker2
		"shakers": [[0, 2.6, 0.04, [[0, 0], [0.21, 0.13], [0.34, 0.27], [0.57, 0.72], [0.66, 0.96], [0.72, 0.91], [0.79, 0.38], [0.83, 0.21], [1, 0]], 0.0485]]},
	# Archmage Kalec (CATA_458) — выбрано в HsBrowser, запечено 2026-11-25.
	"archmagekalec": {"frames": "archmagekalec", "sounds": "archmagekalec",
		"card": {"face": "mini", "reveal": 1.35, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ArchmageKalec_CustomSummon_sound", 1]],
		# CameraShaker2
		"shakers": [[0.883, 1.767, 0.04, [[0, 1], [1, 0]], 0.075]]},
	# Uluu, the Everdrifter (GDB_854) — выбрано в HsBrowser, запечено 2026-11-25.
	"uluutheeverdrifter": {"frames": "uluutheeverdrifter", "sounds": "uluutheeverdrifter",
		"card": {"face": "mini", "reveal": 2.00, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[1.53, "UluuTheEverdrifter_CustomSummon_Impact_Sound", 1], [0, "UluuTheEverdrifter_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[1.5, 2.067, 0.3, [[0, 1], [1, 0]], 0.146], [0, 0.833, 0.2, [[0, 1], [1, 0]], 0.0805]]},
	# Chrono-Lord Deios (TIME_064) — выбрано в HsBrowser, запечено 2026-11-25.
	"chronolorddeios": {"frames": "chronolorddeios", "sounds": "chronolorddeios",
		"card": {"face": "mini", "reveal": 1.54, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIMEFX_ChronoLordDeios_CustomSummon_Sound", 0.8], [1.07, "TIMEFX_ChronoLordDeios_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.067, 1.933, 0.03, [[0, 1], [1, 0]], 0.075]]},
	# Ozumat (TID_711) — выбрано в HsBrowser, запечено 2026-11-25.
	"ozumat": {"frames": "ozumat", "sounds": "ozumat",
		"card": {"face": "mini", "reveal": 1.30, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Ozumat_CustomSummon_sound", 1], [0.833, "Ozumat_CustomSummon_Impact_sound", 0.9]],
		# CameraShaker2
		"shakers": [[0, 2, 0.1, [[0, 0], [0.41, 0.02], [0.46, 0.23], [0.71, 0.29], [0.74, 0.99], [0.8, 0.97], [0.86, 0.19], [1, 0]], 0.0458]]},
	# Ulfar (CORE_CATA_006) — выбрано в HsBrowser, запечено 2026-11-25.
	"ulfar": {"frames": "ulfar", "sounds": "ulfar",
		"card": {"face": "mini", "reveal": 1.42, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CATAFX_Ulfar_CustomSummon_Sound", 1], [0.95, "CATAFX_Ulfar_CustomSummon_ImpactSound", 1]],
		# CameraShaker2
		"shakers": [[0.95, 1.85, 0.1, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# The Living Plague (JAIL_443) — выбрано в HsBrowser, запечено 2026-11-25.
	"thelivingplague": {"frames": "thelivingplague", "sounds": "thelivingplague",
		"card": {"face": "mini", "reveal": 1.79, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TheLivingPlague_CustomSummon_Sound", 0.7], [1.52, "TheLivingPlague_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.533, 1.317, 0.07, [[0, 0.26], [0.25, 0.97], [0.4, 0.22], [0.68, 0.02], [1, 0]], 0.075], [1.317, 1.95, 0.07, [[0, 0.26], [0.25, 0.65], [0.4, 0.22], [0.68, 0.02], [1, 0]], 0.129]]},
	# Morchok (CATA_570) — выбрано в HsBrowser, запечено 2026-11-25.
	"morchok": {"frames": "morchok", "sounds": "morchok",
		"card": {"face": "mini", "reveal": 1.14, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CATAFX_Morchok_CustomSummon_Sound", 0.7], [0.667, "CATAFX_Morchok_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.667, 1.267, 0.12, [[0, 1], [1, 0]], 0.075], [0, 0.317, 0.08, [[0, 1], [1, 0]], 0.075]]},
	# Sathrovarr the Corruptor (DRG_402) — выбрано в HsBrowser, запечено 2026-11-25.
	"sathrovarr": {"frames": "sathrovarr", "sounds": "sathrovarr",
		"card": {"face": "mini", "reveal": 0.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0.2, "Sathrovarr_CustomSummon_Sound", 0.8]],
		# CameraShakerAction (FSM)
		"shakers": [[0.2, 0.9, 0.1, [[0, 0.15], [0.34, 0.73], [0.42, 2.03], [0.51, 0.26], [1, 0]], 0.075]]},
	# Elder Nadox (RLK_658) — выбрано в HsBrowser, запечено 2026-11-25.
	"eldernadox": {"frames": "eldernadox", "sounds": "eldernadox",
		"card": {"face": "mini", "reveal": 1.45, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "RLKFX_ElderNadox_CustomSummon_Sound", 0.6]],
		# CameraShaker2
		"shakers": [[0.167, 0.467, 0.04, [[0, 0.01], [0.05, 0.62], [0.13, 0.99], [0.28, 0.75], [0.37, 0.46], [0.52, 0.23], [1, 0]], 0.195], [0.983, 1.2, 0.02, [[0, 0.01], [0.05, 0.62], [0.13, 0.99], [0.28, 0.75], [0.37, 0.46], [0.52, 0.23], [1, 0]], 0.195], [1.35, 1.65, 0.03, [[0, 0.01], [0.05, 0.62], [0.13, 0.99], [0.28, 0.75], [0.37, 0.46], [0.52, 0.23], [1, 0]], 0.195]]},
	# Malygos, the Spellweaver (LEG_CS3_034) — выбрано в HsBrowser, запечено 2026-11-25.
	"malygosthespellweave": {"frames": "malygosthespellweave", "sounds": "malygosthespellweave",
		"card": {"face": "mini", "reveal": 1.75, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0.1, "Malygos_CustomSummon_Cast", 0.4], [1.43, "Malygos_CustomSummon_Impact", 0.5]],
		# CameraShakerAction (FSM)
		"shakers": [[1.43, 1.53, 0.1, [[0, 1], [1, 0]], 0.075]]},
	# Cho'gall, Mastermind (CATA_726) — выбрано в HsBrowser, запечено 2026-11-25.
	"chogallmastermind": {"frames": "chogallmastermind", "sounds": "chogallmastermind",
		"card": {"face": "mini", "reveal": 1.19, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CATAFX_ChogallMastermind_CustomSummon_Sound", 0.9]],
		# CameraShaker2
		"shakers": [[0.717, 1.317, 0.13, [[0, 1], [1, 0]], 0.075]]},
	# Trastath, Soul Parasite (JAIL_721) — выбрано в HsBrowser, запечено 2026-11-25.
	"trastathsoulparasite": {"frames": "trastathsoulparasite", "sounds": "trastathsoulparasite",
		"card": {"face": "mini", "reveal": 1.92, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "JAILFX_Trastath_CustomSummon_Sound", 0.9], [1.45, "JAILFX_Trastath_CustomSummon_ImpactSound", 1]],
		# CameraShaker2
		"shakers": [[1.2, 2.25, 0.12, [[0, 1], [1, 0]], 0.075], [0, 0.717, 0.08, [[0, 0.66], [1, 0]], 0.075]]},
	# Galakrond, Azeroth's End (DRG_660t3, герой) — выбрано в HsBrowser, запечено 2026-11-25.
	"galakrondazerothsend": {"frames": "galakrondazerothsend", "sounds": "galakrondazerothsend",
		"card": {"face": "mini", "reveal": 2.30, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Hero_Galakrond_Priest_CustomSummon_Launch_Sound", 1], [2.75, "Hero_Play_CustomSummon_Impact_Sound", 0.9]],
		# CameraShakerAction (FSM)
		"shakers": [[2.75, 4.25, 0.75, [[0, 0.6], [0.09, 0.17], [1, 0]], 0.075]]},
	# Dirdra, Rebel Captain (GDB_117) — выбрано в HsBrowser, запечено 2026-11-25.
	"dirdrarebelcaptain": {"frames": "dirdrarebelcaptain", "sounds": "dirdrarebelcaptain",
		"card": {"face": "mini", "reveal": 1.45, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0.2, "GDBFX_Dirdra_CustomSummon_Start_Sound", 1], [0.983, "GDBFX_Dirdra_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0.983, 1.65, 0.1, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# Golganneth, the Thunderer (TTN_800) — выбрано в HsBrowser, запечено 2026-11-25.
	"golganneththethund": {"frames": "golganneththethund", "sounds": "golganneththethund",
		"card": {"face": "mini", "reveal": 1.85, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Golganneth_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[0, 1.167, 0.04, [[0, 0], [0.45, 0.63], [0.66, 0.73], [0.73, 0.23], [0.84, 0]], 0.075], [1.383, 2.383, 0.1, [[0, 1], [0.15, 0.99], [0.45, 0.27], [0.58, 0.12], [1, 0]], 0.075]]},
	# Kingsbane (LOOT_542) — выбрано в HsBrowser, запечено 2026-11-25.
	"kingsbane": {"frames": "kingsbane", "sounds": "kingsbane",
		"card": {"face": "mini", "reveal": 1.22, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Kingsbane_CustomSummon_Sound", 0.7]]},

	"ysera": {"frames": "ysera", "sounds": "ysera",
		"suppress_baked_card": [97, 159, Vector4(462, 322, 520, 354)],
		"burn_hue": 0.206,
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		"cues": [[0.0, "YseraEmeraldAspect_CustomSummon_Sound", 1.0]]},
	"benedictus": {"frames": "benedictus", "sounds": "benedictus",
		"suppress_baked_card": [77, 139, Vector4(462, 322, 520, 354)],
		"burn_hue": 0.700,
		"card": {"face": "mini", "reveal": 1.64, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		"cues": [[0.0, "DarkbishopBenedictus_CustomSummon_Sound", 0.8], [1.2, "DarkbishopBenedictus_CustomSummon_Impact_Sound", 0.8]], "shakers": [[0.017, 1.65, 0.03, [[0.0, 0.0], [0.03, 0.99], [0.16, 0.12], [0.5, 0.0], [1.0, 0.0]], 0.0708]]},
	# Deathwing, Worldbreaker (CATA_190h): CATAFX_Deathwing_CustomSummon_Spell (тень
	# дракона с огненным шлейфом проносится над доской, пике в центр доски (1.13 с),
	# огненная волна, вспышка, дым, угли) и сразу за ударом CATAFX_Deathwing_Choice_Reveal
	# (одна карта вместо четырёх, с 1.15 с; сама карта — через 0.45 с, WaitToShowCards;
	# огонь появления убран, осталось выжигание — владелец 2026-10-20). Действия карты
	# (вытеснение, возврат шпиона, VP) — обычные анимации игры (владелец 2026-10-21:
	# эффекты Raze/Topple HS убраны); дымка YoggFogg висит до конца розыгрыша карты.
	"worldbreaker": {"frames": "worldbreaker", "sounds": "worldbreaker",
		"card": {"face": "mini", "reveal": 1.6, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# громкости — AudioSource префабов HS; стингеры карт (m_PlayEffectDef) не нужны (владелец)
		"cues": [[0.0, "CATA_190h_Enter_01", 0.7], [0.0, "CATA_190h_Enter_Dragon_01", 0.7], [0.85, "CATA_190h_Enter_02", 0.7],
			[1.0, "CATA_190h_Enter_Dragon_02", 0.7], [1.15, "CATA_190h_CardReveal_01", 0.8]],
		"shakers": [[0.0, 1.133, 0.08, [[0.0, 0.5], [0.3, 0.99], [0.51, 0.23], [1.0, 0.0]], 0.075],
			[1.133, 2.533, 0.12, [[0.0, 0.5], [0.1, 0.99], [0.21, 0.98], [0.67, 0.15], [1.0, 0.0]], 0.075]],
		"fog": ["worldbreaker_fog", 0.1]},
	# Victor Nefarius (CATA_470) — Black Dragon (вместо Onyxia — владелец выбрал в HsBrowser
	# 2026-10-27): CATAFX_VictorNefarius_CustomSummon (Timeline): над точкой посадки клубится
	# зелёная мгла, закручивается зелёно-золотой серп, на 1.2 с вспышка — сфера, угли гаснут.
	# Весь эффект под картой. Выжигание чёрное (владелец 2026-10-24 для Black Dragon).
	"nefarius": {"frames": "nefarius", "sounds": "nefarius",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.8 с начала, удар 0.5 с 1.2 с
		"cues": [[0.0, "CATA_470_VictorNefarius_CustomSummon_Sound", 0.8], [1.2, "CATA_470_VictorNefarius_CustomSummon_Impact_Sound", 0.5]],
		# CameraShaker2: дрожь нарастает до удара, в ударе 0.07 и спад
		"shakers": [[0.198, 1.1, 0.05, [[0.0, 0.0], [1.0, 1.0]], 0.075],
			[1.1, 3.15, 0.07, [[0.0, 0.26], [0.13, 0.67], [0.37, 0.11], [0.68, 0.02], [1.0, 0.0]], 0.075]]},
	# Murozond, Unbounded (TIME_024) — Blue Dragon (вместо Malygos — владелец выбрал в
	# HsBrowser 2026-10-27): TIMEFX_MurozondUnbounded_Customsummon (Timeline): синие молнии
	# бьют через весь экран, сходятся в точке посадки, на 1.5 с удар — вспышка, синий шар,
	# руна гаснет. Жетон HS спрятан, весь эффект под картой. Выжигание голубое в цвет молний.
	"murozond": {"frames": "murozond", "sounds": "murozond",
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7 с начала, удар 0.7 с 1.5 с
		"cues": [[0.0, "TIMEFX_MurozondUnbounded_Customsummon_Sound", 0.7], [1.5, "TIMEFX_MurozondUnbounded_Customsummon_Impact_Sound", 0.7]],
		# CameraShaker2: молнии нарастают 0.4, спад 0.3, удар 0.2
		"shakers": [[0.0, 0.683, 0.4, [[0.0, 0.0], [1.0, 1.0]], 0.0433], [0.683, 1.133, 0.3, [[0.0, 1.0], [1.0, 0.0]], 0.0329],
			[1.5, 2.283, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.0314]]},
	# Y'Shaarj (LT23_028H_03, эффект DMFFX_Y_ShaarjDefiler) — Green Dragon (вместо Ysera —
	# владелец выбрал в HsBrowser 2026-10-27): ядовито-зелёная лента порчи прилетает слева
	# снизу (как в HS) и закручивается в воронку у точки посадки, на 1.07 с белая вспышка,
	# зелёное облако и жёлтая клякса порчи. Трещины в земле (`mesh_Cracks*`, макет HS)
	# спрятаны, весь эффект под картой. Выжигание ядовито-зелёное.
	"yshaarj_lt": {"frames": "yshaarj_lt", "sounds": "yshaarj_lt",
		"card": {"face": "mini", "reveal": 1.54, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM: 0.8 с начала, удар 0.7 с 1.1 с
		"cues": [[0.0, "Y_ShaarjTheDefiler_CustomSummon_Sound", 0.8], [1.1, "Y_ShaarjTheDefiler_CustomSummon_Impact_Sound", 0.7]],
		# CameraShakerAction FSM: 0.06 с 0.3 с, удар 0.1 с 1.07 с
		"shakers": [[0.3, 1.3, 0.06, [[0.0, 1.0], [0.63, 0.6], [0.75, 0.0], [1.0, 0.0]], 0.075],
			[1.07, 1.57, 0.1, [[0.0, 1.0], [0.25, 0.0], [1.0, 0.0]], 0.075]]},
	# High Cultist Herenn (TLC_810) — Severin Silrajin (вместо Cho'gall — владелец выбрал в
	# HsBrowser 2026-10-27; Cho'gall уходит к Chain Devil): TLCFX_HighCultistHerenn_CustomSummon
	# (Timeline): в точке посадки разгорается огненное кольцо ритуала, сверху бьёт фиолетовый
	# луч, на 1.45 с удар — фиолетово-огненная вспышка, круг тлеет. Весь эффект под картой.
	# Выжигание фиолетовое.
	"herenn": {"frames": "herenn", "sounds": "herenn",
		"card": {"face": "mini", "reveal": 1.92, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.5 с начала
		"cues": [[0.0, "TLCFX_HighCultistHerenn_CustomSummon_Sound", 0.5]],
		# CameraShaker2: дрожь 0.05 нарастает, удар 0.2 с 1.45 с
		"shakers": [[0.0, 2.183, 0.05, [[0.0, 0.0], [0.27, 0.58], [0.95, 1.0], [1.0, 1.0]], 0.15],
			[1.45, 2.367, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Vyranoth (CATA_213) — White Dragon (вместо Frost Queen Sindragosa — владелец выбрал в
	# HsBrowser 2026-10-27): CATAFX_Vyranoth_CustomSummon (Timeline): из точки посадки
	# вырастают ледяные кристаллы, морозный туман, к ~1.2 с ледяной взрыв, осколки тают.
	# Весь эффект под картой. Выжигание ледяное голубое. HsFx-85: ледяной контур и свечения
	# жетона HS (Vyanoth_TokenRoot/Mesh_GlowQuad_*) спрятаны hideRx.
	"vyranoth": {"frames": "vyranoth", "sounds": "vyranoth",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.8 с начала
		"cues": [[0.0, "Vyranoth_CustomSummon_Sound", 0.8]],
		# CameraShaker2: 0.08, пик к 1.3 с
		"shakers": [[0.0, 3.117, 0.08, [[0.0, 0.0], [0.26, 0.3], [0.42, 0.77], [0.54, 0.49], [1.0, 0.0]], 0.075]]},
	# Cho'gall, Twilight Chieftain (YOG_530) — была у Chain Devil, существо убрано NE-42, анимация свободна (владелец в HsBrowser 2026-10-27; кадры
	# перепечены с её контуром; до HsFx-64..68 — Severin Silrajin):
	# YOGFX_Cho'gallTwilightChieftain_CustomSummon (Timeline): две цепи бьют крестом в точку
	# посадки, сверху падает фиолетовый луч, на 0.95 с удар — кольцо, всплеск сумерек и
	# осколки цепей. Весь эффект под картой (всплеск закрывал её). Убраны миньон HS, его
	# свечение и трещины; затемнение доски в фиолетовый (SetAmbientColor FSM) не берём.
	# Выжигание фиолетовое в цвет эффекта (владелец 2026-10-24). Дымки нет.
	"chogall": {"frames": "chogall", "sounds": "chogall",
		"card": {"face": "mini", "reveal": 1.42, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		"cues": [[0.0, "ChoGallTwilightChieftain_CustomSummon_Sound", 1.0]],
		# CameraShaker2: 0.2 по осям, сила линейно 1 -> 0
		"shakers": [[0.933, 2.0, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Wilfred Fizzlebang (AT_027) — Council Member (вместо Lady Prestor — владелец выбрал в
	# HsBrowser 2026-10-27): ATFX_WilfredFizzlebang_CustomSummon (по FSM, без Timeline): в точке
	# посадки загораются фиолетовые кольца призыва чернокнижника, тьма втягивается в центр,
	# на 1.0 с появляется миньон HS, кольца гаснут (клип Fizzlebang_RingsFade). Весь эффект под
	# картой. Выжигание фиолетовое в цвет колец. Тряски нет.
	"fizzlebang": {"frames": "fizzlebang", "sounds": "fizzlebang",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlaythroughAction FSM с начала: AudioSource 1 x 0.7
		"cues": [[0.0, "WilfredFizzlebang_CustomSummon_Sound", 0.7]]},
	# Renferal, the Malignant (EDR_526) — Matron Mother (вместо Queen Azshara — владелец выбрал
	# в HsBrowser 2026-10-27): EDRFX_RenferalTheMalignant_CustomSummon (Timeline): над точкой
	# посадки сгущается тьма, на 0.67 с вспыхивает багровая паутина (паучья матрона Ллос),
	# паутина тлеет и гаснет. Жетон HS спрятан (и частицы-силуэт жетона «Minion Token» — hideRx,
	# HsFx-83), весь эффект под картой. Выжигание багровое.
	"renferal": {"frames": "renferal", "sounds": "renferal",
		"card": {"face": "mini", "reveal": 1.14, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7 с начала
		"cues": [[0.0, "RenferalTheMalignant_CustomSummon_Sound", 0.7]],
		# CameraShaker2: (0.03, 0.05, 0.05) в ударе, сила линейно 1 -> 0
		"shakers": [[0.667, 1.267, 0.05, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Exarch Akama (GDB_235) — Weaponmaster (вместо Blademaster Samuro — владелец выбрал в
	# HsBrowser 2026-10-27): GDBFX_ExarchAkama_CustomSummon (Timeline): в точке посадки
	# поднимается пыль и камни (в HS — ниже, у героя; сдвинуты `move` к месту карты), на 1.27 с
	# удар — огненный крест двух клинков и облако пыли. Жетон HS спрятан, весь эффект под
	# картой. Выжигание оранжевое в цвет клинков.
	"akama": {"frames": "akama", "sounds": "akama",
		"card": {"face": "mini", "reveal": 1.74, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.5 — замах с начала, удар с 1.283 с
		"cues": [[0.0, "ExarchAkama_CustomSummon_Cast_Sound", 0.5], [1.283, "ExarchAkama_CustomSummon_Impact_Sound", 0.5]],
		# CameraShaker2: рывок в начале 0.2, дрожь 0.1 нарастает перед ударом, удар 0.2
		"shakers": [[0.0, 0.35, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075], [0.533, 0.872, 0.1, [[0.0, 0.0], [1.0, 1.0]], 0.25],
			[1.267, 1.617, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Zayle, Shadow Cloak (DAL_800) — Masters of Sorcere (владелец в HsBrowser 2026-10-27; до
	# HsFx-58 стоял на Deathblade вместо Valeera the Hollow: у неё только
	# полёт миньона HS на лиане — владелец 2026-10-24): DALFX_ZayleShadowCloak_CustomSummon
	# (по FSM: все частицы с нажатия): в точке посадки фиолетовый разлом-молния, дым, знак
	# глаза в треугольнике, на 1.0 с появляется миньон HS. Весь эффект под картой (молния
	# шла поверх). Выжигание фиолетовое — тон арта совпал с цветом эффекта. Тряски нет.
	"zayle": {"frames": "zayle", "sounds": "zayle",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		"cues": [[0.0, "ZayleMasterCloak_CustomSummon", 1.0]]},
	# Blade of The Black Empire (BE_227) — Deathblade (вместо Zayle — владелец выбрал в
	# HsBrowser 2026-10-27): BEFX_BladeoftheBlackEmpire_CustomSummon (Timeline): два
	# фиолетовых разреза клинка крестом над точкой посадки, на 0.53 с удар — вихрь пустоты,
	# всплеск и угли. Жетона HS в эффекте нет, весь эффект под картой. Выжигание фиолетовое.
	"blackempire": {"frames": "blackempire", "sounds": "blackempire",
		"card": {"face": "mini", "reveal": 1.0, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7 с начала, удар 0.7 с 0.533 с
		"cues": [[0.0, "BE_227_BladeofTheBlackEmpire_CustomSummon_Sound", 0.7],
			[0.533, "BE_227_BladeofTheBlackEmpire_CustomSummon_ImpactSound", 0.7]],
		# CameraShaker2: три рывка разреза и удара, сила линейно 1 -> 0
		"shakers": [[0.15, 0.3, 0.02, [[0.0, 1.0], [1.0, 0.0]], 0.036], [0.35, 0.5, 0.07, [[0.0, 1.0], [1.0, 0.0]], 0.036],
			[0.567, 0.717, 0.09, [[0.0, 1.0], [1.0, 0.0]], 0.036]]},
	# Kael'thas Sunstrider (BT_255) — Efreeti (владелец в HsBrowser 2026-10-27; кадры перепечены
	# перепечены с её контуром; до HsFx-58 — Masters of Sorcere): BTFX_KaelthasSunstrider_CustomSummon
	# (Timeline): в точке посадки огненная спираль, вокруг кружат три зелёные сферы Скверны
	# с огненными шлейфами, растёт солнечный шар, на 1.5 с удар — зелёная вспышка и пламя.
	# Весь эффект под картой; трещины в земле (макет HS) убраны. Выжигание зелёное в цвет
	# Скверны (владелец 2026-10-25).
	"kaelthas": {"frames": "kaelthas", "sounds": "kaelthas",
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM: 0.5 с начала, удар 0.6 на 1.5 с
		"cues": [[0.0, "Kael_thasSunstrider_CustomSummon_Sound", 0.5], [1.5, "Kael_thasSunstrider_CustomSummon_Impact_Sound", 0.6]],
		# CameraShakerAction FSM: 0.15 по осям через 0.1 с после удара, 0.63 с
		"shakers": [[1.6, 2.23, 0.12, [[0.0, 1.0], [1.0, 0.0]], 0.0167]]},
	# Ragnaros, the Great Fire (CATA_150) — Balor (вместо Magtheridon — владелец выбрал в
	# HsBrowser 2026-10-27): CATAFX_Ragnaros_CustomSummon (Timeline + FSM): огненные струи со
	# всех сторон сходятся в точку посадки, из пламени встаёт рогатый огненный лик, на 1.4 с он
	# рассыпается огнём. Жетон HS и его свечение спрятаны, весь эффект под картой.
	# Выжигание огненно-оранжевое.
	"ragnaros_gf": {"frames": "ragnaros_gf", "sounds": "ragnaros_gf",
		"card": {"face": "mini", "reveal": 1.87, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM 0.85 с начала
		"cues": [[0.0, "CATAFX_Ragnaros_CustomSummon_Sound", 0.85]],
		# CameraShaker2: дрожь 0.05 нарастает до 1.4 с, потом 0.07 рывком и спад
		"shakers": [[0.0, 1.4, 0.05, [[0.0, 0.0], [1.0, 1.0]], 0.075],
			[1.4, 3.933, 0.07, [[0.0, 0.26], [0.12, 0.96], [0.21, 0.22], [1.0, 0.0]], 0.075]]},
	# Kil'jaeden (GDB_145) — Demogorgon (стоимость 8 — большой эффект на весь экран, правило
	# владельца 2026-10-25): GDBFX_Kiljaeden_CustomSummon (Timeline): ленты Скверны со всего
	# экрана закручиваются в вихрь с красным кольцом, открывается зелёный портал, на 1.5 с он
	# схлопывается вспышкой, по столу расходятся трещины. Жетон HS и его свечение спрятаны,
	# весь эффект под картой. Выжигание жёлто-зелёное в цвет Скверны. Эффект розыгрыша
	# (портал в колоду HS) не берём.
	"kiljaeden": {"frames": "kiljaeden", "sounds": "kiljaeden",
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7, удар на 1.5 с
		"cues": [[0.0, "Kiljaeden_CustomSummon_Cast_Sound", 0.7], [1.5, "Kiljaeden_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2: 0.2 по осям, сила линейно 1 -> 0
		"shakers": [[0.0, 0.65, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075], [1.5, 1.983, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Archimonde (GDB_128) — Orcus (стоимость 8 — эффект на весь экран): GDBFX_Archimonde_CustomSummon
	# (Timeline): с краёв экрана падают метеоры Скверны, в точке посадки загорается треугольник
	# рун, на 1.68 с удар — вспышка Скверны. Виньетка и зелёный туман на весь экран убраны: в
	# пиксель-арте рвались на пятна по краям (как у Ysera). Копия эффекта для стороны соперника
	# (Root_Opponent), жетон HS и его свечение спрятаны; ScreenFX сдвинут в центр экрана HS, как ставит FSM;
	# перекраску доски (SetAmbientColor FSM) не берём. Выжигание жёлто-зелёное в цвет Скверны.
	"archimonde": {"frames": "archimonde", "sounds": "archimonde",
		"card": {"face": "mini", "reveal": 2.15, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7 (каст, удар на 1.683 с), метеоры 0.4 с 0.583 с
		"cues": [[0.0, "Archimonde_CustomSummon_Cast_Sound", 0.7], [0.583, "Archimonde_CustomSpawn_Missiles_Sound", 0.4],
			[1.683, "Archimonde_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2: дрожь 0.06 нарастает до удара, в ударе (0.25, 0.05, 0.15) — у нас круг 0.2
		"shakers": [[0.4, 1.683, 0.06, [[0.0, 0.0], [0.73, 1.0], [1.0, 1.0]], 0.159],
			[1.683, 2.517, 0.2, [[0.0, 0.0], [0.1, 1.0], [0.31, 0.93], [0.51, 0.36], [0.71, 0.14], [1.0, 0.0]], 0.075]]},
	# Spore Empress Moldara (GDB_234) — Zuggtmoy (стоимость 6 — крупный эффект у места карты):
	# GDBFX_SporeEmpressMoldara_CustomSummon (Timeline): зелёный шлейф спор закручивается к точке
	# посадки, на 1.35 с вспышка жёлтых спор с трещинами, облако спор держится вокруг карты.
	# Жетон HS и его свечение спрятаны, весь эффект под картой. Выжигание жёлтое в цвет
	# вспышки спор (владелец 2026-10-25).
	"moldara": {"frames": "moldara", "sounds": "moldara",
		"card": {"face": "mini", "reveal": 1.82, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.8 с начала, удар 0.6 на 1.35 с
		"cues": [[0.0, "GDBFX_SporeEmpressMoldara_CustomSummon_Sound", 0.8], [1.35, "FX_MinionSummonLarge_Drop", 0.6]],
		# CameraShaker2: 0.1 нарастает до 0.767 с, в ударе 0.2 и спад
		"shakers": [[0.0, 0.767, 0.1, [[0.0, 0.0], [1.0, 1.0]], 0.075], [1.35, 2.1, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# K'ara, the Dark Star (GDB_127) — Inquisitor (владелец в HsBrowser 2026-10-27, вместо
	# Benedictus; до HsFx-60 стояла на Graz'zt вместо Prince Malchezaar, KAR — владелец
	# 2026-10-25: только свежие анимации; пробы Sinestra, Shaffar, Carress, Darkmarrow,
	# Nefarius, Lady Azshara): GDBFX_Kara_CustomSummon (Timeline): в точке посадки
	# фиолетовый демонический силуэт, на 1.27 с он схлопывается в тёмную звезду-портал с
	# кольцом искр, портал гаснет к 3.7 с. Жетон HS и его овальный контур (TokenGlow —
	# владелец заметил 2026-10-25) спрятаны, весь эффект под картой.
	# Выжигание фиолетовое в цвет эффекта. Тряски в HS нет.
	"kara": {"frames": "kara", "sounds": "kara",
		"card": {"face": "mini", "reveal": 1.74, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.35
		"cues": [[0.0, "Kara_CustomSummon_Sound", 0.35]]},
	# Endbringer Umbra (TLC_106) — Graz'zt (вместо K'ara — владелец выбрал в HsBrowser
	# 2026-10-27): TLCFX_EndbringerUmbra_CustomSummon (Timeline): фиолетовые щупальца тьмы
	# тянутся сверху и сходятся в точке посадки, на 1.0 с удар — вспышка, сфера тёмной
	# энергии, ударная волна. Жетон HS спрятан, весь эффект под картой; фиолетовое
	# затемнение доски (CameraOverlay) не берём. Выжигание фиолетовое в цвет щупалец.
	"umbra": {"frames": "umbra", "sounds": "umbra",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.6 с начала
		"cues": [[0.0, "EndbringerUmbra_CustomSummon_Sound", 0.6]],
		# CameraShaker2: дрожь нарастает 0.04 до удара, в ударе 0.2, сила линейно 1 -> 0
		"shakers": [[0.0, 1.0, 0.04, [[0.0, 0.0], [1.0, 1.0]], 0.075], [1.0, 1.75, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Nythendra (EDR_818) — Vrock (вместо Anetheron, SW — владелец 2026-10-25: только
	# свежие; врок разносит споры): EDRFX_Nythendra_CustomSummon (Timeline): жёлтая чумная
	# мошкара вихрем стягивается к точке посадки, на 1.38 с вспышка — рой разлетается и
	# гаснет. Жетон HS, его свечение и осколки жетона спрятаны, весь эффект под картой.
	# Выжигание жёлтое в цвет роя.
	"nythendra": {"frames": "nythendra", "sounds": "nythendra",
		"card": {"face": "mini", "reveal": 1.85, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: каст AudioSource 0.6, удар 0.5 на 1.383 с
		"cues": [[0.0, "EDRFX_Nythendra_CustomSummon_Cast_Sound", 0.6], [1.383, "EDRFX_Nythendra_CustomSummon_Impact_Sound", 0.5]],
		# CameraShaker2: 0.05 до удара, в ударе 0.2, сила линейно 1 -> 0
		"shakers": [[0.0, 1.383, 0.05, [[0.0, 1.0], [1.0, 0.0]], 0.075], [1.383, 1.85, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Nightmare Lord Xavius (EDR_856) — Glabrezu (вместо Razidir — владелец выбрал в HsBrowser
	# 2026-10-27; Razidir уходит к Guardian Naga): EDRFX_Xavius_CustomSummon (Timeline): алые
	# когти рвут воздух над точкой посадки, на 1.15 с огненный взрыв, багровые разрывы тлеют.
	# Жетон HS спрятан, весь эффект под картой. Выжигание алое. HsFx-86: свечение формы жетона
	# (RevealRoot/MinionGlow*), которое включала анимация HS, гасится каждый кадр.
	"xavius": {"frames": "xavius", "sounds": "xavius",
		"card": {"face": "mini", "reveal": 1.62, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.6 — замах с начала, удар с 1.167 с
		"cues": [[0.0, "EDRFX_Xavius_CustomSummon_Cast_Sound", 0.6], [1.167, "EDRFX_Xavius_CustomSummon_Impact_Sound", 0.6]],
		# CameraShaker2: 0.1 в начале и в ударе
		"shakers": [[0.0, 0.783, 0.1, [[0.0, 0.5], [0.13, 1.0], [0.4, 0.2], [1.0, 0.0]], 0.075],
			[1.15, 2.333, 0.1, [[0.0, 0.5], [0.13, 1.0], [0.4, 0.2], [1.0, 0.0]], 0.075]]},
	# Razidir (TLC_463) — Guardian Naga (владелец в HsBrowser 2026-10-27, перепечён;
	# до HsFx-69..75 — Glabrezu, (вместо Fel Lord Betrug, DAL — владелец 2026-10-25: только
	# свежие; пробы Zakajz, Talgath, Kronn, G'huun, Vulcanos, Drest'agath, Broxigar,
	# Magtheridon Unreleased и др.): TLC463_Nazidir_CustomSummon (Timeline). Адаптация
	# (владелец): в HS разлом-жетон летит из угла экрана — здесь он с нажатия формируется в
	# точке посадки (рецепт pin), на 0.98 с удар — зелёные когти полосуют стол, всплеск
	# слизи, трещины. Жетон HS, его свечение-овал и контур легендарной рамки (владелец
	# 2026-10-25) и копия для соперника спрятаны, весь эффект под картой.
	# Выжигание пурпурное в цвет разлома.
	"razidir": {"frames": "razidir", "sounds": "razidir",
		"suppress_baked_card": [66, 128, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.800,
		"card": {"face": "mini", "reveal": 1.45, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM 0.85
		"cues": [[0.0, "Razidir_CustomSummon_Sound", 0.85]],
		# CameraShaker2: 0.1 по осям, рывок в ударе
		"shakers": [[0.95, 1.85, 0.08, [[0.0, 0.0], [0.04, 0.75], [0.5, 0.0], [1.0, 0.0]], 0.0219]]},
	# Inara Stormcrash (DMF_708) — Aerisi Kalinoth (вместо Ohn'ahra — владелец выбрал в
	# HsBrowser 2026-10-27): DMFFX_InaraStormcrash_CustomSummon (Timeline + FSM): синяя молния
	# прилетает слева (как в HS), бьёт в точку посадки, на 1.35 с вспыхивает и висит сфера бури
	# с разрядами. Сетки жетона HS спрятаны, весь эффект под картой. HsFx-87: трещины призыва HS
	# (GroundCracks/mesh_Cracks*) убраны — их центр залит по форме жетона (пятно у владельца).
	# Выжигание голубое в цвет молний.
	"inara": {"frames": "inara", "sounds": "inara",
		"card": {"face": "mini", "reveal": 1.82, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM 0.7 с задержкой 0.8 с
		"cues": [[0.8, "InaraStormcrash_CustomSummon_Sound", 0.7]],
		# CameraShakerAction FSM: 0.04 с 0.2 с, 0.03 с 1.0 с, рывок и спад
		"shakers": [[0.2, 1.2, 0.04, [[0.0, 1.0], [0.25, 0.0], [1.0, 0.0]], 0.075], [1.0, 2.0, 0.03, [[0.0, 1.0], [0.25, 0.0], [1.0, 0.0]], 0.075]]},
	# Mutanus the Devourer (WC_030) — Gar Shatterkeel (вместо Neptulon — владелец выбрал в
	# HsBrowser 2026-10-27): BARFX_MutanusTheDevourer_CustomSummon (FSM запускает Timeline):
	# в точке посадки закручивается тёмный водоворот, пузыри и блики воды, на 1.25 с всплеск
	# кольцом. Жетон HS (с миньоном) спрятан, весь эффект под картой; затемнение доски
	# (SetAmbientColor FSM) не берём. Выжигание бирюзовое.
	"mutanus": {"frames": "mutanus", "sounds": "mutanus",
		"card": {"face": "mini", "reveal": 1.72, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM 0.7: с начала и удар с 1.25 с
		"cues": [[0.0, "MutanusTheDevourer_CustomSummon", 0.7], [1.25, "MutanusTheDevourer_CustomSummon_Impact", 0.7]],
		# MainCameraShakerAction FSM: 0.03, 0.6 с
		"shakers": [[1.25, 1.85, 0.03, [[0.0, 1.0], [1.0, 0.0]], 0.0167]]},
	# Ravitz (BE_230) — Ogrémoch (вместо Nespirah — владелец выбрал в HsBrowser 2026-10-27):
	# BEFX_Ravitz_CustomSummon (Timeline): из точки посадки прорастают зелёные кристаллы скверны,
	# на 1.1 с они взрываются зелёной вспышкой, оседает пыль. Сетки жетона HS спрятаны,
	# весь эффект под картой. Выжигание ядовито-зелёное.
	"ravitz": {"frames": "ravitz", "sounds": "ravitz",
		"card": {"face": "mini", "reveal": 1.57, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.5 с начала, удар 0.6 с 1.1 с
		"cues": [[0.0, "BE_230_Ravitz_CustomSummon_Sound", 0.5], [1.1, "BE_230_Ravitz_CustomSummon_Impact_Sound", 0.6]],
		# CameraShaker2: два рывка 0.2 при росте кристаллов, удар 0.3
		"shakers": [[0.0, 0.296, 0.2, [[0.0, 1.0], [0.64, 0.84], [1.0, 0.0]], 0.075], [0.533, 0.83, 0.2, [[0.0, 1.0], [0.64, 0.84], [1.0, 0.0]], 0.075],
			[1.133, 1.4, 0.3, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Azshara, Ocean Lord (CATA_151) — Olhydra (вместо Neptulon the Tidehunter, TID — владелец
	# 2026-10-25: только свежие; пробы Neptulon BE, King Tide, Lady Azshara TIME):
	# CATAFX_LadyAzshara_CustomSummon (Timeline): в точке посадки фиолетовая вспышка с
	# молниями, снизу поднимается бирюзовая волна и на 1.2 с обрушивается на место карты —
	# всплеск брызг и пены. Жетон HS (с ним шлейф брызг) и копия для соперника спрятаны, весь
	# эффект под картой. Выжигание морской зелени в цвет волны.
	"azshara_ocean": {"frames": "azshara_ocean", "sounds": "azshara_ocean",
		"card": {"face": "mini", "reveal": 1.7, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7 с начала, удар 0.7 с 1.217 с
		"cues": [[0.0, "CATAFX_LadyAzshara_CustomSummon_Sound", 0.7], [1.217, "CATAFX_LadyAzshara_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2: (0.2, 0.3, 0.1) — у нас 0.25, рывок в ударе
		"shakers": [[1.233, 1.9, 0.25, [[0.0, 0.0], [0.04, 0.75], [0.5, 0.0], [1.0, 0.0]], 0.0219]]},
	# Y'Shaarj, Titan Bane (BE_784) — Marlos Urnrayle, медуза (вместо Mirrex — владелец
	# 2026-10-26: дарк фэнтези, розовые кристаллы не подходят; пробы Nespirah, Wallow, Renferal,
	# The Unknowable One, The Black Blood, Herenn, Eliza Goreblade и др.):
	# BEFX_YShaarjtheTitanBane_CustomSummon (Timeline): в пурпурной тьме собирается ядовитое
	# облако, на 0.55 с раскрываются ядовито-зелёные змеиные глаза (взгляд медузы), молнии,
	# яд расползается и гаснет. Жетон HS и его контур спрятаны, весь эффект под картой.
	# Выжигание ядовито-зелёное в цвет глаз.
	"yshaarj": {"frames": "yshaarj", "sounds": "yshaarj",
		"card": {"face": "mini", "reveal": 1.1, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7 с начала, удар 0.7 с 0.55 с
		"cues": [[0.0, "BEFX_YShaarjtheTitanBane_CustomSummon_Sound", 0.7], [0.55, "BEFX_YShaarjtheTitanBane_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2: 0.07 в ударе, сила линейно 1 -> 0
		"shakers": [[0.583, 2.081, 0.07, [[0.0, 0.99], [1.0, 0.0]], 0.075]]},
	# Azalina Soulsever (JAIL_430) — Ulitharid (вместо Irida — владелец выбрал в HsBrowser
	# 2026-10-27; Irida уходит к Oni): JAIL_430_AzalinaSoulsever_FAB_CustomSummon_FX (Timeline):
	# в точке посадки пульсирует фиолетовая сфера, из неё вырываются щупальца тьмы, на 1.45 с
	# сфера схлопывается и взрывается. Сетки жетона HS спрятаны, весь эффект под
	# картой. Выжигание фиолетовое.
	"azalina": {"frames": "azalina", "sounds": "azalina",
		"card": {"face": "mini", "reveal": 1.92, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.7 с начала, удар 0.7 с 1.45 с
		"cues": [[0.0, "JAIL_430_AzalinaSoulsever_FAB_CustomSummon_FX_Sound", 0.7], [1.45, "JAIL_430_AzalinaSoulsever_FAB_CustomSummon_FX_Impact_Sound", 0.7]],
		# CameraShaker2: рывок 0.2 в начале, удар 0.1
		"shakers": [[0.0, 0.35, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075], [1.483, 1.95, 0.1, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Staff of the Endbringer (TLC_EVENT_402) — Beholder (вместо Iso'rath — владелец выбрал в
	# HsBrowser 2026-10-27; Iso'rath уходит к Roper): TLCFX_StaffEndbringer_CustomSummon (FSM +
	# Timeline): зелёные и фиолетовые сгустки закручиваются вихрем в точке посадки, к ~1.2 с
	# собираются в сияющую сферу-око, она гаснет. Весь эффект под картой. Выжигание синее.
	"staff_endbringer": {"frames": "staff_endbringer", "sounds": "staff_endbringer",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM с начала: 0.7 и 0.9
		"cues": [[0.0, "SphereOfSapience_SocketIn_Sound", 0.7], [0.0, "Aessina_CustomSummon_Cast_Sound", 0.9]]},
	# Iso'rath (CATA_481) — была у Roper, существо убрано NE-50, анимация свободна (владелец в HsBrowser 2026-10-27, перепечён; до
	# HsFx-69..75 — Beholder), глаз-пожиратель (цена 5 — скромно, у места карты):
	# CATAFX_Iso'rath_CustomSummon (Timeline): фиолетовая воронка раскрывается, на 0.67 с
	# удар — пасть-цветок в светящейся сфере, щупальца тьмы кружат и гаснут к 2.5 с. Жетон HS
	# и его свечение спрятаны, весь эффект под картой. Выжигание фиолетовое в цвет портала.
	"isorath": {"frames": "isorath", "sounds": "isorath",
		"suppress_baked_card": [47, 109, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.700,
		"card": {"face": "mini", "reveal": 1.14, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: AudioSource 0.8 с начала; тряски камеры в Timeline нет
		"cues": [[0.0, "CATAFX_IsoRath_CustomSummon_Sound", 0.8]]},
	# Irida Sinseeker (JAIL_719) — Oni (владелец в HsBrowser 2026-10-27, перепечена; до
	# HsFx-69..75 — Ulitharid), иллитид (выбор владельца 2026-10-26 вместо
	# Mindflayer Kaahrj; пробы C'Thun Eye of the Empire без глаза, с лиловыми и разведёнными
	# щупальцами, 8 Hands, G'huun, Zer'Ontu, Herenn — не то): JAIL_719_IridaSinseeker_CustomSummon_FX
	# (Timeline): тёмный разрез рассекает пространство по диагонали, раскрывается синий портал,
	# на 1.48 с удар — ударная волна и синяя вспышка с трещинами. Жетон HS спрятан, весь эффект
	# под картой. Выжигание сине-фиолетовое в цвет портала.
	"irida": {"frames": "irida", "sounds": "irida",
		"card": {"face": "mini", "reveal": 1.95, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM: начало 0.6, удар 0.7 в 1.5 с (AudioSource 1)
		"cues": [[0.0, "JAIL_719_IridaSinseeker_FAB_CustomSummon_FX_Sound", 0.6], [1.5, "JAIL_719_IridaSinseeker_FAB_CustomSummon_FX_Impact_Sound", 0.7]],
		# CameraShaker2: 0.2 по осям в разрезе, 0.1 в ударе, сила линейно 1 -> 0
		"shakers": [[0.0, 0.817, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075], [1.483, 1.917, 0.1, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Kith'ix (BE_090) — Elder Brain, древний разум (вместо N'Zoth, God of the Deep; пробы
	# Umbra, N'Zoth Dream's End, Mastermind Yogg-Saron — владелец 2026-10-26): BEFX_Kithix_CustomSummon
	# (Timeline): по краям экрана сверкают фиолетовые молнии, на 0.6 с с неба бьёт столб молнии
	# в место карты, на 1.05 с удар — псионическая вспышка, ударная волна, дуги молний у земли.
	# Затемнение экрана (Vignette_Backing*) убрано, жетон HS спрятан, весь эффект под картой.
	# Выжигание фиолетовое в цвет молний.
	"kithix": {"frames": "kithix", "sounds": "kithix",
		"card": {"face": "mini", "reveal": 1.52, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: начало с 0 с, удар с 0.967 с (AudioSource 1)
		"cues": [[0.0, "BE_090_Kithix_CustomSummon_Sound", 1.0], [0.967, "BE_090_Kithix_CustomSummon_ImpactSound", 1.0]],
		# CameraShaker2: дрожь 0.013 нарастает до удара, в ударе (0.2, 0.3) — у нас 0.25, рывок и спад
		"shakers": [[0.0, 1.05, 0.013, [[0.0, 0.0], [0.49, 0.99], [1.0, 0.99]], 0.0708],
			[1.05, 1.717, 0.25, [[0.0, 0.51], [0.5, 0.0], [1.0, 0.0]], 0.0708]]},
	# The Black Blood (CATA_300) — Aboleth, древняя слизистая тварь из глубин (вместо Soggoth;
	# пробы Maladaar, Uluu — владелец 2026-10-26): CATA_300_TheBlackBlood_CustomSummon (Timeline):
	# из лужи вскипает фиолетовый ком слизи, на 1.1 с всплеск и вспышка, слизь расплёскивается,
	# лужа остаётся под картой и дрожит. Жетон HS, свечение миньона и купол ShieldFX спрятаны,
	# весь эффект под картой. Выжигание фиолетовое в цвет слизи.
	"blackblood": {"frames": "blackblood", "sounds": "blackblood",
		"card": {"face": "mini", "reveal": 1.57, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: начало с 0 с, удар с 1.267 с (AudioSource 0.7)
		"cues": [[0.0, "CATA_300_TheBlackBlood_CustomSummon_Sound", 0.7], [1.267, "Buttons_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2: 0.05 нарастает до удара, в ударе 0.07 рывком и спад
		"shakers": [[0.198, 1.1, 0.05, [[0.0, 0.0], [1.0, 1.0]], 0.075],
			[1.1, 3.15, 0.07, [[0.0, 0.26], [0.13, 0.67], [0.37, 0.11], [0.68, 0.02], [1.0, 0.0]], 0.075]]},
	# Magmaw (CATA_550) — Neogi (выбор владельца 2026-10-27 из HsBrowser вместо Wallow; пробы
	# Anub'Rekhan, Broodqueen Sha'kar, Kerrigan, Renferal, Omen): CATAFX_Magmaw_CustomSummon
	# (Timeline): бурый дым ползёт по верху экрана, лавовый червь роет землю и вырывается справа
	# снизу, на 1.67 с взрыв огня и камней у места карты, дым и угли. Полёт червя — как в HS
	# (владелец). Жетон HS спрятан, весь эффект под картой. Выжигание огненно-оранжевое.
	"magmaw": {"frames": "magmaw", "sounds": "magmaw",
		"card": {"face": "mini", "reveal": 2.14, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline: начало с 0 с, удар с 0.95 с (AudioSource 1)
		"cues": [[0.0, "CATAFX_Magmaw_CustomSummon_Sound", 1.0], [0.95, "CATAFX_Magmaw_CustomSummon_ImpactSound", 1.0]],
		# CameraShaker2: толчки червя 0.05, 0.04, 0.1, в ударе 0.2, сила линейно 1 -> 0
		"shakers": [[0.117, 0.35, 0.05, [[0.0, 1.0], [1.0, 0.0]], 0.075], [0.35, 0.583, 0.05, [[0.0, 1.0], [1.0, 0.0]], 0.075],
			[1.0, 1.133, 0.04, [[0.0, 1.0], [1.0, 0.0]], 0.075], [1.367, 1.533, 0.1, [[0.0, 1.0], [1.0, 0.0]], 0.075],
			[1.683, 2.1, 0.2, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Shadowcrafter Scabbs (AV_203) — Death Tyrant (выбор владельца 2026-10-27 из HsBrowser вместо
	# G'huun; пробы C'Thun the Shattered, C'Thun Eye of the Empire, Kel'Thuzad, Bonelord):
	# AVFX_ShadowcrafterScabbs_CustomSummon_Spell (обёртка _Super; эффект карты-героя по FSM —
	# клип аниматора CustomSummon и частицы Timeline через controls): чёрный дым собирается,
	# алая лента теней влетает сверху в место карты, на 1.8 с взрыв чёрного дыма, ударная волна.
	# Жетон и тень портрета героя (SocketShadowRoot) спрятаны. На тёмной доске эффект тихий —
	# владелец берёт всё равно. Выжигание алое.
	# HsFx-92: свечение формы жетона HS, которое включает анимация, спрятано hideRx.
	"scabbs": {"frames": "scabbs", "sounds": "scabbs",
		"card": {"face": "mini", "reveal": 2.3, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM в начале (громкость в FSM не выгружена, AudioSource 1 — берём 0.8);
		# звук удара (TheAmazingReno) в FSM выключен
		"cues": [[0.0, "ShadowcrafterScabbs_CustomSummon_sound", 0.8]],
		# CameraShaker2: 0.05 нарастает до 1.08 с, в ударе 0.09, сила 1 -> 0
		"shakers": [[0.0, 1.083, 0.05, [[0.0, 0.0], [1.0, 1.0]], 0.075], [1.8, 3.683, 0.09, [[0.0, 1.0], [1.0, 0.0]], 0.075]]},
	# Broxigar (TIME_020) — Lich: TIME_020_Broxigar_Fab_CustomSummon (Timeline): в точке посадки
	# открывается ядовито-зелёный портал, на 1.0 с удар — зелёная вспышка и искры скверны. Сетки
	# жетона HS спрятаны, весь эффект под картой. Выжигание зелёное. Владелец выбрал в
	# HsBrowser 2026-10-27.
	"broxigar": {"frames": "broxigar", "sounds": "broxigar",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIME_020_Broxigar_Fab_CustomSummon_Sound", 0.8], [1, "TIME_020_Broxigar_Fab_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1, 1.75, 0.5, [[0, 1], [1, 0]], 0.075], [0, 0.35, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Sylvanas, the Accused (CORE_MAW_033) — Revenant: MAWFX_SylvanasTheAccused_CustomSummon
	# (Timeline): тёмный плащ-дым и пряди крика банши стягиваются к точке посадки, на 1.67 с
	# удар — багровая дымка. Жетон HS спрятан, весь эффект под картой. Выжигание фиолетовое.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"sylvanastheaccused": {"frames": "sylvanastheaccused", "sounds": "sylvanastheaccused",
		"card": {"face": "mini", "reveal": 2.14, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "SylvanasTheAccused_CustomSummon_Sound", 0.6], [1.67, "SylvanasTheAccused_CustomSummon_Impact_Sound", 0.6]],
		# CameraShaker2
		"shakers": [[1.667, 2.867, 0.1, [[0, 1], [1, 0]], 0.075], [0.767, 1.467, 0.05, [[0, 0], [0.47, 0.97], [0.88, 0.8], [1, 0]], 0.075]]},
	# Tichondrius (CORE_CATA_001) — Vampire: в точке посадки разгорается ядовито-зелёный шар
	# скверны, на 0.95 с вспышка, разлетаются летучие мыши. Жетон HS спрятан, весь эффект под
	# картой. Выжигание зелёное. Владелец выбрал в HsBrowser 2026-10-27.
	"tichondrius": {"frames": "tichondrius", "sounds": "tichondrius",
		"card": {"face": "mini", "reveal": 1.42, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Tichondrias_CustomSummon_Sound", 0.9]],
		# CameraShaker2
		"shakers": [[0, 0.35, 0.2, [[0, 1], [1, 0]], 0.075], [0.917, 1.667, 0.5, [[0, 1], [1, 0]], 0.075]]},
	# Omen (EDR_421) — Shield Guardian: багровая лента прилетает слева (как в HS) и бьёт в точку
	# посадки, на 0.7 с алая сфера, искры гаснут. Сетки жетона HS спрятаны, весь эффект под
	# картой. Выжигание алое. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-84: контур жетона HS в центре (FX_Token_*) спрятан hideRx.
	"omen": {"frames": "omen", "sounds": "omen",
		"card": {"face": "mini", "reveal": 1.17, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Omen_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[0.717, 1.3, 0.2, [[0, 1], [1, 0]], 0.075], [0.017, 0.367, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Azure Queen Sindragosa (TIME_852) — Silver Dragon: фиолетовый вихрь-крыло проносится к
	# точке посадки, на 0.95 с вспышка — белое сияние с фиолетовыми молниями и золотым светом.
	# Сетки жетона HS спрятаны, весь эффект под картой. Выжигание фиолетовое. Владелец выбрал
	# в HsBrowser 2026-10-27.
	"azurequeensindrago": {"frames": "azurequeensindrago", "sounds": "azurequeensindrago",
		"suppress_baked_card": [64, 126, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.820,
		"card": {"face": "mini", "reveal": 1.42, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIMEFX_AzureQueenSindragosa_CustomSummon_Cast_Sound", 0.8], [0.967, "TIMEFX_AzureQueenSindragosa_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0.667, 0.917, 0.4, [[0, 1], [1, 0]], 0.044], [0, 0.667, 0.1, [[0, 1], [1, 0]], 0.055], [0.933, 1.967, 0.3, [[0, 1], [1, 0]], 0.038]]},
	# Medivh the Hallowed (TIME_890) — Solar: у точки посадки встаёт витражная дверь портала в
	# языках пламени, на 1.4 с огненный взрыв. Жетон HS и виньетка спрятаны, весь эффект под
	# картой. Выжигание огненное. Владелец выбрал в HsBrowser 2026-10-27.
	"medivhthehallowed": {"frames": "medivhthehallowed", "sounds": "medivhthehallowed",
		"card": {"face": "mini", "reveal": 1.87, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "MedivhTheHallowed_CustomSummon_Cast_Sound", 0.8], [1.55, "MedivhTheHallowed_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.45, 1.917, 0.04, [[0, 1], [1, 0]], 0.075]]},
	# Jace Darkweaver (SW_044) — Green Hag (переехал в Feywild: NE-45 на 49900, NE-46 на 49920): из точки посадки валит ядовито-зелёный дым скверны,
	# на 1.4 с вспышка, дым тает. Трещины в земле спрятаны, весь эффект под картой. Выжигание
	# зелёное. Владелец выбрал в HsBrowser 2026-10-27.
	"jacedarkweaver": {"frames": "jacedarkweaver", "sounds": "jacedarkweaver",
		"suppress_baked_card": [91, 153, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.320,
		"card": {"face": "mini", "reveal": 1.87, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[1.4, "JaceDarkweaver_CustomSummon_Impact_Sound", 0.5]]},
	# Thunderbringer (WW_440) — Nightmare: над точкой посадки клубятся грозовые тучи, бьют синие
	# молнии, на 1.53 с удар — голубая вспышка. Сетки жетона HS и виньетка бури спрятаны, весь
	# эффект под картой. Выжигание голубое. Владелец выбрал в HsBrowser 2026-10-27.
	"thunderbringer": {"frames": "thunderbringer", "sounds": "thunderbringer",
		"card": {"face": "mini", "reveal": 2.00, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Thunderbringer_CustomSummon_Cast_Sound", 0.6], [1.53, "Thunderbringer_CustomSummon_Impact_Sound", 0.6]],
		# CameraShaker2
		"shakers": [[1.467, 2, 0.15, [[0, 1], [1, 0]], 0.075], [0.967, 1.467, 0.05, [[0, 0], [0.23, 0.5], [1, 0.5]], 0.075]]},
	# Drest'agath (BE_703) — Sylgar: в точке посадки открывается огненный глаз в кольце пламени
	# (скромно — карта стоит 1), на 1.17 с он гаснет искрами. Жетон HS спрятан, весь эффект под
	# картой. Выжигание алое. Владелец выбрал в HsBrowser 2026-10-27.
	"drestagath": {"frames": "drestagath", "sounds": "drestagath",
		"card": {"face": "mini", "reveal": 1.64, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BE_703_Drestagath_CustomSummon_FX_Sound", 0.7], [1.2, "BE_703_Drestagath_CustomSummon_FX_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0, 0.167, 0.2, [[0, 1], [1, 0]], 0.075], [0.7, 1.167, 0.05, [[0, 0], [1, 1]], 0.075], [1.167, 1.633, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# N'Zoth, Dream's End (BE_017) — Xanathar: пурпурные тучи бездны и золотой свет, на 1.45 с
	# огненное кольцо, раскалённые трещины гаснут. Сетки жетона HS спрятаны, весь
	# эффект под картой. Выжигание огненное. Владелец выбрал в HsBrowser 2026-10-27.
	"nzothdreamsend": {"frames": "nzothdreamsend", "sounds": "nzothdreamsend",
		"card": {"face": "mini", "reveal": 1.92, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BE_017_NzothDreamsEnd_CustomSummon_Sound", 0.8], [1.43, "BE_017_NzothDreamsEnd_CustomSummon_ImpactSound", 0.8]],
		# CameraShaker2
		"shakers": [[1.567, 2.583, 0.2, [[0, 1], [1, 0]], 0.075], [0.517, 1.1, 0.075, [[0, 1], [0.99, 0.7]], 0.1]]},
	# Zer'Ontu (BE_790) — Blink Dog: слева мерцает фиолетовый разлом, синий вихрь переносится к
	# точке посадки, на 1.45 с вспышка, голубой дым. Сетки жетона HS спрятаны, весь эффект
	# под картой. Выжигание голубое. Владелец выбрал в HsBrowser 2026-10-27. HsFx-88: воронка по
	# форме жетона (CracksRoot/Cracks_Token_*) убрана по слову владельца.
	"zerontu": {"frames": "zerontu", "sounds": "zerontu",
		"card": {"face": "mini", "reveal": 1.92, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BE_790_ZerOntu_CustomSummon_Sound", 1], [1.32, "BE_790_ZerOntu_CustomSummon_ImpactSound", 1]],
		# CameraShaker2
		"shakers": [[1.517, 2.533, 0.2, [[0, 1], [1, 0]], 0.075], [0.517, 1.1, 0.075, [[0, 1], [0.99, 0.7]], 0.1]]},
	# Hodir, Father of Giants (TTN_752) — Cloud Giant: ледяной вихрь кружит над точкой посадки и
	# сжимается, на 1.32 с голубая вспышка. Сетки жетона HS спрятаны, весь эффект под картой.
	# Выжигание голубое. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-92: свечение формы жетона HS, которое включает анимация, спрятано hideRx.
	"hodirfatherofgiant": {"frames": "hodirfatherofgiant", "sounds": "hodirfatherofgiant",
		"card": {"face": "mini", "reveal": 1.79, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "HodirFatherGiants_CustomSummon_Sound", 0.9], [1.32, "HodirFatherGiants_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0.833, 1.267, 0.05, [[0, 0], [0.21, 0.51], [0.7, 1], [1, 0]], 0.174], [1.317, 1.783, 0.15, [[0, 1], [1, 0]], 0.131]]},
	# Eliza Goreblade (VAC_426) — была у Pirate Captain, существо убрано NE-50, анимация свободна: два кровавых клинка бьют крестом в точку
	# посадки, на 1.08 с алая вспышка, кровавый знак гаснет. Трещины от клинков спрятаны, весь
	# эффект под картой. Выжигание алое. Владелец выбрал в HsBrowser 2026-10-27.
	"elizagoreblade": {"frames": "elizagoreblade", "sounds": "elizagoreblade",
		"suppress_baked_card": [72, 134, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.980,
		"card": {"face": "mini", "reveal": 1.55, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ElizaGoreBlade_CustomSummon_Sound", 0.9]],
		# CameraShaker2
		"shakers": [[0.1, 0.9, 0.05, [[0, 0], [0.5, 1], [0.99, 0]], 0.075], [1.083, 2.75, 0.07, [[0, 0.26], [0.22, 0.64], [0.37, 0.11], [0.68, 0.02], [1, 0]], 0.075]]},
	# Bonelord Frostwhisper (RLK_591) — Young White Dragon: снизу к точке посадки поднимается
	# ледяной луч, на 1.63 с морозный взрыв, иней оседает. Жетон HS спрятан, весь эффект под
	# картой. Выжигание голубое. Владелец выбрал в HsBrowser 2026-10-27.
	"bonelordfrostwhisp": {"frames": "bonelordfrostwhisp", "sounds": "bonelordfrostwhisp",
		"suppress_baked_card": [105, 167, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.560,
		"card": {"face": "mini", "reveal": 2.10, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BonelordFrostwhisper_CustomSummon_Sound", 0.8], [1.63, "BonelordFrostwhisper_CustomSummon_Impact_Sound", 0.6]],
		# CameraShaker2
		"shakers": [[1.633, 3.149, 0.15, [[0, 0.35], [1, 0]], 0.059]]},
	# Anachronos (CORE_RLK_919) — Adult Brass Dragon: золотая лента времени прилетает слева
	# снизу, закручивается кольцом у точки посадки, на 0.8 с вспышка — пылающее золотое кольцо.
	# Жетон HS спрятан, весь эффект под картой. Выжигание золотое. Владелец выбрал в HsBrowser
	# 2026-10-27.
	"anachronos": {"frames": "anachronos", "sounds": "anachronos",
		"suppress_baked_card": [55, 117, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.080,
		"card": {"face": "mini", "reveal": 1.27, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Anachronos_CustomSummon_Sound", 0.7], [0.8, "Anachronos_CustomSummon_Impact_Sound", 0.4]],
		# CameraShaker2
		"shakers": [[0.833, 2.183, 0.05, [[0, 1], [1, 0]], 0.075]]},
	# Mister Clocksworth (TIME_038t3) — Ancient Brass Dragon: золотая спираль времени с синим
	# светом закручивается в точке посадки, на 1.52 с взрыв голубого и золотого огня. Жетон HS
	# спрятан, весь эффект под картой. Выжигание голубое. Владелец выбрал в HsBrowser
	# 2026-10-27.
	"misterclocksworth": {"frames": "misterclocksworth", "sounds": "misterclocksworth",
		"card": {"face": "mini", "reveal": 1.99, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIMEFX_MisterClocksWorth_CustomSummon_Sound", 0.4], [1.52, "TIMEFX_MisterClocksWorth_CustomSummon_Impact_Sound", 0.4]],
		# CameraShaker2
		"shakers": [[0.4, 1.383, 0.07, [[0, 0.26], [0.25, 0.97], [0.4, 0.22], [0.68, 0.02], [1, 0]], 0.075], [1.383, 2.183, 0.07, [[0, 0.26], [0.25, 0.65], [0.4, 0.22], [0.68, 0.02], [1, 0]], 0.129]]},
	# Gorm the Worldeater (GDB_842) — Ankheg: из точки посадки бьёт песок и пыль, земля
	# разверзается, на 1.3 с выброс песка. Сетки жетона HS спрятаны, весь эффект под картой.
	# Выжигание песочное. Владелец выбрал в HsBrowser 2026-10-27.
	"gormtheworldeater": {"frames": "gormtheworldeater", "sounds": "gormtheworldeater",
		"card": {"face": "mini", "reveal": 1.77, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "GormtheWorldeater_CustomSummon_Sound", 0.5]],
		# CameraShaker2
		"shakers": [[0, 0.583, 0.1, [[0, 1], [1, 0]], 0.075], [0.617, 1.2, 0.1, [[0, 1], [1, 0]], 0.075], [1.3, 2.167, 0.1, [[0, 1], [1, 0]], 0.075]]},
	# Sunsapper Lynessa (VAC_507) — Deva: в точке посадки разгорается солнце, вокруг извиваются
	# огненные змеи, на 1.27 с вспышка, жар гаснет. Жетон HS спрятан, весь эффект под картой.
	# Выжигание огненное. Владелец выбрал в HsBrowser 2026-10-27.
	"sunsapperlynessa": {"frames": "sunsapperlynessa", "sounds": "sunsapperlynessa",
		"card": {"face": "mini", "reveal": 1.74, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "SunsapperLynessa_CustomSummon_Cast_Sound_", 0.5], [1.27, "SunsapperLynessa_CustomSummon_Impact_Sound_", 0.5]],
		# CameraShaker2
		"shakers": [[1.233, 2.283, 0.07, [[0, 1], [1, 0]], 0.122], [0, 1.15, 0.07, [[0, 0], [1, 1]], 0.049]]},
	# Time Adm'ral Hooktail (TIME_713) — Dust Mephit: золотой вихрь песка прилетает слева (как в
	# HS), на 1.25 с сфера голубого времени. Сетки жетона HS спрятаны, весь эффект под
	# картой. Выжигание золотое. Владелец выбрал в HsBrowser 2026-10-27.
	"timeadmralhooktail": {"frames": "timeadmralhooktail", "sounds": "timeadmralhooktail",
		"card": {"face": "mini", "reveal": 1.72, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Timecap_nHooktail_CustomSummon_Trigger_Sound", 0.6], [1, "Timecap_nHooktail_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.25, 2.233, 0.3, [[0, 0], [0.04, 0.72], [0.5, 0]], 0.0219]]},
	# Toy Captain Tarim (TOY_813t) — Stone Giant: в точке посадки вспыхивают золотые искры и
	# камни, на 1.5 с золотой взрыв щита. Сетки жетона HS спрятаны, весь эффект под картой.
	# Выжигание золотое. Владелец выбрал в HsBrowser 2026-10-27.
	"toycaptaintarim": {"frames": "toycaptaintarim", "sounds": "toycaptaintarim",
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TOY_813_ToyCaptainTarim_CustomSummon_Sound", 0.4], [1.5, "TOY_813_ToyCaptainTarim_CustomSummon_Impact_Sound", 0.4]],
		# CameraShaker2
		"shakers": [[0.367, 1.35, 0.04, [[0, 0.26], [0.12, 0.96], [0.39, 0.52], [0.98, 0.43]], 0.208], [1.467, 2.933, 0.06, [[0, 0.26], [0.12, 0.96], [0.47, 0.15], [1, 0]], 0.075]]},
	# Elise, Badlands Savior (WW_392): золотые ленты света сходятся в точку
	# посадки, на 1.43 с вспышка. Жетон HS спрятан, весь эффект под картой. Выжигание золотое.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"elisebadlandssavio": {"frames": "elisebadlandssavio", "sounds": "elisebadlandssavio",
		"card": {"face": "mini", "reveal": 1.90, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "EliseBadlandsSavior_CustomSummon_Sound", 0.6], [1.43, "EliseBadlandsSavior_CustomSummon_Impact_Sound", 0.6]],
		# CameraShaker2
		"shakers": [[1.417, 2.417, 0.03, [[0, 1], [1, 0]], 0.075]]},
	# Aya, Lotus Kingpin (JAIL_504) — Murder Comet: фиолетовая туча закрывает верх поля,
	# зелёный удар клинка бьёт в точку посадки, на 1.5 с вспышка. Сетки жетона HS спрятаны,
	# весь эффект под картой. Выжигание фиолетовое. Владелец выбрал в HsBrowser 2026-10-27.
	"ayalotuskingpin": {"frames": "ayalotuskingpin", "sounds": "ayalotuskingpin",
		"suppress_baked_card": [97, 159, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.720,
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "AyaLotusKingpin_CustomSummon_Sound", 0.7], [1.5, "AyaLotusKingpin_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.483, 2.133, 0.06, [[0, 1], [1, 0]], 0.075]]},
	# Endtime Murozond (END_037): в точке посадки рождается синяя сфера,
	# молнии бьют во все стороны, на 1.25 с удар. Сетки жетона HS и виньетка-прожектор
	# спрятаны, весь эффект под картой. Выжигание синее. Владелец выбрал в HsBrowser 2026-10-27.
	"endtimemurozond": {"frames": "endtimemurozond", "sounds": "endtimemurozond",
		"suppress_baked_card": [82, 144, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.620,
		"card": {"face": "mini", "reveal": 1.72, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ENDFX_EndtimeMurozond_CustomSummon_Sound", 0.7], [1.25, "ENDFX_EndtimeMurozond_CustomSummon_Impact_Sound", 0.9]],
		# CameraShaker2
		"shakers": [[1.25, 1.917, 0.5, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219], [0.317, 0.983, 0.5, [[0, 0], [0.04, 0.75], [0.09, 0], [0.5, 0]], 0.0219]]},
	# Nozdormu, Bronze Aspect (CATA_473) — Brackish Trudge: бронзовые кольца времени
	# сходятся к точке посадки, на 1.53 с белая вспышка. Сетки жетона HS спрятаны, весь
	# эффект под картой. Выжигание бронзовое. Владелец выбрал в HsBrowser 2026-10-27.
	"nozdormubronzeaspe": {"frames": "nozdormubronzeaspe", "sounds": "nozdormubronzeaspe",
		"suppress_baked_card": [99, 161, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.080,
		"card": {"face": "mini", "reveal": 2.00, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "NozdormuBronzeAspect_CustomSummon_Sound", 0.9]],
		# CameraShaker2
		"shakers": [[1.429, 2.267, 0.15, [[0, 1], [1, 0]], 0.0407], [0.483, 1.05, 0.1, [[0, 0], [1, 1]], 0.0124]]},
	# Titanographer Osk (TLC_452t35) — Nafas: медно-синяя лента пролетает к
	# точке посадки, на 1.48 с огненная вспышка. Сетки жетона HS спрятаны, весь эффект под
	# картой. Выжигание медное. Владелец выбрал в HsBrowser 2026-10-27.
	"titanographerosk": {"frames": "titanographerosk", "sounds": "titanographerosk",
		"card": {"face": "mini", "reveal": 1.95, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TLCFX_Titangrapher_CustomSummon_Sound", 0.5], [1.48, "TLCFX_Titangrapher_CustomSummon_Impact_Sound", 0.5]],
		# CameraShaker2
		"shakers": [[1.233, 1.9, 0.1, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# Aranna, Thrill Seeker (VAC_501) — Biha Babir: ядовито-зелёный рывок слева, на
	# 1.25 с зелёный взрыв скверны. Сетки жетона HS спрятаны, весь эффект под картой.
	# Выжигание зелёное. Владелец выбрал в HsBrowser 2026-10-27.
	"arannathrillseeker": {"frames": "arannathrillseeker", "sounds": "arannathrillseeker",
		"card": {"face": "mini", "reveal": 1.72, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ArannaTheExtreme_CustomSummon_Cast_Sound", 0.8], [1.25, "ArannaTheExtreme_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.25, 1.917, 0.2, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# Ultraxion (CATA_497) — Gulthias Blight: фиолетовый вихрь сумерек снизу, на 1.28 с
	# фиолетовая сфера с молниями. Жетон HS спрятан, весь эффект под картой. Выжигание
	# фиолетовое. Владелец выбрал в HsBrowser 2026-10-27.
	"ultraxion": {"frames": "ultraxion", "sounds": "ultraxion",
		"suppress_baked_card": [84, 146, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.660,
		"card": {"face": "mini", "reveal": 1.75, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CATAFX_Ultraxion_CustomSummon_Sound", 0.7], [1.28, "CATAFX_Ultraxion_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.283, 1.75, 0.04, [[0, 1], [1, 0]], 0.075]]},
	# The Lich King (CORE_ICC_314) — Frost Giant: LichKing_CustomSummon (старый префаб, по FSM без
	# Timeline): падает снег, в точку посадки бьёт снежный вихрь, вспыхивает синее пламя, на 2.4 с
	# ледяной удар и ударная волна. Весь экран замерзает (HsFx-81, владелец: «морозь весь экран»):
	# RenderToTexture HS повторён в HsRender (rtt) — иней FrostGround по маске частиц Alpha,
	# растянут на экран, полупрозрачный, гаснет 5.4–7.4 с; души, сугробы и трещины доски на месте.
	# Выжигание ледяное голубое. Владелец выбрал в HsBrowser 2026-10-27.
	"thelichking": {"frames": "thelichking", "sounds": "thelichking",
		"card": {"face": "mini", "reveal": 2.87, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM: ветер 0.7 с начала, удар 0.75 с 1.5 с
		"cues": [[0.0, "LichKing_CustomSummon_Wind_Sound", 0.7], [1.5, "LichKing_CustomSummon_Impact_Sound", 0.75]],
		# MainCameraShakerAction FSM: 0.5 (у нас 0.3) с 2.6 с, 1 с
		"shakers": [[2.6, 3.6, 0.3, [[0.0, 1.0], [1.0, 0.0]], 0.0167]]},
	# Kel'Thuzad (FP1_013) — Owlbear removed in NE-51; animation available: Kelthuzad_CustomSummon (старый префаб, по FSM): над точкой
	# посадки клубится ледяной туман с аркановым кольцом, на 1.5 с туман оседает ударом. Свечение
	# портрета (GlowQuad, клип legacy) спрятано. Выжигание голубое. Владелец выбрал в HsBrowser
	# 2026-10-27.
	"kelthuzad": {"frames": "kelthuzad", "sounds": "kelthuzad",
		"suppress_baked_card": [97, 159, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.550,
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM 1.0 с начала
		"cues": [[0.0, "KelThuzad_CustomSummon_Sound_01", 1.0]],
		# MainCameraShakerAction FSM: 0.12 с 1.5 с, 0.6 с
		"shakers": [[1.5, 2.1, 0.12, [[0.0, 1.0], [1.0, 0.0]], 0.0167]]},
	# Prince Malchezaar (LT24_821H) — была у High Fae Kindguard, существо убрано NE-45, анимация свободна: Malchezaar_CustomSummon (по FSM): в точке
	# посадки открывается синий портал с кольцами и звёздами, на 1.5 с теневой удар. Свечение
	# миньона и осколки (mesh_ImpactShatter) спрятаны. Выжигание фиолетовое. Владелец выбрал в
	# HsBrowser 2026-10-27.
	"princemalchezaar": {"frames": "princemalchezaar", "sounds": "princemalchezaar",
		"suppress_baked_card": [97, 159, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.750,
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM: портал 0.9 с начала, удар 0.7 с 1.5 с
		"cues": [[0.0, "MalchezaarReturns_CustomSummon_Emerge_Sound", 0.9], [1.5, "MalchezaarReturns_CustomSummon_Land_Sound", 0.7]]},
	# Altruis the Outcast (TOY_401t2) — была у Witherbloom Apprentice, существо убрано NE-45, анимация свободна: Altruis_CustomSummon (по FSM,
	# аниматор CustomSummon): фиолетовые и зелёные вихри скверны кружат над точкой посадки, на
	# 0.95 с огненный выброс. Свечение миньона спрятано. Выжигание фиолетовое. Владелец
	# выбрал в HsBrowser 2026-10-27.
	"altruistheoutcast": {"frames": "altruistheoutcast", "sounds": "altruistheoutcast",
		"suppress_baked_card": [64, 126, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.780,
		"card": {"face": "mini", "reveal": 1.42, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlayClipAction FSM 0.7: с начала и удар с 0.95 с
		"cues": [[0.0, "Altruis_CustomSummon_Sound", 0.7], [0.95, "Altruis_CustomSummon_Impact_Sound", 0.7]],
		# MainCameraShakerAction FSM: 0.05, 0.25 с
		"shakers": [[0.95, 1.2, 0.05, [[0.0, 1.0], [1.0, 0.0]], 0.0167]]},
	# Blood-Queen Lana'thel (CORE_ICC_841) — Red Slaad: BloodQueenLanathel_CustomSummon (старый
	# префаб, по FSM): тьма втягивается в точку посадки, кружат кровавые лопасти, раскрываются
	# крылья сан'лейн, на 1.0 с багровый выброс дыма. Выжигание алое. Владелец выбрал в HsBrowser
	# 2026-10-27.
	"bloodqueenlanathel": {"frames": "bloodqueenlanathel", "sounds": "bloodqueenlanathel",
		"suppress_baked_card": [67, 129, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.980,
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlaythroughAction FSM 0.7 x AudioSource 0.6; втягивание (AudioSource частиц) 0.5
		"cues": [[0.0, "BloodQueenLanathel_CustomSummon_Sound", 0.45], [0.0, "Warlock_SiphonSoul_CasterImpact_1", 0.5]],
		# MainCameraShakerAction FSM: 0.15 с 1.0 с, 0.25 с
		"shakers": [[1.0, 1.25, 0.15, [[0.0, 1.0], [1.0, 0.0]], 0.0167]]},
	# Wrathion (Story_06_Wrathion) — Barbed Devil: Wrathion_CustomSummon (по FSM, аниматор
	# FX_Wrathion_CIP с 0.6 с): над точкой посадки бьют красные молнии, тёмный дым, на 1.0 с
	# вспышка. Квад миньона (SummonMinion_quad) спрятан. Выжигание алое. Владелец выбрал в
	# HsBrowser 2026-10-27.
	"wrathion": {"frames": "wrathion", "sounds": "wrathion",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlaythroughAction FSM 1.0 x AudioSource 0.9
		"cues": [[0.0, "Wrathion_CustomSummon_Sound", 0.9]]},
	# Moroes (KAR_044) — Ice Devil: Moroes_CustomSummon (старый префаб, по FSM): в точке посадки
	# клубится тёмный дым, загораются свечи, на 1.2 с белая вспышка и искры. Выжигание
	# фиолетовое. Владелец выбрал в HsBrowser 2026-10-27.
	"moroes": {"frames": "moroes", "sounds": "moroes",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlaythroughAction FSM 0.8
		"cues": [[0.0, "Moroes_CustomSummon_Sound", 0.8]]},
	# Arch-Villain Rafaam (CORE_DAL_422) — Horned Devil: ArchVillianRafaam_CustomSummon (по FSM,
	# аниматор): багровые и фиолетовые ленты закручиваются у точки посадки, на 0.5 с молнии и
	# вспышка. Свечение рамки (evil_glow*, оранжевый щит) спрятано. Выжигание
	# фиолетовое. Владелец выбрал в HsBrowser 2026-10-27. HsFx-88: воронка-трещина по форме жетона
	# (impact cracks) убрана по слову владельца.
	"archvillainrafaam": {"frames": "archvillainrafaam", "sounds": "archvillainrafaam",
		"card": {"face": "mini", "reveal": 0.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# AudioPlaythroughAction FSM 0.5
		"cues": [[0.0, "ArchVillianRafaam_CustomSummon", 0.5]],
		# CameraShakerAction FSM: 0.5 (у нас 0.3) с 0.5 с
		"shakers": [[0.5, 1.0, 0.3, [[0.0, 1.0], [1.0, 0.0]], 0.0167]]},
	# Dave Berard (CRED_215, эффект Stormcaller Bru'kan AVFX_BrukanElements, обёртка _Super: спелл
	# AVFX_BrukanElements_CustomSummon_Spell) — Chimera: струи огня, воды и пыли стягиваются к
	# точке посадки, на 1.05 с вспышка стихий, на 1.8 с огненное кольцо. Портрет героя HS
	# спрятан. Выжигание огненное. Владелец выбрал в HsBrowser 2026-10-28.
	"daveberard": {"frames": "daveberard", "sounds": "daveberard",
		"card": {"face": "mini", "reveal": 2.27, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# звуки FSM: начало и удар с 1.8 с
		"cues": [[0.0, "AVFX_BrukanElements_CustomSummon_Start_Sound", 0.7], [1.8, "AVFX_BrukanElements_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.833, 3.717, 0.09, [[0, 1], [0.44, 0.12], [1, 0]], 0.075], [0, 1.083, 0.05, [[0, 0], [0.1, 0.08], [0.9, 0.08], [1, 0]], 0.075], [1.05, 1.733, 0.03, [[0, 0.31], [0.15, 0.8], [1, 0]], 0.075]]},
	# Beaststalker Tavish (AV_113, обёртка _Super: спелл AVFX_TavishBeastStalker_CustomSummon_Spell)
	# — Weretiger: огненный выстрел снизу, на 1.28 с удар — облако пыли. Портрет героя HS
	# спрятан. Выжигание оранжевое. Владелец выбрал в HsBrowser 2026-10-27.
	"beaststalkertavish": {"frames": "beaststalkertavish", "sounds": "beaststalkertavish",
		"suppress_baked_card": [84, 146, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.080,
		"card": {"face": "mini", "reveal": 1.75, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BeaststalkerTavish_CustomSummon_Sound", 0.6], [0.85, "BeaststalkerTavish_CustomSummon_GunShot_Sound", 0.4], [1.28, "BeaststalkerTavish_CustomSummon_Impact_Sound", 0.4]],
		# CameraShaker2
		"shakers": [[1, 1.567, 0.1, [[0, 1], [1, 0]], 0.075], [1.317, 1.85, 0.1, [[0, 0.82], [0.36, 0.08], [0.44, 0.89], [0.84, 0.03]], 0.075]]},
	# G'huun (BE_287) — Bone Devil: в точке посадки пульсирует кровавый шар, на удар — багровый
	# всплеск, кровавые узоры. Сетки жетона HS и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"ghuun": {"frames": "ghuun", "sounds": "ghuun",
		"card": {"face": "mini", "reveal": 1.94, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BE_287_GhuunTheCataStrophic_CustomSummon_Sound", 0.7], [1.47, "BE_287_GhuunTheCataStrophic_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.1, 2.15, 0.15, [[0, 1], [1, 0]], 0.075], [0.517, 1.1, 0.075, [[0, 1], [1, 0.51]], 0.1]]},
	# Blightfang (RLK_225) — Drider: белая вспышка, ядовито-зелёные споры расползаются вокруг
	# точки посадки. Жетон HS, трещины и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"blightfang": {"frames": "blightfang", "sounds": "blightfang",
		"card": {"face": "mini", "reveal": 1.09, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "RLKFX_BlightFang_Start_Sound", 0.8], [0.617, "RLKFX_BlightFang_Impact_Sound", 0.8]]},
	# Blood Doctor Thal'ena (JAIL_446) — Ghast: тёмно-фиолетовая кровавая дымка сгущается, на
	# удар — тёмный всплеск. Сетки жетона HS и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27. HsFx-89: заливка формы
	# жетона HS жидкостью (Intro_SphereScale: TokenFillBacker/TokenFillLiquid) убрана.
	"blooddoctorthalena": {"frames": "blooddoctorthalena", "sounds": "blooddoctorthalena",
		"card": {"face": "mini", "reveal": 1.94, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "JAILFX_BloodDoctorThalena_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[1.417, 2.3, 0.15, [[0, 1], [1, 0]], 0.0509], [0, 0.983, 0.1, [[0, 0], [1, 1]], 0.0454]]},
	# Argus, the Emerald Star (TTN_862) — Rakshasa: изумрудный вихрь закручивается в
	# кольцо-портал, изумрудное сияние вокруг карты, на весь экран — изумрудная туманность со
	# звёздами (Vignette_Root, HsFx-81). Жетон HS спрятан, весь
	# эффект под картой; выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"argustheemeraldsta": {"frames": "argustheemeraldsta", "sounds": "argustheemeraldsta",
		"suppress_baked_card": [94, 156, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.540,
		"card": {"face": "mini", "reveal": 1.92, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TTNFX_ArgusTheEmeraldStar_CustomSummon_Start_Sound", 0.8], [1.45, "TTNFX_ArgusTheEmeraldStar_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.45, 4.233, 0.1, [[0, 1], [1, 0]], 0.075]]},
	# The Jailer (CORE_MAW_034) — Shadow: тёмная дымка Утробы сгущается в точке посадки, на удар
	# — тёмный всплеск. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание
	# в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27. HsFx-91: свечение формы жетона HS
	# (OnToken/Mesh_Token_Glow*, его включает анимация) убрано.
	"thejailer": {"frames": "thejailer", "sounds": "thejailer",
		"suppress_baked_card": [82, 144, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.660,
		"card": {"face": "mini", "reveal": 1.72, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TheJailer_CustomSummon_sound", 1], [1.25, "TheJailer_CustomSummon_Impact_sound", 1]],
		# CameraShaker2
		"shakers": [[1.783, 3.55, 0.15, [[0, 1], [0.25, 0.8], [0.5, 0.3], [1, 0]], 0.137], [1.333, 1.783, 0.6, [[0, 0], [0.12, 1], [0.44, 0.98], [1, 0.38]], 0.166]]},
	# Garona Halforcen (TIME_875) — Assassin (вернулся NE-50 в Calimshan на 49707): из тени слева — золотой росчерк клинка, вспышка в
	# точке посадки. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"garonahalforcen": {"frames": "garonahalforcen", "sounds": "garonahalforcen",
		"card": {"face": "mini", "reveal": 1.64, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[1.02, "TIMEFX_GaronaHalforcen_CustomSummon_Impact_Sound", 1], [0, "TIMEFX_GaronaHalforcen_CustomSummon_Sound", 0.88]],
		# CameraShaker2
		"shakers": [[0.2, 0.533, 0.3, [[0, 1], [1, 0]], 0.075], [0.55, 0.883, 0.15, [[0, 1], [1, 0]], 0.075], [1.167, 1.35, 0.3, [[0, 1], [1, 0]], 0.075], [1.35, 1.683, 0.3, [[0, 1], [1, 0]], 0.075]]},
	# Overseer Frigidara (LEG_RLK_224) — Basilisk: ледяные молнии бьют в точку посадки, морозная
	# вспышка. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"overseerfrigidara": {"frames": "overseerfrigidara", "sounds": "overseerfrigidara",
		"suppress_baked_card": [71, 133, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.500,
		"card": {"face": "mini", "reveal": 1.54, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "OverseerFrigidara_CustomSummon_Sound", 0.8], [1.07, "OverseerFrigidara_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0, 1.25, 0.08, [[0, 0], [1, 1]], 0.075], [1.25, 2.25, 0.1, [[0, 1], [0.33, 0.79], [1, 0]], 0.075]]},
	# Mastermind Yogg-Saron (BE_009) — Behir: из воды выныривает бирюзово-зелёная масса
	# Йогг-Сарона, всплески и фиолетовые молнии. Сетки жетона HS и виньетки спрятаны, весь
	# эффект под картой; выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"mastermindyoggsaro": {"frames": "mastermindyoggsaro", "sounds": "mastermindyoggsaro",
		"card": {"face": "mini", "reveal": 1.65, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BE_009_MastermindYogg_CustomSummon_Sound", 0.8], [1.18, "BE_009_MastermindYogg_CustomSummon_ImpactSound", 0.8]]},
	# Norgannon (TTN_075) — Homunculus: лучи титанов сходятся сверху в точку посадки, вспышка и
	# кольцо рун. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27. HsFx-93: лучи (Beam_Root) крупнее в 1.5
	# раза от точки посадки (grow) — верхний край лент уходит за экран, без обрыва.
	"norgannon": {"frames": "norgannon", "sounds": "norgannon",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "Norgannon_CustomSummon_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0.133, 2.583, 0.06, [[0, 0.26], [0.09, 0.62], [0.23, 0.3], [0.5, 0.96], [0.64, 0.16], [1, 0]], 0.075]]},
	# Mathias Shaw (CAP_005) — Iron Golem: золотая искра и синий дым, на удар — золотые искры.
	# Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"mathiasshaw": {"frames": "mathiasshaw", "sounds": "mathiasshaw",
		"card": {"face": "mini", "reveal": 1.75, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CAPFX_MathiusShaw_CustomSummon_Sound", 0.85], [1.28, "CAPFX_MathiusShaw_CustomSummon_ImpactSound", 0.85]],
		# CameraShaker2
		"shakers": [[0.667, 1.567, 0.07, [[0, 0.2], [0.25, 0.73], [0.75, 0.29], [1, 0]], 0.075], [1.567, 2.2, 0.07, [[0, 0.26], [0.25, 0.65], [0.4, 0.22], [0.68, 0.02], [1, 0]], 0.129]]},
	# Lo'Gosh, Blood Fighter (TIME_850) — была у Manticore, существо убрано NE-49, анимация свободна: огненный рывок, оранжевая вспышка у точки
	# посадки. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"logoshbloodfighter": {"frames": "logoshbloodfighter", "sounds": "logoshbloodfighter",
		"suppress_baked_card": [36, 98, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.000,
		"card": {"face": "mini", "reveal": 0.95, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BloodFighter_CustomSummon_Cast_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0.483, 0.85, 0.07, [[0, 1], [1, 0]], 0.075]]},
	# Chronogor (TIME_032) — Stone Golem: сине-золотой вихрь времени, вспышка, голубое сияние.
	# Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"chronogor": {"frames": "chronogor", "sounds": "chronogor",
		"card": {"face": "mini", "reveal": 1.09, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIMEFX_Chronogor_CustomSummon_Sound", 0.5], [0.617, "TIMEFX_Chronogor_CustomSummon_Impact_Sound", 0.5]],
		# CameraShaker2
		"shakers": [[0.617, 1.417, 0.2, [[0, 0.4], [0.5, 0]], 0.0708]]},
	# Chillin' Vol'jin (VAC_957) — Avatar of Lolth: фиолетовый дым вуду в точке посадки, на удар
	# — фиолетовая вспышка. Сетки жетона HS и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-84: розовый силуэт жетона HS с «драконом» (Token_Glow) спрятан hideRx.
	"chillinvoljin": {"frames": "chillinvoljin", "sounds": "chillinvoljin",
		"card": {"face": "mini", "reveal": 1.82, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ChillinVoljin_CustomSummon_Cast_Sound", 0.8], [1.35, "ChillinVoljin_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.35, 2.017, 0.2, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# Morchie (END_036) — Converter: голубой вихрь слева приходит в точку посадки, голубое
	# сияние. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"morchie": {"frames": "morchie", "sounds": "morchie",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ENDFX_Morchie_CustomSummon_Sound", 0.7], [1, "ENDFX_Morchie_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1, 1.583, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Remornia, Living Blade (CORE_REV_316) — Warlord: алый клинок вспыхивает крестом над точкой
	# посадки, кровавый всплеск. Жетон HS, трещины и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27. HsFx-94: металлический меч (sword)
	# убран по слову владельца — смотрелся инородно; красный силуэт меча (sword_glow) остался.
	"remornialivingblad": {"frames": "remornialivingblad", "sounds": "remornialivingblad",
		"card": {"face": "mini", "reveal": 1.42, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "RemorniaLivingBlade_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[0.25, 0.95, 0.1, [[0, 0], [1, 1]], 0.075], [0.95, 1.783, 0.1, [[0, 1], [0.99, 0]], 0.075]]},
	# Lady Darkvein (CORE_REV_373) — Artemis Entreri: тёмно-багровая дымка сгущается, на удар —
	# алая вспышка. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"ladydarkvein": {"frames": "ladydarkvein", "sounds": "ladydarkvein",
		"card": {"face": "mini", "reveal": 2.00, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "LadyDarkvein_CustomSummon_sound", 1], [1.53, "LadyDarkvein_CustomSummon_Impact_sound", 1]],
		# CameraShaker2
		"shakers": [[1.533, 2.783, 0.05, [[0, 1], [1, 0]], 0.075]]},
	# Karov the Broken (JAIL_448) — Nihiloor: фиолетовая тьма с щупальцами, на удар — фиолетовый
	# взрыв. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-84/85: белый овал-вспышка по форме жетона HS (Flare_Token_*) и тёмные осколки его
	# стекла (Token_GlassBroken) спрятаны hideRx. HsFx-96/97: щупальца в центре и сверху
	# (PullingTendies, GrabbingTendies) убраны по слову владельца; боковые (TendieSprawl) остались.
	"karovthebroken": {"frames": "karovthebroken", "sounds": "karovthebroken",
		"card": {"face": "mini", "reveal": 2.09, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "JAIL_448_KarovTheBroken_CustomSummon_Sound", 0.7], [1.62, "JAIL_448_KarovTheBroken_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.817, 1.6, 0.05, [[0, 0], [0.27, 0.77], [0.49, 1], [0.7, 0.79], [0.96, 0.01]], 0.25], [1.617, 2.217, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Mug'Zee (JAIL_800): огненный выстрел справа, взрыв и голубые искры. Сетки
	# жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"mugzee": {"frames": "mugzee", "sounds": "mugzee",
		"suppress_baked_card": [53, 115, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.020,
		"card": {"face": "mini", "reveal": 1.24, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "JAILFX_MugZee_CustomSummon_Sound", 0.5], [0.767, "JAILFX_MugZee_CustomSummon_Impact_Sound", 0.5]],
		# CameraShaker2
		"shakers": [[0.667, 1.267, 0.12, [[0, 1], [1, 0]], 0.075], [0, 0.317, 0.08, [[0, 1], [1, 0]], 0.075]]},
	# Sire Denathrius (REV_906t) — Half-Dragon: багровая тень проносится к точке посадки,
	# кровавый всплеск. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание
	# в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-92: свечение формы жетона HS, которое включает анимация, спрятано hideRx.
	"siredenathrius": {"frames": "siredenathrius", "sounds": "siredenathrius",
		"suppress_baked_card": [62, 124, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.000,
		"card": {"face": "mini", "reveal": 1.39, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "SireDenathrius_Infused_CustomSummon_sound", 1]],
		# CameraShaker2
		"shakers": [[0.417, 1.5, 0.04, [[0, 0.19], [0.35, 0.17], [0.62, 0.12], [0.85, 0.02], [1, 0]], 0.01]]},
	# Amitut, Keeper of Amitus (BE_143) — Lamia: огненный вихрь закручивается и взрывается
	# широкой волной пламени, по краям экрана — фиолетовые облака (Vignette_Root, HsFx-81). Сетки
	# жетона HS спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27. HsFx-90: осколки и трещины
	# жетона HS (TokenRoot/Shards: жёлтый овал формы жетона) убраны.
	"amitutkeeperofamit": {"frames": "amitutkeeperofamit", "sounds": "amitutkeeperofamit",
		"card": {"face": "mini", "reveal": 1.87, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BE_143_Amitut_Keeper_CustomSummon_FX_Sound", 0.7], [1.4, "BE_143_Amitut_Keeper_CustomSummon_FX_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.333, 2.2, 0.1, [[0.09, 0.55], [1, 0]], 0.038], [0, 0.133, 0.1, [[0, 0], [1, 1]], 0.038]]},
	# Shudderblock (TOY_501t) — Troll: синий столб неба бьёт сверху в точку посадки, голубое
	# сияние. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-84: тёмное пятно формы жетона HS (Mesh_Minion_Glow) спрятано hideRx.
	"shudderblock": {"frames": "shudderblock", "sounds": "shudderblock",
		"card": {"face": "mini", "reveal": 1.85, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [],
		# CameraShaker2
		"shakers": [[1.383, 1.617, 0.2, [[0, 1], [1, 0]], 0.163], [0.917, 1.217, 0.1, [[0, 0], [0.23, 0.55], [0.34, 1.01], [0.43, 1], [0.53, 0.62], [0.6, 0]], 0.177], [0, 0.333, 0.05, [[0, 0], [0.03, 0.55], [0.12, 1.01], [0.16, 1], [0.37, 0.32], [0.6, 0]], 0.177], [0.367, 0.767, 0.05, [[0, 0], [0.03, 0.55], [0.12, 1.01], [0.16, 1], [0.37, 0.32], [0.6, 0]], 0.177]]},
	# Captain Crowley (CAP_106) — Wyvern: огненный вал слева накатывает на точку посадки, взрыв
	# пламени. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"captaincrowley": {"frames": "captaincrowley", "sounds": "captaincrowley",
		"card": {"face": "mini", "reveal": 1.20, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CAPFX_CaptainCrowley_CustomSummon_Sound", 0.7], [0.733, "CAPFX_CaptainCrowley_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.667, 1.117, 0.07, [[0, 1], [1, 0]], 0.075], [0.167, 0.567, 0.07, [[0, 1], [1, 0]], 0.075]]},
	# Velen, Leader of the Exiled (GDB_131) — Djinni: фиолетовый треугольник света, на удар —
	# огненный треугольник наару. Сетки жетона HS и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"velenleaderoftheex": {"frames": "velenleaderoftheex", "sounds": "velenleaderoftheex",
		"card": {"face": "mini", "reveal": 1.30, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "VelenLeader_CustomSummon_Cast_Sound", 0.6]],
		# CameraShaker2
		"shakers": [[0.833, 2.367, 0.02, [[0, 0.5], [0.13, 1], [0.28, 0.18], [0.99, 0]], 0.075]]},
	# Fyrakk the Blazing (FIR_959) — Erinyes: огненный шар летит сверху слева, на удар — алая
	# вспышка пламени. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание
	# в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"fyrakktheblazing": {"frames": "fyrakktheblazing", "sounds": "fyrakktheblazing",
		"card": {"face": "mini", "reveal": 1.75, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0.0, "FyrakkTheBlazing_CustomSummon_Friendly_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.283, 1.75, 0.6, [[0, 1], [1, 0]], 0.075], [0, 1.283, 0.1, [[0, 0], [1, 1]], 0.075]]},
	# Ursol (EDR_259) — Adult Gold Dragon: жёлтая молния бьёт сверху в точку посадки, золотой взрыв.
	# Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"ursol": {"frames": "ursol", "sounds": "ursol",
		"card": {"face": "mini", "reveal": 2.05, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "EDRFX_Ursol_CustomSummon_Start_Sound", 0.7], [1.58, "EDRFX_Ursol_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.667, 2.133, 0.1, [[0, 1], [1, 0]], 0.075], [0.6, 1.317, 0.1, [[0, 0], [1, 1]], 0.075], [0, 0.467, 0.1, [[0, 1], [1, 0]], 0.075]]},
	# Tyrande (EDR_464) — Scout: синие искры луны кружат в точке посадки, лунная вспышка. Сетки
	# жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"tyrande": {"frames": "tyrande", "sounds": "tyrande",
		"card": {"face": "mini", "reveal": 1.75, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "EDRFX_Tyrande_CustomSummon_Cast_Sound", 0.55], [1.3, "FX_MinionSummonLarge_Drop", 0.6]],
		# CameraShaker2
		"shakers": [[0.2, 1.05, 0.1, [[0, 1], [1, 0]], 0.075], [1.317, 2.233, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Genn, Worgen King (CATA_615t) — Sphinx of Valor: лунный вихрь и следы когтей проносятся к
	# точке посадки, огненный отблеск. Сетки жетона HS и виньетки спрятаны, весь эффект под
	# картой; выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"gennworgenking": {"frames": "gennworgenking", "sounds": "gennworgenking",
		"card": {"face": "mini", "reveal": 1.47, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "CATAFX_GennWorgenKing_CustomSummon_Sound", 0.7], [1.02, "CATAFX_GennWorgenKing_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.983, 1.433, 0.06, [[0, 1], [1, 0]], 0.075]]},
	# Commander Beatrix (JAIL_397) — Warrior Veteran: огненный взрыв в точке посадки, клубы
	# оранжевого дыма. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание
	# в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"commanderbeatrix": {"frames": "commanderbeatrix", "sounds": "commanderbeatrix",
		"card": {"face": "mini", "reveal": 1.14, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "HighCommanderBeatrix_CustomSummon_Sound", 0.7], [0.717, "HighCommanderBeatrix_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.667, 1.267, 0.12, [[0, 1], [1, 0]], 0.075], [0, 0.317, 0.08, [[0, 1], [1, 0]], 0.075]]},
	# Eternus (TIME_435) — Faerie Dragon Youth: синий вихрь времени, на удар — золотая вспышка.
	# Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"eternus": {"frames": "eternus", "sounds": "eternus",
		"card": {"face": "mini", "reveal": 1.49, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIME_435_Eternus_CustomSummon_Cast_Sound", 0.6]],
		# CameraShaker2
		"shakers": [[1.017, 1.9, 0.04, [[0, 1], [1, 0]], 0.075]]},
	# Soulburner Varia (YOG_520) — была у Faerie Pathlighter, существо убрано NE-45, анимация свободна: фиолетовое кольцо душ, на удар —
	# фиолетовая вспышка. Сетки жетона HS и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"soulburnervaria": {"frames": "soulburnervaria", "sounds": "soulburnervaria",
		"suppress_baked_card": [95, 157, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.750,
		"card": {"face": "mini", "reveal": 1.94, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "SoulburnerVaria_CustomSummon_Cast_Sound", 0.8], [1.47, "SoulburnerVaria_CustomSummon_Impact_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[0, 0.65, 0.05, [[0, 0], [1, 1]], 0.075], [0.65, 2.2, 0.07, [[0, 0.26], [0.25, 0.97], [0.4, 0.22], [0.68, 0.02], [1, 0]], 0.075]]},
	# Glugg the Gulper (TSC_639) — была у High Fae Noble, существо убрано NE-45, анимация свободна: к точке посадки летит розовая сфера, на удар
	# — вспышка. Жетон HS, трещины и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-92: свечение формы жетона HS, которое включает анимация, спрятано hideRx.
	"gluggthegulper": {"frames": "gluggthegulper", "sounds": "gluggthegulper",
		"card": {"face": "mini", "reveal": 1.99, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "GluggtheGulper_CustomSummon_Sound", 1], [1.52, "GluggtheGulper_CustomSummon_TokenSpawn_Sound", 1]]},
	# Farseer Wo (TIME_013) — Rath Modar, назначение владельца 2026-11-23.
	# Голубой поток раскрывается в рунический портал. TokenRoot с жетоном, рамкой и
	# его свечением скрыт каждый кадр, сетки дополнительно выключены hideMeshRx.
	# Контур появления запечён под миниатюру Rath Modar, весь эффект под картой.
	"farseerwo": {"frames": "farseerwo", "sounds": "farseerwo",
		"card": {"face": "mini", "reveal": 1.89, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIME_FarseerWo_CustomSummon_Sound", 0.9], [1.42, "TIME_FarseerWo_CustomSummon_Impact_Sound", 0.9]]},
	# Farseer Nobundo (GDB_447) — Silverquill Apprentice (вернулся NE-49 в Waterdeep на 49220): голубое кольцо, на удар — вспышка
	# света. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"farseernobundo": {"frames": "farseernobundo", "sounds": "farseernobundo",
		"card": {"face": "mini", "reveal": 1.65, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "FarsserNobundo_CustomSummon_Sound", 0.8]],
		# CameraShaker2
		"shakers": [[1.183, 1.85, 0.1, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# Nablya, the Watcher (TLC_624) — Witchkite: красно-оранжевая сфера, на удар — алая вспышка.
	# Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"nablyathewatcher": {"frames": "nablyathewatcher", "sounds": "nablyathewatcher",
		"card": {"face": "mini", "reveal": 1.45, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TLCFX_NablyatheWatcher_CustomSummon_Sound", 0.4], [0.983, "TLCFX_NablyatheWatcher_CustomSummon_Impact_Sound", 0.3]],
		# CameraShaker2
		"shakers": [[0.967, 2.767, 0.1, [[0, 0.61], [1, 0]], 0.075]]},
	# The 8 Hands From Beyond (GDB_477) — Eye Monger: багровый глаз бездны, на удар — алая
	# сфера. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"the8handsfrombeyon": {"frames": "the8handsfrombeyon", "sounds": "the8handsfrombeyon",
		"card": {"face": "mini", "reveal": 1.72, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "8HandsFromBeyond_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[0, 1.25, 0.1, [[0.11, 1], [0.36, 0.47], [0.74, 0.27], [1, 0]], 0.075], [1.25, 2.183, 0.3, [[0, 0], [0.13, 0.09], [0.2, 0.27], [0.26, 0.69], [0.34, 1], [0.72, 0.23], [0.86, 0.05], [1, 0]], 0.177]]},
	# The Exodar (GDB_120) — Froghemoth Elder: синий поток, белая звезда и фиолетовая вспышка —
	# корабль наару (карта стоит 10); экран открывается в гиперпространство (Vignette_Root: космос,
	# полосы света, червоточина — HsFx-81). Блик в форме жетона (Mesh_hyperspeedGlow) и звезда удара
	# (Impact_FX/HitFlash*, владелец: «нелепо») спрятаны, весь эффект под
	# картой; выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"theexodar": {"frames": "theexodar", "sounds": "theexodar",
		"card": {"face": "mini", "reveal": 1.60, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TheExodar_CustomReveal_Sound", 0.7], [1.13, "TheExodar_CustomSummon_ImpacT_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.1, 1.967, 0.1, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# The Eternal Hold (TIME_446) — Githzerai Zerth: золотой вихрь закручивается и вспыхивает.
	# Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"theeternalhold": {"frames": "theeternalhold", "sounds": "theeternalhold",
		"suppress_baked_card": [75, 137, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.380,
		"card": {"face": "mini", "reveal": 1.60, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [],
		# CameraShaker2
		"shakers": [[1.133, 1.9, 0.03, [[0, 1], [1, 0]], 0.075]]},
	# Sargeras, the Destroyer (TTN_960) — Greater Star Spawn Emissary: зелёная скверна и
	# фиолетовая тьма закручиваются в точке посадки, на удар — взрыв скверны, по краям экрана —
	# кольцо зелёной скверны (Mesh_ShredVignette, HsFx-81). Сетки жетона HS
	# спрятаны, весь эффект под картой; выжигание в цвет эффекта. Владелец выбрал в
	# HsBrowser 2026-10-27.
	"sargerasthedestroy": {"frames": "sargerasthedestroy", "sounds": "sargerasthedestroy",
		# The lower track contains the previous miniature’s lettering during these frames.
		"suppress_baked_card": [94, 156, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.280,
		"card": {"face": "mini", "reveal": 1.92, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "SargerasTheDestroyer_CustomSummon_Sound", 0.55], [1.48, "SargerasTheDestroyer_CustomSummon_Impact_Sound", 0.55]],
		# CameraShaker2
		"shakers": [[0, 0.083, 0.05, [[0, 1], [1, 1]], 0.075], [0.233, 0.317, 0.05, [[0, 1], [1, 1]], 0.075], [0.583, 0.75, 0.1, [[0, 1], [1, 1]], 0.075], [1.45, 1.783, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Overlord Drakuru (RLK_913) — Groundling Stalker: фиолетовая тьма накрывает поле, на удар —
	# фиолетовое кольцо. Сетки жетона HS и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"overlorddrakuru": {"frames": "overlorddrakuru", "sounds": "overlorddrakuru",
		"suppress_baked_card": [101, 163, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.600,
		"card": {"face": "mini", "reveal": 2.04, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [],
		# CameraShaker2
		"shakers": [[1.567, 2.817, 0.5, [[0, 0.4], [1, 0]], 0.129]]},
	# Baroness Vashj (REV_788) — Chwinga: бирюзовая водяная воронка кольцом вокруг точки
	# посадки. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"baronessvashj": {"frames": "baronessvashj", "sounds": "baronessvashj",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [],
		# CameraShaker2
		"shakers": [[0.233, 1.2, 0.05, [[0, 0.16], [1, 1]], 0.075], [1.2, 1.967, 0.083, [[0, 1], [1, 0]], 0.075]]},
	# Krog, Crater King (TLC_480) — Galeb Duhr: песчаная волна снизу, на удар — золотое солнце
	# взрыва, пыль. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"krogcraterking": {"frames": "krogcraterking", "sounds": "krogcraterking",
		"card": {"face": "mini", "reveal": 1.75, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "KrogCraterKing_CustomSummon_Sound", 0.7], [1.28, "KrogCraterKing_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0.5, 0.85, 0.3, [[0, 1], [1, 0]], 0.075], [0, 0.467, 0.07, [[0, 1], [1, 0]], 0.075], [1.333, 1.8, 0.6, [[0, 1], [1, 0]], 0.075]]},
	# Chronikar (END_006) — Knight of Eldraine: сине-золотая лента времени прилетает справа, на
	# удар — вспышка. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"chronikar": {"frames": "chronikar", "sounds": "chronikar",
		"suppress_baked_card": [78, 140, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.100,
		"card": {"face": "mini", "reveal": 1.65, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ENDFX_Chronikar_CustomSummon_Sound", 0.7], [1.18, "ENDFX_Chronikar_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0, 1.15, 0.05, [[0.18, 0.13], [0.53, 1], [0.89, 0.14], [0.99, 0]], 0.075], [1.15, 1.733, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# Chrono-Lord Epoch (TIME_714) — Lizardfolk Sovereign: огненная сфера времени разгорается и
	# взрывается. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"chronolordepoch": {"frames": "chronolordepoch", "sounds": "chronolordepoch",
		"suppress_baked_card": [92, 154, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.080,
		"card": {"face": "mini", "reveal": 1.89, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIMEFX_ChronoLordEpoch_CustomSummon_Sound", 0.7], [1.42, "TIMEFX_ChronoLordEpoch_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.317, 1.983, 0.1, [[0, 0], [0.04, 0.75], [0.5, 0]], 0.0219]]},
	# Timethief Rafaam (TIME_005) — Sarrukh Tyrant: огненное кольцо-портал с розовым светом, на
	# удар — вспышка. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"timethiefrafaam": {"frames": "timethiefrafaam", "sounds": "timethiefrafaam",
		"card": {"face": "mini", "reveal": 1.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "TIMEFX_TimetheifRafaam_CustomSummon_Sound", 0.7], [1.5, "TIMEFX_TimetheifRafaam_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[1.5, 2.483, 0.3, [[0, 1], [1, 0]], 0.0247], [0, 0.883, 0.2, [[0, 1], [1, 0]], 0.075]]},
	# The Unknowable One (BE_725) — Troglodyte: огненный знак бездны, на удар — оранжевый взрыв.
	# Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"theunknowableone": {"frames": "theunknowableone", "sounds": "theunknowableone",
		"card": {"face": "mini", "reveal": 1.79, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "BEFX_UnknowableOne_CustomSummon_Sound", 0.7], [1.32, "BEFX_UnknowableOne_CustomSummon_Impact_Sound", 0.7]],
		# CameraShaker2
		"shakers": [[0, 3.4, 0.1, [[0, 0], [0.2, 0.23], [0.27, 0.23], [0.36, 0.99], [0.5, 0.23], [1, 0]], 0.075]]},
	# Staff of Trickery (JAIL_875) — Nar'l Xibrindas: зелёная вспышка обмана, ядовитые искры.
	# Жетон HS, трещины и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта.
	# Владелец выбрал в HsBrowser 2026-10-27.
	"staffoftrickery": {"frames": "staffoftrickery", "sounds": "staffoftrickery",
		"card": {"face": "mini", "reveal": 0.97, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "StaffofTrickery_CustomSummon_Sound", 0.7]]},
	# Neeru Fireblade (LETL_823H) — Fire Giant: огненный шар разгорается в точке посадки, на
	# удар — пламя гаснет фиолетовым. Сетки жетона HS и виньетки спрятаны, весь эффект под
	# картой; выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"neerufireblade": {"frames": "neerufireblade", "sounds": "neerufireblade",
		"card": {"face": "mini", "reveal": 1.57, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": []},
	# Bearon Gla'shear (AV_257) — Hill Giant: белая звёздная вспышка с голубым светом. Сетки жетона HS
	# и виньетки спрятаны, весь эффект под картой; выжигание в цвет эффекта. Владелец
	# выбрал в HsBrowser 2026-10-27.
	"bearonglashear": {"frames": "bearonglashear", "sounds": "bearonglashear",
		"card": {"face": "mini", "reveal": 1.32, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0.0, "BearonGla_shear_CustomSummon_Sound", 0.5], [0.633, "BearonGla_shear_CustomSummon_Impact_Sound", 0.5]]},
	# Ras Frostwhisper (SCH_273) — Remorhaz: голубая морозная лента прилетает сверху слева,
	# ледяное сияние. Жетон HS, трещины и виньетки спрятаны, весь эффект под картой; выжигание в
	# цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"rasfrostwhisper": {"frames": "rasfrostwhisper", "sounds": "rasfrostwhisper",
		"card": {"face": "mini", "reveal": 1.30, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": []},
	# Thaddius, Monstrosity (NX2_033) — Storm Giant: молния через поле, белая вспышка, затем
	# огненное кольцо. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание
	# в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"thaddiusmonstrosit": {"frames": "thaddiusmonstrosit", "sounds": "thaddiusmonstrosit",
		"card": {"face": "mini", "reveal": 1.87, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [[0, "ThaddiusFleshTitan_CustomSummon_Sound", 1]],
		# CameraShaker2
		"shakers": [[0, 2.683, 0.08, [[0, 0], [0.17, 0.98], [0.29, 0.31], [0.47, 0.02], [0.48, 1.4], [0.54, 1.36], [0.69, 0.27], [1, 0]], 0.075]]},
	# Arisen Onyxia (CATA_155) — Purple Worm: фиолетовые столбы пламени падают сверху,
	# фиолетовая сфера. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание
	# в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	# HsFx-84: лиловый овал жетона HS (FX_Glow_Minion), висевший после эффекта, спрятан hideRx.
	"arisenonyxia": {"frames": "arisenonyxia", "sounds": "arisenonyxia",
		"card": {"face": "mini", "reveal": 1.87, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": []},
	# Maruut Stonebinder (DEEP_037) — Tarrasque: каменные шипы и песок вырастают в точке
	# посадки. Сетки жетона HS и виньетки спрятаны, весь эффект под картой; выжигание в цвет
	# эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"maruutstonebinder": {"frames": "maruutstonebinder", "sounds": "maruutstonebinder",
		"card": {"face": "mini", "reveal": 1.67, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": [],
		# CameraShaker2
		"shakers": [[0.05, 0.317, 0.2, [[0, 0], [0.07, 0.64], [0.21, 1.64], [0.39, 0.96], [0.65, 0.6], [1, 0]], 0.195], [0.833, 1.367, 0.1, [[0, 0], [0.71, 0.64], [1, 1]], 0.189], [1.367, 1.633, 0.1, [[0, 0.5], [0.05, 1.31], [0.15, 1.64], [0.27, 1.45], [0.6, 0.67], [1, 0.35]], 0.217], [1.633, 2.317, 0.01, [[0, 1], [0.26, 0.41], [1, 0]], 0.061]]},
	# Archwitch Willow (CORE_SCH_181) — Inquisitor of the Mind Fire: зелёно-фиолетовые вихри
	# кружат, на удар — вспышка. Жетон HS, трещины и виньетки спрятаны, весь эффект под картой;
	# выжигание в цвет эффекта. Владелец выбрал в HsBrowser 2026-10-27.
	"archwitchwillow": {"frames": "archwitchwillow", "sounds": "archwitchwillow",
		"suppress_baked_card": [73, 135, Vector4(231, 161, 260, 177)],
		"burn_hue": 0.740,
		"card": {"face": "mini", "reveal": 1.57, "sweep": 0.6, "hold": 1.0, "out": 0.35, "center": Vector2(490, 365)},
		# Sound Timeline (громкость — AudioSource)
		"cues": []},
}
## Дымка розыгрыша (YoggFogg — эффект розыгрыша карты в HS, m_PlayEffectDef): кадры
## запечены с появлением (Intro), долгим средним куском и уходом (End с секунды end).
## Средний кусок [loop[0], loop[1]] повторяется по кругу со сменой через fade секунд;
## уход — переход за end_fade в кадры с end. sound — петля [файл, появление, громкость,
## затухание], end_sound — звук ухода [файл, громкость].
const FOGS := {
	"worldbreaker_fog": {"sounds": "worldbreaker", "loop": [1.5, 4.5], "fade": 0.6, "end": 6.0, "end_fade": 0.3,
		"sound": ["CATA_190h_YoggFogg_Loop", 0.5, 0.8, 1.5], "end_sound": ["CATA_190h_YoggFogg_End", 0.3]},
}

## Для снимков: шаг времени за кадр (0 — настоящее время).
static var fixed_dt := 0.0

var board_area: Control
var _queue: Array[Dictionary] = []
## Розыгрыш (основной эффект): карта, сценарий, его кадры.
var _item: Dictionary = {}
var _script: Dictionary = {}
var _main: _Clip
var _released := false
## Эффекты действий: идут или ждут своей очереди.
var _actions: Array[_Clip] = []
## Часы HsPlay и время, раньше которого не начинается следующее действие.
var _clock := 0.0
var _action_free_at := 0.0
## Просмотр в режиме бога (GodPanel): часы стоят, step_frames двигает розыгрыш по кадрам.
var paused := false
var _steps := 0
## Дымка.
var _fog: _Fog
var _fog_end_at := -1.0
var _fog_snd := AudioStreamPlayer.new()

var _fog_box := Control.new()
var _under_box := Control.new()
var _card := _CardLayer.new()
var _over_box := Control.new()


static func has(cid: String) -> bool:
	return RECIPES.has(cid)


## Есть ли у карты cid эффект для события kind (supplant, return_spy, vp_site).
static func has_action(cid: String, kind: String) -> bool:
	return has(cid) and (SCRIPTS[RECIPES[cid]].get("actions", {}) as Dictionary).has(kind)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Control in [_fog_box, _under_box, _card, _over_box]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(c)
	_fog_snd.bus = Sfx.BUS
	add_child(_fog_snd)
	set_process(false)


## Разыграть карту cid: face — её лицо, quiet — чужая (тише); preview — только
## посмотреть (меню CARD ANIMATIONS): действий не будет, дымка уходит после эффекта.
## take_face принимает прямоугольник лица перед применением ответа сервера.
func play(cid: String, face: Texture2D, quiet: bool = false, preview: bool = false,
		take_face: Callable = Callable()) -> void:
	if not has(cid):
		return
	_queue.append({"cid": cid, "face": face, "quiet": quiet, "preview": preview, "take_face": take_face})
	if _item.is_empty():
		_next()


## Эффект действия карты cid (событие kind) с целью в точке at (глобальные координаты):
## действия идут по очереди, каждое начинается, когда прежнее дошло до своего удара.
func action(cid: String, kind: String, at: Vector2, quiet: bool = false) -> void:
	if not has_action(cid, kind):
		return
	var spec: Dictionary = SCRIPTS[RECIPES[cid]]["actions"][kind]
	var target := _design(at)
	var off := target - Vector2(spec["anchor"])
	if String(spec["follow"]) == "y":
		off.x = 0.0
	var c := _Clip.new(self, String(spec["frames"]), String(SCRIPTS[RECIPES[cid]]["sounds"]), quiet, false)
	c.offset = off
	c.cues = spec.get("cues", [])
	c.set_shakers(spec.get("shakers", []))
	c.delay = maxf(0.0, _action_free_at - _clock)
	_action_free_at = _clock + c.delay + float(spec["lead"])
	_actions.append(c)
	_wake()


## Дымка розыгрыша карты cid: появляется через delay секунд (если её ещё нет).
func fog_on(cid: String, delay: float = 0.0, quiet: bool = false) -> void:
	if not has(cid) or not SCRIPTS[RECIPES[cid]].has("fog"):
		return
	_fog_end_at = -1.0
	if _fog != null and not _fog.ending:
		return
	if _fog != null:
		_fog.free_layers()
	var f: Array = SCRIPTS[RECIPES[cid]]["fog"]
	_fog = _Fog.new(self, String(f[0]), quiet)
	_fog.delay = delay
	_wake()


## Карта отыграла действия: дымка уходит, когда закончится очередь действий.
func fog_off() -> void:
	if _fog == null or _fog.ending:
		return
	_fog_end_at = maxf(_clock, _action_free_at) + 0.6


## Идёт ли розыгрыш, который ещё держит действия карты.
func is_busy() -> bool:
	return not _queue.is_empty() or (not _item.is_empty() and not _released)


## Готов ли розыгрыш (для снимков и превью).
func is_ready() -> bool:
	return not _item.is_empty()


func set_paused(on: bool) -> void:
	paused = on
	_steps = 0


## Пауза и шаг розыгрыша на n кадров (n < 0 — назад, без звуков).
func step_frames(n: int) -> void:
	paused = true
	if _main != null:
		_steps += n


## [кадр, всего кадров] идущего розыгрыша; [-1, 0] — розыгрыша нет.
func frame_info() -> Vector2i:
	if _main == null:
		return Vector2i(-1, 0)
	return Vector2i(_main.frames.index(_main.t), _main.frames.count)


func _wake() -> void:
	set_process(true)


## Точка из глобальных координат в координаты расчётного экрана 960x540.
func _design(at: Vector2) -> Vector2:
	return (get_global_transform().affine_inverse() * at) * DESIGN / size


func _next() -> void:
	if _main != null:
		_main.free_layers()
	_main = null
	_item = {}
	_card.show_card(null, Rect2(), 0.0, 1.0)
	if _queue.is_empty():
		return
	_item = _queue.pop_front()
	_script = SCRIPTS[RECIPES[_item["cid"]]]
	_main = _Clip.new(self, String(_script["frames"]), String(_script["sounds"]), bool(_item["quiet"]), true)
	_main.cues = _script["cues"]
	_main.set_shakers(_script.get("shakers", []))
	if _script.has("suppress_baked_card"):
		_main.suppress_baked_card = _script["suppress_baked_card"]
	_released = false
	var f: Array = _script.get("fog", [])
	if not f.is_empty():
		fog_on(_item["cid"], float(f[1]), bool(_item["quiet"]))
	_wake()


func _process(delta: float) -> void:
	var dt := fixed_dt if fixed_dt > 0.0 else delta
	if paused:
		# На паузе время стоит; шаг ставит середину нужного кадра (последний кадр
		# держится, пока пауза не снята).
		dt = 0.0
		if _main != null and _steps != 0 and _main._warm == 0:
			var i := clampi(_main.frames.index(_main.t) + _steps, 0, _main.frames.count - 1)
			var target := (i + 0.5) / _main.frames.fps
			_steps = 0
			if target >= _main.t:
				dt = target - _main.t
			else:
				_main.seek(target)
	_clock += dt
	if _main != null:
		_main.step(dt)
		_render_card()
		var cs: Dictionary = _script["card"]
		if not _released and _main.t >= float(cs["reveal"]) + float(cs["sweep"]) + float(cs["hold"]) + float(cs["out"]):
			_release()
		if _main.finished():
			# Клип короче появления карты (Council Member: 205 кадров = 3.417 с, карта
			# уходит к 3.42 с): без этого released не приходил, ответы сервера копились
			# в очереди экрана навсегда — партия висела до перезахода (Fix-1104a).
			if not _released:
				_release()
			if bool(_item.get("preview", false)):
				fog_off()
			_next()
	for c in _actions.duplicate():
		c.step(dt)
		if c.finished():
			c.free_layers()
			_actions.erase(c)
	if _fog != null:
		if _fog_end_at >= 0.0 and _clock >= _fog_end_at and not _fog.ending:
			_fog.end()
			_fog_end_at = -1.0
		_fog.step(dt)
		if _fog.finished():
			_fog.free_layers()
			_fog = null
	_set_camera(_camera())
	if _main == null and _actions.is_empty() and _fog == null:
		set_process(false)


## Кадр розыгрыша в момент t (секунды от начала), без звуков — для снимков.
func debug_seek(t: float) -> void:
	if _main != null:
		_main.seek(t)
		_render_card()


## Сдвиг камеры от тряски всех идущих эффектов (дымка не трясётся).
func _camera() -> Vector2:
	var off := Vector2.ZERO
	if _main != null:
		off += _main.shake_offset()
	for c in _actions:
		off += c.shake_offset()
	return off * PX_PER_UNIT * size.y / DESIGN.y


func _set_camera(off: Vector2) -> void:
	off = off.round()
	for c: Control in [_under_box, _card, _over_box]:
		c.position = off
	camera_offset.emit(off)


func _release() -> void:
	_released = true
	var take_face: Callable = _item["take_face"]
	if take_face.is_valid():
		var final_rect := _card.get_global_transform() * _card_rect()
		_card.show_card(null, Rect2(), 0.0, 1.0)
		take_face.call(final_rect)
	released.emit()


## Карта проявляется снизу вверх. В партии её подхватывает полёт из точки эффекта.
func _render_card() -> void:
	var take_face: Callable = _item["take_face"]
	if _released and take_face.is_valid():
		return
	var cs: Dictionary = _script["card"]
	var t0 := float(cs["reveal"])
	var burn := _main.baked_card_suppression() * smoothstep(t0 - 0.25, t0 - 0.035, _main.t)
	var tint := Color.from_hsv(float(_script.get("burn_hue", 0.0)), 0.82, 1.0)
	if _main.t < t0:
		_card.show_card(_item["face"], _card_rect(), 0.0, 0.0, burn, tint, _main.t)
		return
	var shown := clampf((_main.t - t0) / float(cs["sweep"]), 0.0, 1.0)
	var out_at := t0 + float(cs["sweep"]) + float(cs["hold"])
	var a := 1.0 if take_face.is_valid() else 1.0 - clampf((_main.t - out_at) / float(cs["out"]), 0.0, 1.0)
	_card.show_card(_item["face"], _card_rect(), a, shown, burn, tint, _main.t)


## Лицо карты для розыгрыша cid: полноформатное или миниатюра — как в сценарии (под него
## запечён горящий контур появления).
static func face_of(cid: String, art: String = "") -> Texture2D:
	var cs: Dictionary = SCRIPTS[RECIPES[cid]]["card"]
	return CardView.mini_texture(cid, art) if String(cs.get("face", "full")) == "mini" else CardView.pixel_texture(cid, art)


## Где карта на экране: в своём размере, центр сценария (960x540) -> размер HsPlay.
func _card_rect() -> Rect2:
	var k := size / DESIGN
	var face: Texture2D = _item["face"]
	var s := (face.get_size() if face != null else CardView.PIXEL_SIZE) * k
	var c := Vector2(_script["card"]["center"]) * k
	return Rect2((c - s * 0.5).round(), s.round())


## Точки тряски, как ShakerHelper.Initialize в Hearthstone: 30 направлений, каждое
## следующее повёрнуто на 100..260 градусов от прежнего (камеру бросает туда-обратно),
## точка — на эллипсе амплитуды.
static func _shake_path(amount: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a := randf_range(0.0, 6.283)
	for i in 30:
		if i > 0:
			a = randf_range(a + 1.745, a + 4.538)
		pts.append(Vector2(cos(a), sin(a)) * amount)
	return pts


## Кривая силы HS [[доля, сила], ...]: гладкая (кубическая Эрмита с наклонами,
## не дающими выбросов, как «auto» у Unity).
static func _curve(keys: Array, u: float) -> float:
	if u <= float(keys[0][0]):
		return float(keys[0][1])
	for j in range(1, keys.size()):
		var x0 := float(keys[j - 1][0])
		var x1 := float(keys[j][0])
		if u > x1:
			continue
		var y0 := float(keys[j - 1][1])
		var y1 := float(keys[j][1])
		var h := x1 - x0
		var m0 := _slope(keys, j - 1)
		var m1 := _slope(keys, j)
		var v := (u - x0) / h
		var v2 := v * v
		var v3 := v2 * v
		return (2 * v3 - 3 * v2 + 1) * y0 + (v3 - 2 * v2 + v) * h * m0 + (-2 * v3 + 3 * v2) * y1 + (v3 - v2) * h * m1
	return float(keys[-1][1])


static func _slope(keys: Array, j: int) -> float:
	if j == 0 or j == keys.size() - 1:
		return 0.0
	var d0 := (float(keys[j][1]) - float(keys[j - 1][1])) / (float(keys[j][0]) - float(keys[j - 1][0]))
	var d1 := (float(keys[j + 1][1]) - float(keys[j][1])) / (float(keys[j + 1][0]) - float(keys[j][0]))
	if d0 * d1 <= 0.0:
		return 0.0
	return 2.0 / (1.0 / d0 + 1.0 / d1)


## Набор запечённых кадров: meta, подгрузка в фоне, кадр по времени.
class _Frames:
	var dir: String
	var fps := 60.0
	var count := 0
	var under := {}
	var _cache := {}

	func _init(name: String) -> void:
		dir = BAKED + name + "/"
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "meta.json"))
		fps = float(meta["fps"])
		count = int(meta["frames"])
		for i in meta.get("under", []):
			under[int(i)] = true

	func length() -> float:
		return count / fps

	func index(t: float) -> int:
		return clampi(floori(t * fps), 0, count - 1)

	func path(track: String, i: int) -> String:
		return dir + "%s%03d.png" % [track, i]

	func request(track: String, i: int) -> void:
		if i < 0 or i >= count or (track == "u" and not under.has(i)):
			return
		var key := track + str(i)
		if _cache.has(key):
			return
		_cache[key] = null
		ResourceLoader.load_threaded_request(path(track, i), "Texture2D")

	func ready(i: int) -> bool:
		return ResourceLoader.load_threaded_get_status(path("f", i)) == ResourceLoader.THREAD_LOAD_LOADED

	func texture(track: String, i: int) -> Texture2D:
		if track == "u" and not under.has(i):
			return null
		var key := track + str(i)
		if _cache.has(key):
			var t: Texture2D = _cache[key]
			if t == null:
				t = ResourceLoader.load_threaded_get(path(track, i))
				_cache[key] = t
			return t
		var tex := load(path(track, i)) as Texture2D
		_cache[key] = tex
		return tex

	## Держать подгруженными кадры starts[j]..starts[j]+AHEAD (и подгрузить их в фоне),
	## остальные забыть.
	func keep(starts: Array) -> void:
		var need := {}
		for s: int in starts:
			for k in range(maxi(s, 0), mini(s + AHEAD, count)):
				need[k] = true
				request("f", k)
				request("u", k)
		for key: String in _cache.keys():
			if not need.has(int(key.substr(1))):
				_cache.erase(key)


## Один идущий эффект: кадры (над картой и под ней), сдвиг на экране, звуки, тряска.
class _Clip:
	var host: HsPlay
	var frames: _Frames
	var sounds: String
	var quiet := false
	var t := 0.0
	var delay := 0.0
	var offset := Vector2.ZERO
	var cues: Array = []
	var shakers: Array = []
	var shake_points: Array = []
	var over := _FrameLayer.new()
	var under_layer := _FrameLayer.new()
	var suppress_baked_card: Array = []
	var _cue_t := -1.0
	var _warm := WARM
	var _warm_asked := 0
	var _shown := -1

	func _init(h: HsPlay, name: String, sound_dir: String, q: bool, with_under: bool) -> void:
		host = h
		frames = _Frames.new(name)
		sounds = sound_dir
		quiet = q
		_warm = mini(WARM, frames.count)
		host._over_box.add_child(over)
		if with_under or not frames.under.is_empty():
			host._under_box.add_child(under_layer)

	func set_shakers(list: Array) -> void:
		shakers = list
		shake_points = []
		for sh: Array in list:
			shake_points.append(HsPlay._shake_path(float(sh[2])))

	func finished() -> bool:
		return _warm == 0 and delay <= 0.0 and t >= frames.length()

	func free_layers() -> void:
		over.queue_free()
		under_layer.queue_free()

	func step(dt: float) -> void:
		if delay > 0.0:
			delay -= dt
			_preload()
			return
		if not _preload():
			return
		t += dt
		_cues()
		_show()

	func seek(time: float) -> void:
		t = time
		_warm = 0
		_show()

	## Первые кадры распаковываются (по два за кадр игры: готовые уходят в видеокарту
	## понемногу); часы эффекта стоят, пока они не готовы.
	func _preload() -> bool:
		if _warm == 0:
			return true
		for k in range(_warm_asked, mini(_warm_asked + 2, _warm)):
			frames.request("f", k)
			frames.request("u", k)
		_warm_asked = mini(_warm_asked + 2, _warm)
		for k in _warm:
			if k >= _warm_asked or not frames.ready(k):
				return false
		_warm = 0
		return delay <= 0.0

	func baked_card_suppression() -> float:
		if suppress_baked_card.is_empty():
			return 0.0
		var i := frames.index(t)
		return smoothstep(float(suppress_baked_card[0]) - 4.0, float(suppress_baked_card[0]), i) \
			* (1.0 - smoothstep(float(suppress_baked_card[1]) - 5.0, float(suppress_baked_card[1]), i))

	func _show() -> void:
		var i := frames.index(t)
		if not suppress_baked_card.is_empty():
			under_layer.set_suppressed_area(suppress_baked_card[2], baked_card_suppression())
		var k := host.size / DESIGN
		for l: _FrameLayer in [over, under_layer]:
			l.position = (offset * k).round()
			l.size = host.size
		if i != _shown:
			_shown = i
			over.show_frame(frames.texture("f", i))
			under_layer.show_frame(frames.texture("u", i))
			frames.keep([i])

	func _cues() -> void:
		for c: Array in cues:
			if _cue_t < float(c[0]) and t >= float(c[0]):
				var vol := float(c[2]) if c.size() > 2 else 1.0
				var pitch := float(c[3]) if c.size() > 3 else 1.0
				Sfx.play_file(SOUNDS + sounds + "/" + String(c[1]) + ".wav", quiet, linear_to_db(vol), pitch)
		_cue_t = t

	## Сдвиг камеры в момент t, как ShakerHelper.UpdateTarget: доля клипа -> номер точки
	## (каждые interval секунд — следующая), переход между точками с двойным косинусным
	## сглаживанием, умножение на кривую силы. В мире HS вверх экрана — +z, сдвиг камеры
	## вверх двигает картинку вниз. В единицах мира HS.
	func shake_offset() -> Vector2:
		var off := Vector2.ZERO
		if delay > 0.0 or _warm > 0:
			return off
		for n in shakers.size():
			var sh: Array = shakers[n]
			var t0 := float(sh[0])
			var t1 := float(sh[1])
			if t < t0 or t >= t1:
				continue
			var u := (t - t0) / (t1 - t0)
			var s := u * (t1 - t0) / float(sh[4])
			var i := floori(s)
			var w := 1.0 - (0.5 + 0.5 * cos((s - i) * PI))
			w = 1.0 - (0.5 + 0.5 * cos(w * PI))
			var pts: PackedVector2Array = shake_points[n]
			var p := pts[i % pts.size()].lerp(pts[(i + 1) % pts.size()], w) * HsPlay._curve(sh[3], u)
			off += Vector2(-p.x, p.y)
		return off


## Дымка: появление, средний кусок по кругу (смена через fade), уход по запросу; две
## дорожки кадров для плавных переходов. Не трясётся.
class _Fog:
	var host: HsPlay
	var frames: _Frames
	var spec: Dictionary
	var quiet := false
	var t := 0.0
	var delay := 0.0
	var ending := false
	var _end_t := 0.0
	var _end_phase := 0.0
	var _a := _FrameLayer.new()
	var _b := _FrameLayer.new()
	var _warm := WARM
	var _warm_asked := 0
	var _started := false

	func _init(h: HsPlay, name: String, q: bool) -> void:
		host = h
		frames = _Frames.new(name)
		spec = FOGS[name]
		quiet = q
		_warm = mini(WARM, frames.count)
		host._fog_box.add_child(_b)
		host._fog_box.add_child(_a)

	func free_layers() -> void:
		_a.queue_free()
		_b.queue_free()
		host._fog_snd.stop()

	var _dead := false

	func finished() -> bool:
		return _dead or (ending and float(spec["end"]) + (t - _end_t) >= frames.length())

	func end() -> void:
		if not _started:
			# дымка ещё не появилась — просто не показываем её
			ending = true
			_dead = true
			return
		ending = true
		_end_t = t
		_end_phase = _phase(t)
		var snd: Array = spec["end_sound"]
		Sfx.play_file(SOUNDS + String(spec["sounds"]) + "/" + String(snd[0]) + ".wav", quiet, linear_to_db(float(snd[1])))

	## Время в кадрах дымки до ухода: появление, затем средний кусок по кругу.
	func _phase(time: float) -> float:
		var a := float(spec["loop"][0])
		var b := float(spec["loop"][1])
		if time < b:
			return time
		return a + fmod(time - b, b - a)

	func step(dt: float) -> void:
		if delay > 0.0:
			delay -= dt
			_preload()
			return
		if not _preload():
			return
		if not _started:
			_started = true
			var snd: Array = spec["sound"]
			host._fog_snd.stream = load(SOUNDS + String(spec["sounds"]) + "/" + String(snd[0]) + ".wav")
			if Sfx.volume > 0.0:
				host._fog_snd.play()
		t += dt
		_sound()
		_show()

	func _preload() -> bool:
		if _warm == 0:
			return true
		for k in range(_warm_asked, mini(_warm_asked + 2, _warm)):
			frames.request("f", k)
		_warm_asked = mini(_warm_asked + 2, _warm)
		for k in _warm:
			if k >= _warm_asked or not frames.ready(k):
				return false
		_warm = 0
		return delay <= 0.0

	func _sound() -> void:
		var snd: Array = spec["sound"]
		var k := clampf(t / float(snd[1]), 0.0, 1.0)
		if ending:
			k *= 1.0 - clampf((t - _end_t) / float(snd[3]), 0.0, 1.0)
		host._fog_snd.volume_db = linear_to_db(maxf(k * float(snd[2]), 0.0001)) + (Sfx.OTHER_DB if quiet else 0.0)

	func _show() -> void:
		var main_t: float
		var side_t := -1.0
		var side_w := 0.0
		if ending:
			var d := t - _end_t
			main_t = float(spec["end"]) + d
			side_t = _end_phase + d
			side_w = 1.0 - clampf(d / float(spec["end_fade"]), 0.0, 1.0)
		else:
			main_t = _phase(t)
			var a := float(spec["loop"][0])
			var b := float(spec["loop"][1])
			if t >= b:
				# начало нового круга: прошлый круг продолжается за b и тает
				side_t = main_t + (b - a)
				side_w = 1.0 - clampf((main_t - a) / float(spec["fade"]), 0.0, 1.0)
		var i := frames.index(main_t)
		_a.size = host.size
		_b.size = host.size
		_a.show_frame(frames.texture("f", i), 1.0 - side_w if side_w > 0.0 else 1.0)
		var keep := [i]
		if side_w > 0.0:
			var j := frames.index(side_t)
			_b.show_frame(frames.texture("f", j), side_w)
			keep.append(j)
		else:
			_b.show_frame(null)
		# заранее в памяти: начало круга (переход с конца куска) и начало ухода
		if not ending:
			keep.append(frames.index(float(spec["loop"][0])))
			keep.append(frames.index(float(spec["end"])))
		frames.keep(keep)


## Кадр эффекта на весь экран: premultiplied-альфа (One, OneMinusSrcAlpha). Кадры сжаты
## WebP с потерями: цвет шумит, альфа точная — пиксель с нулевой альфой пустой, его шум
## не рисуется (у настоящих пикселей эффекта альфа не ниже 1/255). alpha — общая
## прозрачность кадра (переходы дымки).
## Пиксель-арт (владелец, 2026-10-21): кадр рисуется крупным пикселем PIXEL_BLOCK x
## PIXEL_BLOCK пикселей игры (без сглаживания; блок — в пикселях экрана 960x540, кадр 480x270
## рисуется пиксель в пиксель блока), яркость — PIXEL_LEVELS ровными ступенями
## с сохранением оттенка (поканальные ступени давали грязные оливковые тона), прозрачность
## — PIXEL_ALPHA ступенями; без дизеринга (решётка Байера по дымке рябила поверх
## интерфейса). Ступени — в premultiplied-виде: чистый свет (альфа ~0) остаётся светом.
const PIXEL_LEVELS := 6.0
const PIXEL_ALPHA := 8.0
const PIXEL_BLOCK := 2.0
const FRAME_SHADER := "shader_type canvas_item;\nrender_mode blend_premul_alpha;\n" \
	+ "uniform float alpha = 1.0;\nuniform float levels = 7.0;\nuniform float alpha_levels = 4.0;\n" \
	+ "uniform float block = 1.0;\n" \
	+ "uniform vec4 suppressed_area = vec4(0.0);\n" \
	+ "uniform float suppressed_strength = 0.0;\n" \
	+ "float step_to(float v, float n, float d) { return clamp(floor(v * n + d) / n, 0.0, 1.0); }\n" \
	+ "void fragment() {\n" \
	+ "\tvec2 tsz = vec2(textureSize(TEXTURE, 0));\n\tfloat bk = block * tsz.x / 960.0;\n" \
	+ "\tvec2 px = floor(UV * tsz / bk) * bk;\n" \
	+ "\tvec4 c = texture(TEXTURE, (px + 0.5 * bk) / tsz);\n" \
	+ "\tvec2 p = px + 0.5 * bk;\n" \
	+ "\tif (suppressed_strength > 0.0) {\n" \
	+ "\t\tvec2 outside = max(max(suppressed_area.xy - p, p - suppressed_area.zw), vec2(0.0));\n" \
	+ "\t\tfloat feather = 6.0 * tsz.x / 480.0;\n" \
	+ "\t\tfloat weight = suppressed_strength * (1.0 - smoothstep(0.0, feather, length(outside)));\n" \
	+ "\t\tif (weight > 0.0) {\n" \
	+ "\t\t\tfloat top = suppressed_area.y - feather;\n" \
	+ "\t\t\tfloat bottom = suppressed_area.w + feather;\n" \
	+ "\t\t\tvec4 above = texture(TEXTURE, vec2(p.x, top) / tsz);\n" \
	+ "\t\t\tvec4 below = texture(TEXTURE, vec2(p.x, bottom) / tsz);\n" \
	+ "\t\t\tc = mix(c, mix(above, below, smoothstep(top, bottom, p.y)) * 0.72, weight);\n" \
	+ "\t\t}\n" \
	+ "\t}\n" \
	+ "\tif (c.a <= 0.0) { COLOR = vec4(0.0); } else {\n" \
	+ "\t\tfloat d = 0.5;\n" \
	+ "\t\tfloat v = max(c.r, max(c.g, c.b));\n" \
	+ "\t\tvec4 q = vec4(v > 0.0 ? c.rgb * (step_to(v, levels, d) / v) : vec3(0.0), step_to(c.a, alpha_levels, d));\n" \
	+ "\t\tCOLOR = q * alpha;\n\t}\n}\n"
static var _frame_shader: Shader


class _FrameLayer extends Control:
	var _tex: Texture2D
	var _mat := ShaderMaterial.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if HsPlay._frame_shader == null:
			HsPlay._frame_shader = Shader.new()
			HsPlay._frame_shader.code = FRAME_SHADER
		_mat.shader = HsPlay._frame_shader
		_mat.set_shader_parameter("levels", PIXEL_LEVELS)
		_mat.set_shader_parameter("alpha_levels", PIXEL_ALPHA)
		_mat.set_shader_parameter("block", PIXEL_BLOCK)
		material = _mat

	func set_suppressed_area(area: Vector4, strength: float) -> void:
		_mat.set_shader_parameter("suppressed_area", area)
		_mat.set_shader_parameter("suppressed_strength", strength)

	func show_frame(tex: Texture2D, alpha: float = 1.0) -> void:
		_mat.set_shader_parameter("alpha", alpha)
		if tex != _tex:
			_tex = tex
			queue_redraw()

	func _draw() -> void:
		if _tex != null:
			draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)


## Карта: видна нижняя часть shown (0..1) — огонь проявляет её снизу вверх.
class _CardLayer extends Control:
	var _face: Texture2D
	var _rect := Rect2()
	var _alpha := 0.0
	var _shown := 1.0
	var _burn: ColorRect

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func show_card(face: Texture2D, r: Rect2, a: float, shown: float, burn: float = 0.0,
			tint: Color = Color.WHITE, clip_time: float = 0.0) -> void:
		_face = face
		_rect = r
		_alpha = a
		_shown = shown
		if face != null and burn > 0.0 and shown < 1.0:
			if _burn == null:
				_burn = ColorRect.new()
				_burn.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var mat := ShaderMaterial.new()
				mat.shader = preload("res://scenes/ui/hs_fx/card_burn.gdshader")
				_burn.material = mat
				add_child(_burn)
			var padding := r.size * 4.0 / face.get_size()
			_burn.position = r.position - padding
			_burn.size = r.size + 2.0 * padding
			var burn_material := _burn.material as ShaderMaterial
			burn_material.set_shader_parameter("card_face", face)
			burn_material.set_shader_parameter("burn_color", tint)
			burn_material.set_shader_parameter("strength", burn)
			burn_material.set_shader_parameter("revealed", shown)
			burn_material.set_shader_parameter("clip_time", clip_time)
			_burn.show()
		elif _burn != null:
			_burn.hide()
		queue_redraw()

	func _draw() -> void:
		if _face == null or _alpha <= 0.0 or _shown <= 0.0:
			return
		var h := roundf(_rect.size.y * _shown)
		var src := Rect2(0.0, float(_face.get_height()) * (1.0 - h / _rect.size.y), float(_face.get_width()),
			float(_face.get_height()) * h / _rect.size.y)
		draw_texture_rect_region(_face, Rect2(_rect.position.x, _rect.end.y - h, _rect.size.x, h), src, Color(1, 1, 1, _alpha))
