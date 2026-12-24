-- Persistent player geometry for the instanced echo.
--
-- Each model manifest entry is one bake chunk: every geometry draw listed in
-- it is copied from its loaded Quest3D group while its live World matrix is
-- available, then the parts are baked into one reusable mesh. A chunk becomes
-- drawable from its root part's postprocess callback.
--
-- There is one active PlayerCar_* model at a time. Switching models releases
-- its baked handles (script-owned CPU copies survive group unload otherwise).
-- Shared RenderCommon player attachments are separate chunks and require no
-- PlayerCar group to be active.

local dx = tw.dx
local manifest = require("chams.effects.echo_models")

-- Each Boomer model has exactly one RenderingClone? channel. It is 0 while
-- Do_Render draws the primary car and 1 while Do_RenderClone draws its twin.
local clone_flags = {
    playercar_boomer = tw.float_ch("PlayerCar_Boomer", 300),
    playercar_boomer2 = tw.float_ch("PlayerCar_Boomer2", 493),
}

local BakedEcho = {}

function BakedEcho.new(env)
    local report = env.report
    local clock = env.clock
    local effects = env.data.effects or {}
    env.data.effects = effects
    local stats = effects.baked_echo or {}
    effects.baked_echo = stats
    stats.active_model = stats.active_model or ""
    stats.chunks_built = 0
    stats.chunks_total = 0
    stats.baked_chunks = 0
    stats.fallback_chunks = 0
    stats.fallback_parts = 0
    stats.attachments_built = 0
    stats.parts_baked = 0
    stats.vertices = 0
    stats.triangles = 0
    stats.builds = stats.builds or 0
    stats.build_failures = stats.build_failures or 0
    stats.root_reselections = stats.root_reselections or 0
    stats.releases = stats.releases or 0
    stats.max_collected = stats.max_collected or 0

    local all_chunks = {}
    local models = {}
    local index = {}
    local active_model = nil

    local function lookup_slot(target_group, target_index)
        local by_group = index[target_group]
        if by_group == nil then
            by_group = {}
            index[target_group] = by_group
        end
        local by_target = by_group[target_index]
        if by_target == nil then
            by_target = {}
            by_group[target_index] = by_target
        end
        return by_target
    end

    local function make_chunk(spec, model)
        local chunk = {
            spec = spec,
            model = model,
            entries = {},
            poses = {},
            seen = {},
            mesh = nil,
            part_meshes = {},
            fallback = false,
            built_frame = nil,
            failed = false,
            collecting_frame = nil,
            collected = 0,
            drawn_instances = {},
            vertices = 0,
            triangles = 0,
        }
        local root_index = nil
        for i, part in ipairs(spec.parts) do
            local target_group = model and model or "rendercommon"
            local entry = {
                chunk = chunk,
                index = i,
                target_group = target_group,
                geometry_index = part[2],
                drawn_instances = {},
            }
            chunk.entries[i] = entry
            chunk.poses[i] = {}
            local by_target = lookup_slot(target_group, part[1])
            by_target[part[2]] = entry
            if part[1] == spec.root[1] and part[2] == spec.root[2] then root_index = i end
        end
        assert(root_index ~= nil, "echo manifest root is not in parts: " .. tostring(spec.id))
        chunk.root_index = root_index
        all_chunks[#all_chunks + 1] = chunk
        return chunk
    end

    for model_key, specs in pairs(manifest.models) do
        local list = {}
        for _, spec in ipairs(specs) do
            list[#list + 1] = make_chunk(spec, model_key)
        end
        models[model_key] = list
    end
    for _, spec in ipairs(manifest.attachments) do
        make_chunk(spec, nil)
    end

    local function reset_chunk(chunk)
        chunk.collecting_frame = nil
        chunk.collected = 0
        chunk.drawn_instances = {}
        for i = 1, #chunk.entries do chunk.entries[i].drawn_instances = {} end
        for i = 1, #chunk.seen do chunk.seen[i] = nil end
    end

    local function refresh_stats()
        local built, baked, fallback, fallback_parts, attachments = 0, 0, 0, 0, 0
        local parts, vertices, triangles = 0, 0, 0
        local function add(chunk)
            built = built + 1
            parts = parts + #chunk.entries
            vertices = vertices + chunk.vertices
            triangles = triangles + chunk.triangles
            if chunk.fallback then
                fallback = fallback + 1
                fallback_parts = fallback_parts + #chunk.entries
            else
                baked = baked + 1
            end
        end
        if active_model ~= nil then
            for _, chunk in ipairs(models[active_model]) do
                if chunk.mesh ~= nil or chunk.fallback then add(chunk) end
            end
        end
        for _, chunk in ipairs(all_chunks) do
            if chunk.model == nil and (chunk.mesh ~= nil or chunk.fallback) then
                attachments = attachments + 1
                add(chunk)
            end
        end
        stats.chunks_built = built
        stats.baked_chunks = baked
        stats.fallback_chunks = fallback
        stats.fallback_parts = fallback_parts
        stats.attachments_built = attachments
        stats.parts_baked = parts
        stats.vertices = vertices
        stats.triangles = triangles
    end

    local function release_all()
        for _, chunk in ipairs(all_chunks) do
            if chunk.mesh ~= nil then
                chunk.mesh:release()
                stats.releases = stats.releases + 1
            end
            for _, mesh in pairs(chunk.part_meshes) do
                mesh:release()
                stats.releases = stats.releases + 1
            end
            chunk.mesh = nil
            chunk.part_meshes = {}
            chunk.fallback = false
            chunk.built_frame = nil
            chunk.vertices = 0
            chunk.triangles = 0
            chunk.failed = false
            reset_chunk(chunk)
        end
        refresh_stats()
    end

    local function switch_model(model_key)
        if active_model == model_key then return end
        release_all()
        active_model = model_key
        stats.active_model = model_key
        stats.chunks_total = #models[model_key]
    end

    local function lookup(target_group, target_index, geometry_group, geometry_index)
        local group = string.lower(tostring(target_group or ""))
        local by_group = index[group]
        if by_group == nil then return nil end
        local by_target = by_group[target_index]
        if by_target == nil then return nil end
        local entry = by_target[geometry_index]
        if entry == nil then return nil end
        entry.geometry_group = geometry_group
        if entry.chunk.model ~= nil then
            switch_model(entry.chunk.model)
        end
        return entry
    end

    local function instance_for(target_group)
        local key = string.lower(tostring(target_group or ""))
        local flag = clone_flags[key]
        if flag == nil then return 0 end
        local ok, value = pcall(flag.get, flag)
        if ok and type(value) == "number" and value > 0.5 then return 1 end
        return 0
    end

    local function is_ready(entry)
        local chunk = entry.chunk
        return chunk.built_frame ~= nil and chunk.built_frame < clock.frame
    end

    local function needs_capture(entry)
        local chunk = entry.chunk
        return chunk.built_frame == nil and not chunk.failed
    end

    local function is_root(entry)
        local chunk = entry.chunk
        return chunk.fallback or entry.index == chunk.root_index
    end

    local function fail_build(chunk, key, what, result)
        chunk.failed = true
        chunk.collected = 0
        stats.build_failures = stats.build_failures + 1
        report:fail(key, what, result)
    end

    local function build_chunk(chunk)
        local spec = chunk.spec
        local inputs = {}
        local ok = true
        for i, entry in ipairs(chunk.entries) do
            local mesh, status = dx.copy_mesh(entry.geometry_group, entry.geometry_index)
            if mesh == nil then
                fail_build(chunk, "echo.bake.source",
                    "copy " .. spec.id .. " geometry #" .. tostring(entry.geometry_index), status)
                ok = false
                break
            end
            inputs[i] = { mesh = mesh, world = chunk.poses[i] }
        end

        if not ok then
            for _, input in ipairs(inputs) do input.mesh:release() end
            return
        end

        local initial_root = chunk.root_index
        local baked, status = dx.bake_mesh(inputs, initial_root)
        if baked == nil then
            -- A degenerate root matrix is one possible reason the native
            -- builder rejects an otherwise valid chunk. Every part can be a
            -- root, so try the remaining ones before giving up on merging.
            for i = 1, #inputs do
                if i ~= initial_root then
                    local candidate, candidate_status = dx.bake_mesh(inputs, i)
                    if candidate ~= nil then
                        baked, status = candidate, candidate_status
                        chunk.root_index = i
                        stats.root_reselections = stats.root_reselections + 1
                        break
                    end
                end
            end
        end

        if baked ~= nil then
            for _, input in ipairs(inputs) do input.mesh:release() end
            chunk.mesh = baked
            chunk.fallback = false
            chunk.built_frame = clock.frame
            chunk.failed = false
            local info = baked:info()
            if info ~= nil then
                chunk.vertices = info.vertices or 0
                chunk.triangles = info.triangles or 0
            end
            stats.builds = stats.builds + 1
            refresh_stats()
            return
        end

        -- The native builder rejected every root. The copied meshes are
        -- already drawable in their source part-local spaces; keep them and
        -- render each from its own callback instead of leaving no echo at all.
        chunk.fallback = true
        chunk.part_meshes = {}
        chunk.vertices, chunk.triangles = 0, 0
        for i, input in ipairs(inputs) do
            chunk.part_meshes[i] = input.mesh
            local info = input.mesh:info()
            if info ~= nil then
                chunk.vertices = chunk.vertices + (info.vertices or 0)
                chunk.triangles = chunk.triangles + (info.triangles or 0)
            end
        end
        chunk.mesh = nil
        chunk.built_frame = clock.frame
        chunk.failed = false
        stats.builds = stats.builds + 1
        stats.build_failures = stats.build_failures + 1
        report:issue("echo.bake", string.format(
            "%s: merged bake unavailable (HRESULT %s); using per-part instanced copies",
            spec.id, tostring(status)), false)
        refresh_stats()
    end

    local function observe(state, entry)
        local chunk = entry.chunk
        if chunk.mesh ~= nil or chunk.fallback or chunk.failed then return end
        if chunk.collecting_frame ~= clock.frame then
            chunk.collecting_frame = clock.frame
            chunk.collected = 0
        end

        local pose = chunk.poses[entry.index]
        if chunk.seen[entry.index] == chunk.collecting_frame then return end
        if not state:captured_world(pose) then return end
        chunk.seen[entry.index] = chunk.collecting_frame
        chunk.collected = chunk.collected + 1
        if chunk.collected > stats.max_collected then
            stats.max_collected = chunk.collected
        end
        if chunk.collected == #chunk.entries then
            build_chunk(chunk)
        end
    end

    local function draw(state, entry, echo, instance)
        local chunk = entry.chunk
        if chunk.built_frame == nil or chunk.built_frame >= clock.frame then
            return
        end
        if chunk.mesh ~= nil then
            if entry.index ~= chunk.root_index then return end
            if chunk.drawn_instances[instance] == clock.frame then return end
            chunk.drawn_instances[instance] = clock.frame
            echo.draw_baked(state, chunk.mesh, instance)
        elseif chunk.fallback and chunk.part_meshes[entry.index] ~= nil then
            if entry.drawn_instances[instance] == clock.frame then return end
            entry.drawn_instances[instance] = clock.frame
            echo.draw_baked(state, chunk.part_meshes[entry.index], instance)
        end
    end

    local function reset()
        for _, chunk in ipairs(all_chunks) do
            chunk.failed = false
            reset_chunk(chunk)
        end
    end

    return {
        lookup = lookup,
        instance_for = instance_for,
        needs_capture = needs_capture,
        is_root = is_root,
        is_ready = is_ready,
        observe = observe,
        draw = draw,
        reset = reset,
    }
end

return BakedEcho
