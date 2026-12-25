-- whip_voice hearing tests (plain Lua 5.4, no game): lua54 tests/hearing/run.lua
--   Runs server/audibility.lua and server/hearing.lua in a stand-in game: players walk, drive, change range, world and
--   microphone, leave and come back, in crowds past and under the voice limit. After every pass:
--     * who hears whom is what `rule` below says: server/audibility.lua's rule, written out plainly, every pair of
--       players compared;
--     * every player was told exactly that: the voices they hear, who may hear them, and the crowd's quality.
--   And a crowd standing still sends nothing.

local root = (arg[0]:gsub('[\\/][^\\/]*$', '')) .. '/../..'
local failures, passes = 0, 0
local function check(ok, what)
    if ok then passes = passes + 1 else
        failures = failures + 1
        if failures <= 20 then print('    FAIL ' .. what) end
    end
end

Config = { MaxVoices = 100, Ranges = { whisper = 3.0, normal = 8.0, shout = 20.0 },
    CrowdQuality = { { listeners = 10, bitrateKbps = 40 }, { listeners = 20, bitrateKbps = 24 } } }

-- ---- the stand-in game ----

local P, now, timers, sends = {}, 0, {}, 0
local hears, allows = {}, {}      -- what each player's page has been told: [src][id] = true, [src] = { ids, kbps }

Voice = { players = {}, loaded = {}, dead = {}, rangeOf = function(s) return P[s].range end, fxOf = function() end }
Lines = { byId = {} }
function GetPlayerPed(s) return s end
function GetEntityCoords(s) return P[s] end
function GetPlayerRoutingBucket(s) return P[s].bucket end
function GetGameTimer() return now end
function CreateThread() end
function SetTimeout(_, fn) timers[#timers + 1] = fn end
function TriggerClientEvent(name, to, a, kbps)
    sends = sends + 1
    if name == 'whip_voice:client:hear' then
        hears[to] = hears[to] or {}
        for _, id in ipairs(a.remove) do hears[to][id] = nil end
        for _, e in ipairs(a.add) do hears[to][e.id] = true end
    elseif name == 'whip_voice:client:allow' then
        allows[to] = { ids = {}, kbps = kbps }
        for _, id in ipairs(a) do allows[to].ids[id] = true end
    end
end

local hearing
local function start(cap)
    P, now, hears, allows = {}, 0, {}, {}
    Voice.players, Voice.loaded, Voice.dead = {}, {}, {}
    Config.MaxVoices = cap
    assert(loadfile(root .. '/server/audibility.lua'))()
    assert(loadfile(root .. '/server/hearing.lua'))()
    hearing = Hearing
end
local function pass(ms)
    now = now + ms
    hearing.now()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
end

local made = 0
local function join(src, p)
    made = made + 1
    p.id = 'id' .. made
    P[src] = p
    Voice.players[src] = { identity = p.id, joined = false, speaking = p.mic }
    Voice.loaded[src] = true
end

-- ---- the rule, plainly ----

local function far(a, b) return ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) ^ 0.5 end

local memory                      -- { hears = [listener][speaker] = true or since, was = [listener][speaker] = metres, at }
local function rule()
    local dt = memory.at and math.max(0.05, (now - memory.at) / 1000)
    local all, was = {}, {}
    -- Pairs looked at: a square apart at most, or connected, or a voice that carries further than Config.Ranges.
    local size = 0
    for s, S in pairs(P) do
        local v = Voice.players[s]
        if v.joined and v.speaking and S.range <= 20 then size = math.max(size, S.range) end
    end
    size = size + Audibility.MARGIN + Audibility.AHEAD
    local function apart(a, b) return math.abs(a // size - b // size) end
    for l, L in pairs(P) do
        if Voice.players[l].joined then
            local had, list = memory.hears[l] or {}, {}
            was[l] = {}
            for s, S in pairs(P) do
                local v = Voice.players[s]
                if s ~= l and v.joined and v.speaking and S.bucket == L.bucket
                    and (had[s] or S.range > 20 or (apart(L.x, S.x) <= 1 and apart(L.y, S.y) <= 1)) then
                    local d = far(L, S)
                    was[l][s] = d
                    local before = memory.was[l] and memory.was[l][s]
                    local closing = dt and before and math.max(0, (before - d) / dt) or 0
                    local val
                    if d <= S.range + Audibility.MARGIN + closing * Audibility.LEAD then
                        val = true
                    elseif had[s] then
                        local since = had[s] == true and now or had[s]
                        val = now - since < Audibility.HOLD_MS and since or nil
                    end
                    if val then list[#list + 1] = { s = s, key = had[s] and d - Audibility.STAY or d, val = val } end
                end
            end
            table.sort(list, function(a, b) return a.key < b.key end)
            all[l] = {}
            for i = 1, math.min(#list, Audibility.CAP) do all[l][list[i].s] = list[i].val end
        end
    end
    memory = { hears = all, was = was, at = now }
end

-- ---- play ----

local function same(told, want)
    for id in pairs(want) do if not told[id] then return false end end
    for id in pairs(told) do if not want[id] then return false end end
    return true
end

local kbps = {}
--- The crowd's quality changes with some slack, so it is worked out as often as the code does: each pass, and when
--- someone leaves.
local function quality()
    for s in pairs(P) do
        local n = 0
        for _, set in pairs(memory.hears) do if set[s] then n = n + 1 end end
        kbps[s] = Audibility.crowdKbps(n, kbps[s])
    end
end
local function compare(where)
    local listeners = {}
    for l, set in pairs(memory.hears) do
        local want = {}
        for s in pairs(set) do
            want[P[s].id] = true
            listeners[s] = listeners[s] or {}
            listeners[s][P[l].id] = true
        end
        check(same(hears[l] or {}, want), ('%s: player %d hears whom the rule says'):format(where, l))
    end
    quality()
    for s in pairs(P) do
        local told = allows[s] or { ids = {} }
        check(same(told.ids, listeners[s] or {}) and told.kbps == kbps[s], ('%s: player %d was told who may hear them'):format(where, s))
    end
end

local connected = 0
for seed = 1, 24 do
    math.randomseed(seed)
    local span = ({ 15, 40, 90 })[seed % 3 + 1]
    start(({ 3, 8, 20, 100 })[seed % 4 + 1])
    memory, kbps = { hears = {}, was = {} }, {}
    local function newcomer()
        return { x = math.random() * span, y = math.random() * span, z = 30.0, range = 8.0, bucket = math.random() < 0.1 and 7 or 0,
            vx = 0.0, vy = 0.0, car = math.random() < 0.15, mic = math.random() < 0.9, wait = math.random(0, 3) }
    end
    for src = 1, 15 + math.random(35) do join(src, newcomer()) end
    for n = 1, 60 do
        local ms = ({ 250, 250, 260, 100, 900 })[math.random(5)]
        for src, p in pairs(P) do
            if p.wait then
                p.wait = p.wait > 0 and p.wait - 1 or nil
                Voice.players[src].joined = p.wait == nil
            end
            if math.random() < 0.08 then
                local v, a = math.random() * (p.car and 60 or 4), math.random() * 6.283
                p.vx, p.vy = v * math.cos(a), v * math.sin(a)
            elseif math.random() < 0.3 and (p.x < 0 or p.y < 0 or p.x > span or p.y > span) then
                p.vx, p.vy = (span / 2 - p.x) / 5, (span / 2 - p.y) / 5
            end
            p.x, p.y = p.x + p.vx * ms / 1000, p.y + p.vy * ms / 1000
            local roll = math.random(1000)
            if roll <= 20 then p.range = ({ 3.0, 8.0, 20.0, 48.0 })[math.random(4)]     -- (48: a megaphone)
            elseif roll <= 30 then p.bucket = 7 - p.bucket
            elseif roll <= 50 then Voice.players[src].speaking = not Voice.players[src].speaking
            elseif roll <= 58 then
                -- Gone: everyone lets go now. They come back as someone new.
                Voice.players[src] = nil
                hearing.drop(src, p.id)
                for l, told in pairs(hears) do check(not told[p.id], ('seed %d: player %d let go of one who left'):format(seed, l)) end
                hears[src], allows[src], memory.hears[src], memory.was[src], kbps[src] = nil, nil, nil, nil, nil
                for _, set in pairs(memory.hears) do set[src] = nil end
                for _, set in pairs(memory.was) do set[src] = nil end
                quality()
                join(src, newcomer())
                P[src].wait = P[src].wait + 1
            end
        end
        pass(ms)
        rule()
        for _, set in pairs(memory.hears) do for _ in pairs(set) do connected = connected + 1 end end
        compare(('seed %d pass %d'):format(seed, n))
    end
end
check(connected > 100000, 'enough was compared: ' .. connected .. ' voices')

-- A crowd standing still, over the limit
start(20)
for src = 1, 80 do
    join(src, { x = math.random() * 15, y = math.random() * 15, z = 30.0, range = 8.0, bucket = 0, mic = true })
    Voice.players[src].joined = true
end
for _ = 1, 4 do pass(250) end
sends = 0
for _ = 1, 10 do pass(250) end
check(sends == 0, 'a crowd standing still sends nothing (' .. sends .. ')')

print(('%d passed, %d failed'):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
