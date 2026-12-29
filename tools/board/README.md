# Board development tools

## Ручной редактор досок

Запустите `tools/board/edit-boards.bat`. Редактор открывает A1, A2, A3 и A9
для 2 и 4 игроков из игрового банка 637×310. Одинаковые зоны гексов видны
поверх схемы. Название и идентификатор тайла появляются при наведении.
Границы можно скрыть в панели инструментов.

- **Объекты** — перетаскивайте города и кружки. Shift + щелчок добавляет
  объект к выделению. Стрелки сдвигают выделение на 1 px, Shift + стрелки
  на 5 px. Город остаётся в своей зоне, закреплённые оси блокируются.
  Редактор подвигает концы примыкающих трасс.
- **Трассы** — выберите линию щелчком или из списка. Точки можно
  перетаскивать или вводить как `x, y`, по одной на строку. Чтобы сдвинуть
  прямой участок, потяните его после выбора трассы. **Перерисовать** —
  щёлкните в исходном узле, укажите повороты и щёлкните в конечном узле.
  Tab меняет порядок осевых отрезков, Shift ставит прямой отрезок,
  Backspace удаляет последнюю точку, Esc отменяет перерисовку.
- Колесо меняет масштаб, средняя кнопка сдвигает вид. Ctrl+Z и Ctrl+Y
  отменяют и возвращают правки. Ctrl+O открывает сохранённый JSON.
- **Черновик** (Ctrl+S) сохраняет и промежуточную геометрию с нарушениями.
  **Экспорт** (Ctrl+Shift+S) доступен после проверки графа, границ,
  входов и зазоров по [правилам доски](RULES.md). Результат с большим
  числом поворотов или большей длиной при прежнем числе поворотов
  остаётся черновиком. Файлы сохраняются в `tools/board/work/manual_boards/`.
  Изменённый чертёж получает `settled: false`, поскольку ручная правка
  не подтверждает завершение оптимизации. Записи банка редактируются
  через отдельный процесс проверки и публикации.

Проверка редактора из корня проекта в cmd.exe:

```bat
"C:\godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path engine\godot --script "%CD%\tools\board\editor_contract.gd"
```

City search prunes against the best completed candidate's additive
bend/length budget. Final city amendments and extended translations cannot
introduce new short painted entry leads. `city_alignment_contract.gd`
checks objective additivity on usable controls/current bank drawings and
both valid and formerly short-lead city moves. Run
`city_alignment_benchmark.py --baseline-ref 2fc333c9db` for a sequential
cold-process comparison: valid baseline results must remain byte-identical;
invalid baseline candidates must be replaced with valid results. Its owned
temporary session is removed; only one bounded timing report is retained.

The optimiser's moves revision 4 includes `path_shortcuts.gd`: replace
detouring subpaths by a straight segment or either L, with no bound on
the complete road's turn count. Reassign all native markers, preserve
authorised radial adapters and audit the complete drawing before accepting
strict bend/length descent. `fixed_bank_shortcut_contract.gd` checks the
two reported defects; `fixed_bank_shortcut_corpus.gd` checks all usable
control drawings and generated bank candidates. This is a local improvement
pass, not a certificate of a global optimum.

Moves revision 5 adds `joint_city_arms.gd`. It selects two bent arms
from one junction to cities of the same tile, tries unused entry faces
and alternative city orders, and solves the adjacent city envelopes
and all affected straight lanes together. Each amendment passes the
full geometry and pixel audit before acceptance. The bank loader checks
the previous proofs of already published boards against the current
geometry. A fresh publication requires the current moves revision.

`joint_city_arms_contract.gd` restores the bent roads from the A1
regression fixture over the current four-player bank entry, runs the
ordinary optimiser and verifies both roads after JSON decoding.

Moves revision 6 adds `ring_alignment.gd`. The pass finds nearby ring
pairs offset by up to four pixels and tries shared integer coordinates
between their centres. It moves the connected straight lanes together,
preserves established nearby alignments, and accepts a move only after
the full audit with neither the number of turns nor the road length
increased. `ring_alignment_contract.gd` restores the two offset pairs on
four-player A3 and checks that the regular optimiser recovers both axes.
Pass an existing output directory after `--` to also run all bank entries
and save the audited improvements there.

Moves revision 8 keeps the C8 formation during optimisation. Fresh fixed-bank
candidates first fit the three cities and their central junction, rerouting
the affected roads with the native troop radius. The middle city is fixed
on the tile's horizontal axis. The optimiser can shift the junction
vertically. Already published drawings
can still be read. Run `c8_formation_contract.gd` to fit and audit the four
published layouts in memory and check the mirrored formation. Pass an
absolute HTML path after `--` to save a single before-and-after review.

Moves revision 9 jointly solves corners with one existing marker between
two cities. It tests perpendicular entry faces and candidate marker
positions, then moves obstructing city groups and connected marker lanes
together. Only a complete audited improvement is accepted. The roads
pass also derives native faces and marker cells for the 17px bank.
`joint_marked_corners_contract.gd` runs the ordinary optimiser on A2
seed 1140373748 and checks the Caer Sidi–Gallenghast road and fixed C8.

Moves revision 10 lets Vrith sit beside the border-pinned Lolth Shrine
when the two arms align with the connection to the neighbouring tile.
The optimiser keeps Lolth in place and commits the move after the full
native and pixel audit. `vrith_side_contract.gd` checks the A2 improvement
and verifies that unrelated off-axis positions still fail.

Moves revision 11 adds two-bend alternatives for roads between two cities
with one existing marker. It tries opposite entry faces, puts the marker
on one of the bends and solves the affected city groups and lanes together.
Established C8 and straight Vrith connections are preserved.
`joint_marked_doglegs_contract.gd` checks the resulting two-bend route
between Caer Sidi and Iron Wastes on A2.

## Fixed, reusable game bank (owner request, 2026-12-21)

`fixed_bank_build.py` prepares exactly 8 unique native layouts offline:
One each with central A1/A2/A3/A9 for four players, and the same for two.
It uses five below-normal workers: four separate central-tile queues for
four players and one queue for two players. Together they are limited
to eight of the owner's sixteen logical CPUs. Partial
optimisation work is resumable in `work/fixed_bank`; it never becomes a
playable entry. `work/fixed_bank/STOP` requests a graceful stop.

For four players the 32 retained control drawings passing current geometry
are preferred as starting candidates. `fixed_bank_candidates.gd` normalises
edge storage order without changing their pixels. Existing generated
drawings are also reused; after an optimiser revision they must obtain a
fresh completed optimisation proof, rather than inheriting the old flag.

A candidate has at most 16 optimisation slices and 30 minutes per run.
Candidates which cannot finish are recorded in the bounded `deferred.json`
and skipped; they never enter the bank or stop the other candidates.
The publisher stops for review if more than 200 candidates are deferred.
Each worker writes a 10-second heartbeat. The supervisor reports stale
heartbeats and enforces the declared slice deadline with a two-minute
margin, requests a checkpointed stop, and after another two minutes may
terminate only its own worker tree. `progress.json` includes worker health.

Deliverables live in `engine/godot/data/board/fixed_bank/`, so the Godot
project and exported server/client use the same files. A complete manifest
is written only after all 8 JSON-round-tripped entries pass the current
native graph, geometry and finished-optimisation audits. An HTML review
contains all boards as embedded images, with no loose PNG files. Progress
is bounded to one `work/fixed_bank/progress.json`; logs are replaced on resume.
Do not upload the bank until the owner approves that report.

Once the complete manifest is present, `BoardStock` uses the read-only
`board_fixed_bank.gd` provider for all ordinary entry points. Selection is
uniform over the 4 boards for that player count, with replacement.
Completion does not delete or exclude a board. No stock replenishment or
optimiser is run on a client or server in this mode. Old personal stock
files and completion history are preserved but do not filter the bank.
`fixed_bank_contract.gd` checks coverage and manifest rejection rules.
`fixed_bank_smoke.gd` exercises the common provider with two actual audited
boards, all deck modes, repeated completion and switching 4 -> 2 -> 4 -> 2.
Its temporary structural index is removed on exit; it is not bank content.
`fixed_bank_audit.gd` is the final publication gate: it independently loads
and audits all 8 files, checks native-layout uniqueness, then exercises
repeated runtime starts/completions, all game modes and the 10-second limit
for each player count. Run it on source and on the exported game before
offering the review for approval. Completion of generation alone is not
completion of publication validation.

Initial capacity is exactly 1 per group. Later approved additions can
declare larger `group_targets` in the same manifest without requiring a
client selection algorithm change. Every file still needs its own digest,
native-layout identity and current full audit.

The maintained constructor and optimizer are the game's own sources:
`engine/godot/core/map/prepared/`. There is no separate experimental copy in
the Unity animation project. The three old `core/map/board_prepared_*.gd`
entry points are compatibility aliases to those sources.

Run from the repository root with Python:

```
python -B tools/board/board_runtime_audit.py
python -B tools/board/board_prepared_optimizer_test.py --mode contract
python -B tools/board/board_prepared_optimizer_test.py --mode capacity
python -B tools/board/board_prepared_optimizer_test.py --mode persistent_stock
python -B tools/board/board_prepared_optimizer_test.py --mode persistent_local --group empty
python -B tools/board/board_prepared_optimizer_test.py --mode persistent_net
python -B tools/board/board_prepared_optimizer_test.py --mode zones
```

The harness limits itself and child workers to four CPUs at below-normal
priority. Runs are sequential. It deletes its owned session directory on
exit, including logs, test profiles and request/reply files. It does not
write a SQLite archive. Only one bounded `work/current_checkpoint.json`
report and at most 32 cache entries are retained. Pictures require
`--pictures`; existing names are reused.

`fixtures/` holds 158 regression drawings, a bounded cache of useful before/
after drawings, and original packet audit provenance. They are inputs,
not an unfinished exhaustive route bank. The game itself needs none of
these probe files: its 672 template families / 960 original packets and its
legacy two starter boards are in `engine/godot/data/board/`; the new fixed
game bank is the separate deliverable directory documented above.

`board_runtime_audit.py` checks those packet bytes against the original
certificates, current runtime hashes and complete literal script closure.
Historical `source_sha256` paths in the bake manifest record the origin of
the data; they are not current Unity dependencies. Runtime code should now
be edited directly, with geometry manifests and starter proofs updated
and re-audited whenever its behavior changes.

The obsolete 2026 board search banks, solver vendors, checkpoint archives,
and one-off patch/commit scripts were removed at the owner's request.
They must not be regenerated by routine tests.

Unselected generated candidates are retained in work/fixed_bank/reserve,
outside the exported resource directory, for later approved expansion.
The producer stops once all eight groups are complete.
