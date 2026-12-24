# Chams — техническая сводка

Состояние: **0.12.0**, API 11, `requires: ["direct3d"]`, `id: "chams"`.
SHA-256 установленной сборки: `4F436BA195ED858FF203E70DB8BBEDFA7F5A2297E2804EA9CF863A1D9878ED16`.
twllink: 29 модулей, 2807 строк после сборки, 0 ошибок и 0 предупреждений.
Это заметки для разработки и документации, не пользовательская инструкция.

0.12.0 — чистый рефакторинг 0.11.1 без намеренных изменений визуала,
настроек или игровой логики. Сборка установлена; после рефакторинга
требуется прогон в игре. Визуально в 0.11.1 подтверждены Caramel, Neon
(кастомное ядро + оболочки через `on_postprocess`), доставка цвета через
`state:set_postprocess_data()`/`state:postprocess_data()`, пул шейдеров,
Crystal glass, кристаллическая аура и голографическое эхо на захваченных
мешах машины.

## 1. Структура

`runtime.lua` — только композиционный хаб и жизненный цикл (117 строк).
Он собирает зависимости, подписывает цели, считает кадр/время, запрашивает
нужные шейдеры каждый тик, опрашивает пул, показывает статус и пишет
диагностику. Логики материалов, эффектов, UI и диагностических полей в нём нет.

```
twproject.json
src/main.lua
src/chams/runtime.lua                 сборка подсистем, on_tick, diagnostics.json
src/chams/pipeline.lua                on_geometry: фильтр draw и выбор материала
src/chams/settings.lua                схема 4, defaults, миграция старых файлов
src/chams/ui.lua                      вкладка Chams, live-параметры, статус
src/chams/report.lua                  first-occurrence issues, счётчики применений
src/chams/util.lua                    finite/clamp, умножение на плоскую 4×4
src/chams/block_color.lua             живой цвет из StartGroup#1536
src/chams/categories/*.lua            blocks, player_ships, road_surface, scenery, giant_squid
src/chams/shaders/catalog.lua         все 9 логических шейдеров и их приоритеты
src/chams/shaders/pool.lua            пул на 8 физических ShaderJob
src/chams/shaders/glow.lua            пять FFP-совместимых ps_2_0
src/chams/shaders/neon.lua            vs_3_0 + ps_3_0: Caramel/Neon core и hologram
src/chams/shaders/crystal.lua         ps_3_0 Crystal glass
src/chams/shaders/aura.lua            ps_3_0 оболочки Neon
src/chams/shaders/shell.lua           геометрия оболочки #4368
src/chams/shaders/glyph.lua           clip-space глиф Crystal aura (24 вершины)
src/chams/materials/index.lua         создание материалов и блока статистики
src/chams/materials/glow.lua          FFP glow, solid/opaque, fallback
src/chams/materials/neon.lua          очередь кастомного ядра Caramel/Neon
src/chams/materials/crystal.lua       очередь Crystal glass
src/chams/effects/block_aura.lua      цвет к оболочкам и postprocess Neon
src/chams/effects/crystal_aura.lua    три орбитальных кристалла вокруг машины
src/chams/effects/echo.lua            захват машин, история lateral, горизонтальный сдвиг
src/chams/effects/player.lua          anchor/постпроцесс-координатор машины
```

Направление зависимостей: `main → categories + runtime`; `runtime → ui,
settings, shaders.catalog, report, materials, effects, pipeline`; `pipeline`
вызывает материалы и ранние хуки эффектов; эффекты используют шейдеры и
`block_color`. Циклов require нет. Категории — чистые данные: id, материалы,
дефолты, описание extras, targets.

281 подписка `on_geometry`. Категории: `blocks`, `player`, `road` (по
умолчанию выключена), `scenery`, `squid`. Индексы целей — факты этой сборки
Audiosurf, не API.

## 2. API 10, который здесь важен

- `tw.dx.object3d_ch(group,index):on_geometry(fn)` — вызывается до отсечения
  движком. `on_postprocess(fn)` — после основного draw.
- `state:shader_pair(vs_job, ps_job, options)` — заменяет материал draw.
  `options.transforms=0` даёт живые WORLD/VIEW/PROJECTION в vertex c0..c11.
  `options.vertex/pixel` передают числовые константы; таблицу можно
  переиспользовать, хост копирует значения на момент запроса.
- `state:set_postprocess_data(value)` в `on_geometry` привязывает Lua-таблицу
  к конкретному будущему draw. `state:postprocess_data()` в `on_postprocess`
  возвращает её. Для блоков это `{r,g,b}`; для машины — `{ax,ay,az,view}`
  (текущий экранный anchor и плоская View-матрица).
- `state:draw_effect(effect_vertices)` рисует треугольный список (до 3072
  вершин на массив), depth-test включён и read-only. В `on_postprocess`
  разрешены только blend/cull render states.
- `state:capture_mesh("overlay")` / `state:draw_captured()` — overlay-захват
  обычных `3D ObjectData` машины (`XYZ|NORMAL|TEX1` или `TEX3`).
  `state:captured_world(out)` — дешёвая проверка, что captured mesh есть у
  текущего draw. Echo не подставляет старые World: рисует захваченный меш в
  ТЕКУЩЕЙ позе и сдвигает его только по горизонтали.
- `tw.dx.compile_shader(source,{profile=...})` — async. Один скрипт может
  держать не больше 8 `ShaderJob`; `job:poll()` → pending/ready/failed,
  `job:cancel()` освобождает handle.

## 3. Шейдеры и пул

`shaders/catalog.lua` — единственное место регистрации логических шейдеров.
Порядок/профили/приоритеты сохранены из 0.11.1:

- `flat`, `modulate`, `modulate2x`, `modulate4x`, `subtract` — `ps_2_0`;
  приоритет 80, у `modulate4x` — 20;
- `neon_vs` — `vs_3_0`, 90; `neon_ps` — `ps_3_0`, 85;
- `aura_shell` — `ps_3_0`, 85; `crystal_ps` — `ps_3_0`, 90.

`shaders/pool.lua` раздаёт эти 9 логических задач поверх физического лимита 8.
Каждый тик: `begin_tick`, модули запрашивают нужные роли, `update` опрашивает
pending, сортирует wanted по priority/свежести запроса, отменяет всё вне
keep (eviction) и компилирует недостающее, пока resident < 8. Немедленный
отказ `compile_shader` обратим и повторяется на следующем тике; async
`failed` — постоянная ошибка конкретного job. `snapshot()` уходит в
`diagnostics.json.shader_pool` (wanted/ready/pending/resident/limit/starved/
evictions/resident_names/state/failed/last_error).

Типичный набор Neon-блоки + Crystal-машина + эхо: wanted=9, resident=8,
starved=1. В памяти остаются пять FFP кроме `modulate4x` + все четыре
кастомных job. Это аппаратный предел API, а не ошибка. Статус вкладки
показывает active/wanted и cached/8.

## 4. Материалы

### Общий glow — `materials/glow.lua`

Пять FFP-совместимых вариантов подбираются по `state:texture_stage(0)`.
`c0 = tint.rgb, brightness`, `c1.x = opacity`; alpha
SRCALPHA/INVSRCALPHA, ADD, stock ZENABLE/ZWRITEENABLE.

- `ghost` (Translucent glow) — обычный alpha-blended glow.
- `solid` (Solid glow) — если игра нарисовала поверхность непрозрачной,
  оставить stock blend/depth и заменить только цвет. Изначально прозрачные
  collectibles/transition blocks остаются translucent.
- при opacity >= 0.999 blending не нужен; stock state сохраняется.
- неизвестный COLOROP не ломает поверхность: используется MODULATE-fallback;
  счётчик и первый пример лежат в `diagnostics.materials`.

`keep_stock()` и `draw()` — только material logic; `pipeline.lua` лишь
вызывает их. Ошибки `state:*` пишутся один раз в `report` с ключом
`glow.shader/constants/blend/stock_blend`.

### Caramel и Neon core — `materials/neon.lua`

Логические материалы `neon` (UI: **Caramel**) и `aura` (UI: **Neon**) делят
одно непрозрачное плазменное ядро `neon_vs + neon_ps`. Цвет для Caramel
берётся из `tw.vector_ch("StartGroup",1536)` (`FetchColorByID_NoParameter`);
для Neon его заранее привязывает `block_aura`. В pixel c0 — цвет/brightness,
c1.x — opacity, c2.x — время анимации. Для `shader_pair` нужен индексированный
треугольный поток `XYZ|NORMAL|TEX1`; валидные RenderCommon-индексы лежат в
`categories/blocks.lua.neon_geometry`. Невалидная геометрия или отсутствие
пары дают обычный FFP-fallback; после успешной пары ставится обычный
SRCALPHA/INVSRCALPHA blend с сохранением depth write (нужен дороге).

### Crystal glass — `materials/crystal.lua` + `shaders/crystal.lua`

Материал machine-only: `neon_vs + crystal_ps`, tint/brightness, opacity как
плотность стекла, время в c2.x. Blend SRCALPHA/INVSRCALPHA; ZWRITEENABLE=0,
чтобы стекло не скрывало прозрачные детали машины. Если пара не готова или
отвергнута — обычный FFP-fallback. Геометрия здесь не проверяется: материал
работает на всех трёх типах целей PlayerCar/RenderCommon.

## 5. Эффекты

### Neon halo — `effects/block_aura.lua`

После draw блока #4339 с geometry #4368 (RenderCommon) `on_postprocess`
рисует два слоя треугольной оболочки #4368: инфляция 0.060/0.190 по
нормалям через `neon_vs` (`ShellStyle.x`), additive ONE/ONE, шейдер
`aura_shell` с power 1.50/1.20 и hot_mix .55/.30. Живой цвет блока
`{r,g,b}` привязывается `set_postprocess_data` в early `on_geometry` и
читается `postprocess_data()` в late callback. Без цвета — белый fallback и
`color_missing`; оболочки рисуются только при готовых `neon_vs` и `aura_shell`.
`BlockAura.request` просит `aura_shell`; пара core запрашивается материалом
Neon.

### Crystal aura — `effects/crystal_aura.lua` + `shaders/glyph.lua`

При `material=="crystal"` и `crystal_halo` после машины рисуются 3
маленьких гранёных кристалла вокруг текущего projected anchor. Это тот же
`neon_vs + neon_ps` в hologram-режиме, additive ONE/ONE, `draw_effect` на
24-вершинном clip-space glyph (half-size .075/.045). Орбита 1.35 rad/s,
пульсация 2.1 Hz. Hologram constants и identity-матрицы формируются в
`holo_options`. Отдельный `glyph.lua` используется только этим эффектом;
эхо его больше не использует.

### Holographic echo — `effects/echo.lua` + `effects/player.lua`

Каждая цель player получает `on_postprocess` (уникальные group#index). В
`on_geometry` при echo включённом и main-pass вызывается
`state:capture_mesh("overlay")`; при echo или Crystal aura также считается
текущий экранный anchor (WORLD/VIEW/PROJECTION, origin 0,0,0) и кладётся
`{ax,ay,az,view}`. `player.lua` раз в кадр (первый валидный callback) делает
`echo.prepare`, затем раздаёт additive state и вызывает эффекты. Halo — только
на первом callback, echo-копии — на каждом callback части.

История echo хранит только `{lateral}` (в 0.12.0 удалён старый мёртвый
мир-координатный путь и его телеметрия). Раз в `echo_interval` (0.03–0.30 с)
добавляется текущий `PlayerLateralOffset`; хранится `echo_count + 1` значений,
рисуются все, кроме нового. `delta = current_lateral - sampled_lateral`.
Строка 0 `PlayerCar::PlayerCarMotionCopy` (#138) — мировой X-базис машины;
он умножается на текущую View и даёт view-space сдвиг на единицу lateral
(в прошлом замере ≈ `(-0.8463, 0.0004, 0.0015)`). Сдвиг `delta * axis`
передаётся в `ShellStyle.yzw`; `neon_vs` прибавляет его к `view_pos` ПОСЛЕ
текущего World×View. Никакие старые World не подставляются, поэтому
продольная позиция, наклон и модель совпадают с живой машиной, а задержка
есть только у горизонтали. Знак `current - sampled` и near-suppression
подтверждены пользователем в 0.11.1.

При `|delta| < 0.08` копия пропускается (`near_skipped`), до 0.22 яркость
линейно нарастает. Возраст задаёт `echo_fade^(age-1)`. `holo_params`:
c0=rgb+brightness, c1.x=strength (.55+.45*opacity), c1.z=1 → hologram-ветка
neon_ps. `echo_options` использует `transforms=0` и `draw_captured()`, поэтому
текущие W/V/P остаются исходного draw. `captured_world` проверяет наличие
захвата; ошибки идут в `report` (`echo.capture/shader/draw/lateral/shift`).
При смене interval, выключении echo или уходе из `ready` история очищается;
при паузе `tw.on_state` сбрасывает также recorded frame.

## 6. Настройки и UI

`settings.json`, schema **4** — формат файла и имена полей не менялись.
`Settings.load(defs,stored)` (top-level) читает defaults/миграцию; mutation
живёт только в памяти UI. Сохраняется по committed изменению любого контроля.

- общие поля категории: `enabled, tint, opacity, brightness, material`;
- materials объявлены в `categories/blocks.lua` и `player_ships.lua`;
- player extras описаны в `player_ships.lua.extras` один раз: `echo_enabled`
  (toggle, default true), `echo_count` (number 1..12, 5),
  `echo_interval` (slider .03...30, .08), `echo_fade` (slider .20...95,
  .62), `crystal_halo` (toggle, true). `ui.lua` строит controls, refresh и
  save из этих descriptor'ов; `settings.lua` нормализует значения.

Старые schema<4: глобальные `enabled/tint/opacity/brightness` становятся
стартом всех категорий, затем применяется `categories[id]`; `blocks_solid`
намеренно не мигрирует. Старые отсутствующие material/extras получают defaults.
Контролов 27; ярлыки латиницей (шрифт overlay не рисует кириллицу).

`ui.effective()` — снимок живых параметров для diagnostics. `UI.status_text()`
формирует только текст статуса Shader pool.

## 7. Диагностика — version 21

`<game>/engine/TweakerStuff/ScriptData/chams/diagnostics.json` пишется
каждые 120 тиков (раньше — только после первого custom material draw и с
десятками полей-зондов). Текущая структура компактная:

```json
{
  "version": 21,
  "frame": 120,
  "settings": { "blocks": {"enabled": true, "material": "neon", "opacity": 0.55,
                "brightness": 1.8, "tint_r": 1, "tint_g": 1, "tint_b": 1},
                "player": {"echo_enabled": true, "echo_count": 5, "crystal_halo": true},
                "...": "по категории" },
  "shader_pool": { "limit": 8, "wanted": 9, "resident": 8, "starved": 1,
                   "resident_names": ["..."], "failed": [], "...": "..." },
  "materials": {
    "applied": { "blocks": {"neon": 1}, "player": {"crystal": 1} },
    "unknown_ops": {}, "first_unknown": "",
    "neon_queued": 0, "neon_fallback": 0,
    "crystal_queued": 0, "crystal_fallback": 0
  },
  "effects": {
    "player": { "post_calls": 0, "anchor_missing": 0 },
    "block_aura": { "attach_calls": 0, "attached": 0, "post_calls": 0,
                    "layers_drawn": 0, "color_missing": 0 },
    "crystal_aura": { "draws": 0 },
    "echo": { "samples": 0, "history": 0, "draws": 0, "capture_requests": 0,
              "mesh_missing": 0, "near_skipped": 0,
              "view_shift_unit": [0,0,0], "shift_error": "" }
  },
  "issues": { "echo.shift": "Horizontal echo shift unavailable: ..." }
}
```

`issues` — first occurrence каждого ключа: строка попадает и в
диагностику, и один раз в log/Scripts tab (`tw.error` для HLSL compile
failed, `tw.warn` для остальных). Если проблема исчезла, историческая запись
остаётся; текущее состояние echo видно через `echo.shift_error` и счётчики.
Повторно предупреждение не спамит. `shader_pool.failed` содержит async
ошибки компиляции. Поля старых зондов (`trace`, `geometry_by_target`,
`stock_state`, `echo_last_*`, `echo_offset_*`, `echo_anchor_ranges`,
`echo_last_ring`, `echo_world_skipped`, `echo_shader_skipped`,
`jobs_used`, `passes_by_category`, `player_post_calls`, `block_color_samples`,
`aura_*` debug-серии прежних форм) удалены. Runtime больше не содержит
мёртвого `on_player_postprocess` с clip-space глифом.

Нормальная задача без ошибок: `issues={}`, `materials.neon_fallback=0`,
`materials.crystal_fallback=0`, `effects.echo.mesh_missing=0`,
`effects.crystal_aura.draws>0` при включённой ауре. Для Neon + Crystal +
echo после компиляции ожидается `shader_pool.wanted=9`, `resident=8`,
`starved=1`, `modulate4x` вне resident, `effects.echo.draws>0`,
`effects.block_aura.layers_drawn>0`.

## 8. Проверка

- Сборка: `twllink --json` → success, 0 errors, 0 warnings, 29 modules.
- Установка: `twllink --install --game <local.game> --json`; SHA-256
  `build/chams.lua` и установленного `chams.lua` совпали (см. выше).
- Offline HLSL: `.scratch/compile_neon.py` (vs_3_0 + ps_3_0),
  `.scratch/compile_api10_shaders.py` (все FFP ops).
- Lupa mock: `.scratch/mock_test_modules.py` — 27 контролов, 281 регистрация,
  дефолты/независимость категорий, ghost/solid/Neon/Crystal, aura, echo,
  near fade, 9/8 pool, diagnostics v21, settings save, state reset;
  `.scratch/mock_test_migration.py` — schema3 → 4.
- В игре 0.12.0 ожидает проверки пользователем: включить сохранённый Crystal
  + echo (и при желании Neon aura), убедиться, что визуал и настройки как в
  0.11.1, затем прочитать свежий diagnostics.json.

## 9. Правила, чтобы не наступить на старые грабли

- `state:set_postprocess_data` — правильная связь early → late draw. Не
  возвращать FIFO/aabb-угадывание: старый подход давал плавающие цвета.
- FFP ghost на блоках оставляет stock Z-write до дороги; не форсировать
  ZWRITEENABLE=0 для блоков.
- Caramel id `neon`, Neon id `aura` — исторические имена в settings; UI
  labels: Caramel / Neon.
- Echo: не возвращать сохранённые старые World или clip-space глиф; только
  текущий захваченный меш + view-space horizontal offset. Знак
  `current - sampled`; при совпадении near-suppression обязателен.
- `neon_vs` `ShellStyle.x` — инфляция оболочек; `yzw` — только echo-сдвиг.
  Не путать: echo_options transforms=0, а у glyph/halo передаются identity
  matrices в c0..c11.
- Физический лимит 8 ShaderJob не обходится; пул даёт больше логических
  определений за счёт eviction и пересборки.
- При изменении полей diagnostics поднимать version (сейчас 21) и обновлять
  mock assertions. Старые скрипты-пробы в `.scratch` — архив, не source of truth.
