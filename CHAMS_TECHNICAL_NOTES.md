# Chams — техническая сводка

Состояние: **0.13.2**, API 11, `requires: ["direct3d"]`, `id: "chams"`.
SHA-256 установленной сборки: `FC1A172F49DB3974BA5E38D6A72A4F8141B86064400FA3AC9A687750A084E528`.
twllink: 31 модуль, 3574 строки после сборки, 0 ошибок и 0 предупреждений.
Это заметки для разработки и документации, не пользовательская инструкция.

0.13.0 — переход эха на единственный путь **Instanced baked echo** для всех
машинок. Отладочные переключатели способа отрисовки (`Batch Echo draws`,
`Hardware-instanced Echo`, `Baked Echo (Pointman Elite)`) и старые ветки
`captured batch` / `captured instanced` удалены. Настройки schema 4 остались
совместимы: лишние ключи отладочной версии при загрузке игнорируются.

0.13.1 — исправление Double Vision: два независимых авто используют одну и
ту же модель (`PlayerCar_Boomer` или `PlayerCar_Boomer2`). Основной draw
помечается `RenderingClone?=0`, клон — `RenderingClone?=1`. Позы для bake
собираются только с основного draw, а после сборки корневой callback каждого
авто рисует свой экземпляр. У каждой машины своя история: основная читает
`Player::PlayerLateralOffset`, клон — `Player::CloneLateralOffset`; instance
batch у них тоже отдельный. Общий baked mesh при этом один.

0.13.1 подтвердила, что instance-теги работают (`history=13`,
`clone_history=13`, `capture_requests=13`), но `dx.bake_mesh` для
`playercar_boomer2.ship` всё равно вернул `E_INVALIDARG`. 0.13.2: при отказе
планового root перебираются остальные части чанка как root (диагностика
`root_reselections`). Если нативный builder отверг все root'ы, копии
`copy_mesh` не выбрасываются: каждая часть остаётся отдельным mesh и
рисуется из своего callback'а тем же `draw_mesh_instanced` (по одному
instanced-вызову на часть и машину). Это диагностический fallback
`fallback_chunks/fallback_parts`; цель — вернуть эхо даже при отказе
объединённого bake, не теряя instancing. Предпочтительный путь остаётся
одним baked mesh на чанк.

Визуально в 0.11.1 подтверждены Caramel, Neon (ядро и оболочки), Crystal
glass, кристаллическая аура и старое эхо. Отладочная версия с инстансингом
показала `baked_draws=1437`, `baked_copies=9052`, `instanced_failures=0` и
`build_failures=0` на Pointman Elite; 0.13.0 расширяет этот путь на все
машинки и требует проверки в игре.

## 1. Структура

`runtime.lua` остаётся композиционным хабом и жизненным циклом (117 строк):
собирает зависимости, считает кадр/время, просит шейдеры у пула, пишет
диагностику. Логики материалов и эффектов в нём нет.

```
src/chams/runtime.lua                    хаб, on_tick, diagnostics.json
src/chams/pipeline.lua                   on_geometry: фильтр draw, выбор материала
src/chams/settings.lua                   schema 4, defaults, миграция
src/chams/ui.lua                         вкладка Chams, live-параметры, статус
src/chams/report.lua                     first-occurrence issues, счётчики
src/chams/util.lua                       finite/clamp, плоская 4×4
src/chams/block_color.lua                живой цвет StartGroup #1536
src/chams/categories/*.lua               5 групп целей и их настройки
src/chams/shaders/catalog.lua            11 логических шейдеров
src/chams/shaders/pool.lua               пул на 8 физических ShaderJob
src/chams/shaders/glow.lua               пять FFP-совместимых ps_2_0
src/chams/shaders/neon.lua               vs_3_0 + ps_3_0; макросы instancing/baked
src/chams/shaders/crystal.lua            ps_3_0 Crystal glass
src/chams/shaders/aura.lua               ps_3_0 оболочки Neon
src/chams/shaders/shell.lua              геометрия оболочки #4368
src/chams/shaders/glyph.lua              clip-space глиф Crystal aura
src/chams/materials/index.lua            создание материалов
src/chams/materials/glow.lua             FFP glow, solid/opaque, fallback
src/chams/materials/neon.lua             кастомное ядро Caramel/Neon
src/chams/materials/crystal.lua          Crystal glass
src/chams/effects/block_aura.lua         цвет к оболочкам и postprocess Neon
src/chams/effects/crystal_aura.lua       три орбитальных кристалла
src/chams/effects/echo.lua               история lateral, instance rows, HUD-независимый draw
src/chams/effects/baked_echo.lua         копии/запекание/владение mesh, выбор корня
src/chams/effects/echo_models.lua        манифест геометрии всех машинок
src/chams/effects/player.lua             anchor, on_geometry/on_postprocess координатор
```

Направление зависимостей: `main → categories + runtime`; `runtime → ui,
settings, shaders.catalog, report, materials, effects, pipeline`; `pipeline`
вызывает материалы и ранние хуки эффектов. Циклов require нет.

281 подписка `on_geometry`. Индексы целей — факты этой сборки Audiosurf,
не API. Группы: `blocks`, `player`, `road` (по умолчанию выкл.),
`scenery`, `squid`.

## 2. API 11: что используется

- `state:capture_mesh("overlay")` — до запекания, только чтобы получить
  `state:captured_world(out)` в `on_postprocess`. `out` — переиспользуемая
  таблица; хост пишет 16 чисел row-major. Для игрового draw это обычный
  `3D ObjectData` машины; `Tune_Thruster`/`Primitive` не копируются.
- `tw.dx.copy_mesh(group,index)` — копия CPU-геометрии загруженного
  `3D ObjectData`: позиции, нормали, UV0, 16-битные индексы. До 8192
  вершин / 16 384 треугольников на mesh; до 32 mesh на скрипт (64 слотов
  на все скрипты). `group` — тот, что вернул `state:geometry()` (включая
  внешний `RenderCommon` для части Sword).
- `tw.dx.bake_mesh(parts,root)` — 1..24 входа `{mesh,world}`; `world` —
  плоская row-major affine-матрица 16 чисел; `root` — 1-based индекс части.
  Результат в локальном пространстве корня, хранит исходную part-local
  позицию в `TEXCOORD1`. Входные handle сразу отпускаются (`mesh:release()`).
- `tw.dx.prepare_instances(count,layout,values)` — до 256 строк, layout
  `{[3]=4,[4]=4}`; поля идут в порядке TEXCOORD3, TEXCOORD4. Фабрика копирует
  значения; batch переиспользуется для всех частей/чанков кадра.
- `state:draw_mesh_instanced(mesh,batch)` — один indexed hardware-instanced
  draw после `state:shader_pair(echo_vs,echo_ps,{transforms=0,pixel=...})`.
  Автоматические W/V/P берутся у callback'а текущего корня, поэтому чанк
  рисуется только из `on_postprocess` своей корневой части. Mesh и batch
  проверяются на живые handle; исходный device state восстанавливается.
- `mesh:info()` / `mesh:release()`. При смене машины старые baked-handle
  освобождаются (`releases`). При выгрузке скрипта плагин освобождает остаток.
- Профилировщик: **Scripts → Profiler → Record**, затем строка `chams` и
  **D3D details**. Интересны `Submit instanced mesh`, `Upload instance stream`,
  прочие `on_postprocess` таймеры и число кадровых вызовов. Это только UI
  плагина; Lua API профилировщика нет. Числа пользователя (0.004 мс против
  1.8 мс) — ориентир, а не автоматический assert.

## 3. Шейдеры и пул

`shaders/catalog.lua` — единственное место регистрации (11 определений:
5 FFP + `neon_vs`,`neon_ps`,`aura_shell`,`crystal_ps`,`echo_vs`,`echo_ps`).

`echo_vs` = `TW_ECHO_INSTANCING` + `TW_BAKED_ECHO` + neon VS; приоритет 90.
`echo_ps` = `TW_ECHO_INSTANCING` + neon PS; приоритет 85.
При `TW_ECHO_INSTANCING` VS читает `shell_style` из TEXCOORD3 и `glow_params`
из TEXCOORD4, а PS получает `glow_params` через выход VS (TEXCOORD4).
`ShellStyle`/`GlowParams` регистры в этой ветке скрыты. `TW_BAKED_ECHO` берёт
`local_pos` из `TEXCOORD1` (исходная part-local позиция запечённой части).
Процедурная плазма/полосы/иней остаются прежними; меняется только источник
констант. Все четыре варианта neon-исходника компилируются offline.

`pool.lua` держит максимум 8 физических job. Каждый тик `begin_tick` →
запросы → `update`: poll pending, сортировка priority/свежести запроса,
`cancel` лишним (eviction), компиляция недостающего. Приоритеты:
`neon_vs`,`crystal_ps`,`echo_vs` = 90; `neon_ps`,`aura_shell`,`echo_ps` = 85;
FFP 80 (кроме `modulate4x` = 20). При самой тяжёлой комбинации (Neon-блоки +
Crystal + halo + echo) wanted=11, resident=8, starved=3: остаются шесть
кастомных job и `flat`,`modulate`, FFP-варианты `modulate2x`/`subtract`/
`modulate4x` остаются stock. Без Crystal/Neon echo+FFP = 7/8. Это аппаратный
предел API, не ошибка. `diagnostics.shader_pool` показывает working set.

## 4. Материалы

Без изменений по поведению относительно 0.12.0:

- `materials/glow.lua` — ghost/solid/fallback по `state:texture_stage(0)`,
  пять FFP-вариантов; stock blend/depth для solid/opaque; unknown COLOROP →
  MODULATE-fallback и счётчик `unknown_ops`.
- `materials/neon.lua` — Caramel (`neon`) и Neon core (`aura`):
  непрозрачное плазменное ядро `neon_vs + neon_ps`; цвет для Caramel из
  `StartGroup#1536`, для Neon — привязанный `block_aura`; валидные
  RenderCommon-индексы — `blocks.neon_geometry`.
- `materials/crystal.lua` + `shaders/crystal.lua` — Crystal glass:
  `neon_vs + crystal_ps`, SRCALPHA/INVSRCALPHA, ZWRITEENABLE=0; при отказе
  пары FFP-fallback.

## 5. Эффекты

### Neon halo — `effects/block_aura.lua`

После draw #4339/geometry #4368 рисует два слоя оболочки #4368 (инфляция
0.060/0.190 по нормалям через `neon_vs` ShellStyle.x, additive ONE/ONE,
`aura_shell` power 1.50/1.20, hot_mix .55/.30). Живой цвет `{r,g,b}`
передаётся `set_postprocess_data` в early `on_geometry`, читается в late.
Без него — белый fallback и `color_missing`.

### Crystal aura — `effects/crystal_aura.lua` + `shaders/glyph.lua`

3 clip-space кристалла вокруг текущего projected anchor (24-вершинный glyph,
half-size .075/.045), `neon_vs + neon_ps` в hologram-режиме, additive ONE/ONE,
`draw_effect`. Работает только при `material=="crystal"` и `crystal_halo`.
Глиф к эху отношения не имеет.

### Instanced baked echo — `effects/echo.lua`, `baked_echo.lua`, `echo_models.lua`, `player.lua`

**Единственный путь эха.** Каждая player-цель получает свой closure
`on_postprocess`, поэтому известны `target_group` и `target_index` конкретного
канала; `state:geometry()` даёт реальный geometry group/index.

`echo_models.lua` — сгенерированный из графа этой сборки манифест:

- 15 моделей `PlayerCar_*`: 233 copyable части. Обычно одна модель = один
  chunk (root — корпус/кокпит); всего 20 основных чанков.
- Sword (Portal) не влезает в один mesh: 46 частей, 16094 вершины. Он
  разделён на 6 чанков: hull (13 частей, 3052 вершины) + 5 отдельных
  объектов-аксессуаров (закрытая/открытая PortalGun, potato, cube, board).
  Каждый chunk ≤24 частей, ≤8192 вершин, ≤16384 треугольников — проверяется
  генератором. Для аксессуаров отдельный root, чтобы скрытая альтернатива не
  блокировала hull.
- 9 общих `RenderCommon` attachment-целей (24 части) тоже покрыты как
  отдельные чанки: hammer, hover-truck, fins, steering bar, PlayerObject,
  composite, Hovercar, static parts. Процедурные `Primitive`, `Tune_Thruster`
  и `ChannelSwitch`-геометрия не копируются API и в манифест не входят.

`baked_echo.lua`:

1. Пишет состояния одного активного `PlayerCar_*`. Смена основной модели
   освобождает все её чанки и общие `attachments`, затем active_model новый;
   `attachments` живут как отдельные чанки до следующей смены модели.
2. Для незапечённого чанка `PlayerFx.on_geometry` на main-pass просит
   `capture_mesh("overlay")`, затем `on_postprocess` пишет `captured_world`
   в позу каждой части. Нужны все части чанка в одном кадре. `seen` хранит
   номер кадра отдельно от плоской матрицы — в `bake_mesh` уходит чистая
   таблица 16 чисел.
3. Когда собраны все части: `dx.copy_mesh(group,index)` для каждой →
   `dx.bake_mesh(inputs, root_index)`. Если плановый root отвергнут
   (`E_INVALIDARG`), пробуются остальные индексы того же inputs как root;
   успешный root становится новым `chunk.root_index`, счётчик
   `root_reselections++`. При успехе исходные handle отпускаются, `mesh:info`
   даёт vertices/triangles, `built_frame=clock.frame`; рисовать можно со
   следующего кадра (`is_ready`), capture-запросы прекращаются.
4. Если все возможные root'ы отвергнуты, копии не освобождаются:
   `chunk.fallback=true`, `part_meshes[i]` — исходные copy-меши;
   `build_failures++`, issue `echo.bake` содержит `using per-part instanced
   copies`, `builds++`. `BakedEcho.is_root(entry)` для fallback истинно для
   каждой части; `BakedEcho.draw` рисует `part_meshes[entry.index]` из её
   callback (по одному draw на часть×машину в кадр). Если `copy_mesh` упал —
   `failed`, issue `echo.bake.source`, повторы только после Reset/state.
5. Для обычного baked чанка рисует только `chunk.root_index`. `BakedEcho.draw`
   проверяет `drawn_instances[instance]` (один вызов на инстанс×чанк в кадр)
   и передаёт mesh в `Echo.draw_baked`. Для fallback защита
   `entry.drawn_instances[instance]`. Несколько chunks Sword рисуются из
   callbacks своих корней с общим instance batch кадра.
6. `tw.on_state` вне ready сбрасывает failed/коллекции, но сохраняет уже
   собранный mesh или fallback-копии (CPU-копия переживает Reset/выгрузку
   группы). При смене модели все handle освобождаются (`releases` учитывает
   каждую baked/fallback-копию), как и при `release_all`.

`echo.lua` — только истории и instance rows:

- Два слота: instance 0 читает `PlayerLateralOffset`, instance 1 (клон)
  читает `CloneLateralOffset`. Раз в `echo_interval` (0.03–0.30 с) в кольцо
  слота добавляется его lateral; хранится `echo_count + 1`, рисуются все
  кроме нового. У каждого слота свои `last_sample_time`, history и instance
  batch. При выключении/смене интервала/уходе из ready обе истории очищаются.
- `delta = current_lateral - sampled_lateral`. Строка 0
  `PlayerCarMotionCopy` (#138) — мировой X-базис; умноженный на текущую View
  даёт view-space сдвиг на единицу lateral (прошлый замер ≈
  `(-0.84628, 0.00037, 0.00155)`). `delta * axis` → `style.yzw`; `style.x=0`.
  Ось/знак/проверка near-suppression подтверждены в 0.11.1.
- `|delta|<0.08` пропускается (`near_skipped` считается раз в кадр в
  `Echo.prepare`, не на каждый чанк), до `0.22` линейная `near_gain`.
  Яркость копии = `brightness * (0.45+0.55*opacity) * 0.95 * fade^(age-1) * near_gain`.
- `prepare_instances(count,{[3]=4,[4]=4},flat)`; строка = `style.xyzw,
  glow_params.rgba`: `{0, shift.x,shift.y,shift.z , tint.r,tint.g,tint.b,gain}`.
  `shared_pixel` = c1=(strength,0,1,0), c2=(time,0,0,0): strength
  `0.55+0.45*opacity`, hologram-режим. `draw_baked` выбирает batch слота,
  делает `shader_pair` + `draw_mesh_instanced`; `draw_failures` считает
  неуспешные HRESULT. У чанка `drawn_instances[instance]` вместо одного
  `drawn_frame`: в одном кадре рисуются оба авто, по одному вызову на
  инстанс и чанк. `PlayerFx` хранит `recorded_frame[instance]`, поэтому
  anchor, `echo.prepare` и Crystal aura считаются отдельно для каждого авто.
- `RenderingClone?` читается в `on_geometry` (#300 в Boomer, #493 в Boomer2;
  по одному каналу на группу), тег `instance` кладётся в
  `set_postprocess_data`. Пока чанк не запечён, `capture_mesh` запрашивается
  только для instance 0: позы клона не смешиваются с позами основы. После
  сборки клон берёт тот же baked mesh со своим instance batch и своей
  World-матрицей из собственного root callback. В 0.13.1 это подтвердило
  правильную разметку, но native bake Boomer2 всё равно падал, поэтому
  0.13.2 добавляет root-retry и per-part fallback.
- Parts заморожены в относительной позе на момент сборки (ограничение
  bake_mesh). Корневая часть следует своей текущей анимации, поэтому ghost
  остаётся привязан к машине, но fins/portal-gun не анимируются независимо.
  Это принятая цена единственного быстрого пути.

## 6. Настройки и UI

`settings.json`, schema **4**. Имена полей не менялись. `Settings.load`
игнорирует неизвестные extras, поэтому сохранённые отладочной 0.12.0
`echo_batch/echo_instanced/echo_baked` просто отбрасываются при следующем
сохранении; рабочие значения `echo_enabled/echo_count/echo_interval/echo_fade/
crystal_halo` загружаются.

Контролов снова **27**: общие enabled/tint/opacity/brightness/material;
у player extras: `echo_enabled` (toggle, true), `echo_count` (1..12, 5),
`echo_interval` (.03...30, .08), `echo_fade` (.20...95, .62), `crystal_halo`
(toggle, true). Способ эха не выбирается — Instanced baked echo включён
всегда, пока Echo ghosts включён. Метки латиницей. Save — только по committed.

## 7. Диагностика — version 22

`diagnostics.json` каждые 120 тиков. `settings`, `shader_pool`, `materials`,
`effects`, `issues`.

`effects.echo`: `samples`, `history` (длина истории основной машины),
`clone_history` (длина истории клона; 0 вне Double Vision), `draws`
(успешные instanced-вызовы), `copies` (сумма count по ним), `near_skipped`,
`capture_requests`, `draw_failures`, `view_shift_unit`, `shift_error`.
`mesh_missing` и старые captured-draw счётчики удалены: их пути больше нет.

`effects.baked_echo`: `active_model` (lowercase key, напр. `playercar_sword2`),
`chunks_total`, `chunks_built` (включая fallback), `baked_chunks`,
`fallback_chunks`, `fallback_parts`, `attachments_built`, `parts_baked`,
`vertices`, `triangles` (активного набора), `builds`, `build_failures`,
`root_reselections`, `releases`, `max_collected` (максимум частей одного
чанка за кадр). Ожидание Sword2:
chunks_total=1, chunks_built=1, parts_baked=13, vertices=3436, triangles=2558,
build_failures=0. Для Sword после полной сборки: 6/6 chunks, 46 parts,
16094 verts, 16840 tris. В норме `issues` не содержит `echo.*`; ошибки
идут ключами `echo.capture`, `echo.lateral`, `echo.shift`, `echo.bake.source`,
`echo.bake`, `echo.draw`, `echo.instances`.

`shader_pool.definitions=11`. Тяжёлый рабочий набор: wanted=11, resident=8,
starved=3, resident: `flat, modulate, neon_vs, neon_ps, aura_shell,
crystal_ps, echo_vs, echo_ps`; `modulate2x/subtract/modulate4x` вне пула.

## 8. Проверка и инструменты

- `twllink --json` → success, 0 errors, 0 warnings, 31 модуль, 3574 строки.
- `twllink --install --game <local.game> --json`; затем сравнить SHA-256
  `build/chams.lua` и установленного `chams.lua` (см. шапку).
- `.scratch/compile_neon.py` — offline D3DCompile 4 вариантов: base VS/PS,
  echo_vs (instancing+baked), echo_ps (instancing). Плюс
  `compile_api10_shaders.py` для пяти FFP.
- `.scratch/mock_test_modules.py` — 27 контролов, 281 регистрация; ghost/
  solid/Neon/Crystal; Crystal aura; полный Sword2: 13 capture, 13 copy,
  1 bake, 13 release, root draw, instance rows/layout, один draw на чанк в
  кадр; Sword из 6 чанков; смена на Boomer освобождает Sword2 и собирает 12
  частей; Double Vision Boomer2: основной draw собирает позы и печётся,
  клоновый draw не запрашивает capture, затем оба root draw вызываются в
  одном кадре с разными знаками сдвига (свои `PlayerLateralOffset`/
  `CloneLateralOffset`), `clone_history>=2`; пул 11/8; diagnostics v24;
  state reset сохраняет mesh; принудительный отказ планового root → успешный
  `root_reselections`; принудительный отказ всех root → 11 fallback-copy
  Vegas и 11 instanced-вызовов в кадре; settings save.
- `.scratch/mock_test_migration.py` — schema3→4 и отладочные schema4-ключи:
27 контролов, старые 3 галочки отсутствуют, значения сохраняются.
- `.scratch/gen_echo_models.py` — генератор манифеста из локального
CgrPy-кэша и `meshes.csv`; проверяет лимиты каждого chunk. При смене набора
моделей/сборки Audiosurf перегенерировать и заново прогонять mock.
- В игре 0.13.0 подтверждены профилировщиком инстансинг, захват и bake на
обычных машинках. 0.13.1 подтвердила разметку instance, но Boomer2 падал на
bake. 0.13.2 ожидает проверки Double Vision всех лиг. Если повезёт с
альтернативным root: `root_reselections>0`, `baked_chunks=1`,
`fallback_chunks=0`, один instanced draw на машину. Если builder отвергает
все root: `fallback_chunks=1`, `fallback_parts=13` у Boomer2, `echo.draws`
на кадр — 13 на каждую из двух машин; хвосты должны работать. Запись
профилировщика **Scripts → Profiler → Record**, затем D3D details для
`chams`.

## 9. Грабли и ограничения

- API 11 mesh handle ограничены: 8192 verts / 16384 tris на mesh, 24 parts
  на bake, 32 mesh на скрипт (64 общих). Не увеличивать Sword одним chunk.
  При смене машины освобождать прежние handles; исходники отпускаются сразу
  после `bake_mesh`.
- `captured_world(out)` пишет 16 чисел в ту же таблицу. Не добавлять к этой
  таблице поля-метаданные — хранить `seen` отдельно.
- Корень чанка обязан быть его частью. Рисовать baked mesh можно только из
  callback'а корня с `transforms=0`; иначе W/V/P другого объекта исказят позу.
  Несколько chunks Sword требуют своего root у каждого и могут рисоваться
  в одном кадре с общим batch.
- `draw_mesh_instanced` рисует текущий mesh; `capture_mesh("overlay")` нужен
  только на этапе сбора world-матриц. После bake не вызывать `draw_captured`
  и не возвращать старые batch/instanced toggles.
- `state:set_postprocess_data` — единственная связь early→late; не
  возвращать FIFO/AABB-угадывание. FFP ghost на блоках оставляет stock
  Z-write до дороги; не форсировать ZWRITE=0 блокам.
- Caramel id `neon`, Neon id `aura` — исторические id в settings. Fins и
  бортовые части теперь заморожены относительно корня — это свойство
  bake_mesh, не баг; для анимированных частей нужен отдельный baked chunk
  со своим root.
- Физический лимит 8 ShaderJob не обходится. Echo-варианты шейдеров дороги
  по слотам: 11 wanted → 8 resident, часть FFP уходит в stock. Менять
  приоритеты только осознанно и обновлять mock.
- `RenderingClone?` (Boomer #300 / Boomer2 #493) — надёжный признак
  экземпляра. Не путать два авто с двумя разными моделями: им нужен один
  baked mesh, но разные истории lateral и разные instance batches.
- При изменении полей diagnostics поднимать version (сейчас 24), обновлять
  `.scratch/mock_test_modules.py` и эти заметки. `.scratch` — инструменты и
  архив, не рантайм-зависимость.
