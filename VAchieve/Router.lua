-------------------------------------------------------------------------------
-- VAchieve Router
--
-- Turns the open steps in scope into the fastest order to do them from where
-- you are standing right now. Runs as a coroutine with a per-frame time budget
-- so it never causes a hitch.
--
-- Model: open-path asymmetric TSP. Each step is a node with an ENTRY point
-- (the sub-step you're on) and an EXIT point (its last sub-step), so
-- multi-point chains are costed correctly. Edge cost = travel seconds from
-- exit(i) to entry(j) using the zone's travel speed, +penalty for caves and
-- other continents.
--
-- Pipeline:
--   1. "Up now" steps (rare/event spotted, active POI) go first.
--   2. n <= 9: exact branch-and-bound.
--      else: best of nearest-neighbour and farthest-insertion seeds,
--      then 2-opt + Or-opt (segments 1-3, both orientations, O(1) deltas via
--      prefix sums), then iterated local search with double-bridge kicks.
--   3. Hysteresis: keep the current target unless switching saves a
--      meaningful amount (no flip-flopping between two close points).
--   4. Report total ETA and savings vs. the guide's original order.
-------------------------------------------------------------------------------
local _, varuz = ...
local CreateFrame, C_Timer = varuz.PerfScope("VAchieve Router") -- timed under /varuz perf deep
varuz.VA = varuz.VA or {} -- VAchieve keeps its own table inside Varuz Forever
local ns = varuz.VA

local Router = {}
ns.Router = Router

local sqrt, huge, random, floor, max, min = math.sqrt, math.huge, math.random, math.floor, math.max, math.min
local debugprofilestop = debugprofilestop
local yield = coroutine.yield

local SLICE_MS = 4        -- CPU per frame
local CROSS_CONT = 900    -- seconds penalty: different continent / instance
local UNKNOWN = 60        -- seconds when a position can't be resolved
local HOP = 4             -- mount/land overhead per hop
local INDOOR = 10         -- extra for caves/buildings (no flying last bit)

local sliceStart = 0
local function check()
    if debugprofilestop() - sliceStart > SLICE_MS then yield() end
end

-------------------------------------------------------------------------------
-- Nodes and costs
-------------------------------------------------------------------------------
local function travelSec(from, node)
    local to = node.entry
    if not from or not to then return UNKNOWN end
    if from[1] ~= to[1] then return CROSS_CONT end
    local dx, dy = from[2] - to[2], from[3] - to[3]
    local t = sqrt(dx * dx + dy * dy) / node.speed + HOP
    if node.indoor then t = t + INDOOR end
    return t
end
Router.travelSec = travelSec

local function buildNodes(tasks)
    local nodes = {}
    local defSpeed = ns.db.opts.speed
    for _, t in ipairs(tasks) do
        check() -- task states can be costly after a reset: spread them over frames
        if t.pts and ns:TaskState(t) == "route" then
            local s = ns:Sub(t)
            local st = ns.StopByKey[t.stop]
            local speed = (st and st.speed) or defSpeed
            local entry = ns:PointPos(t.pts[s])
            local prev, exit, inner = entry, entry, 0
            for i = s + 1, #t.pts do
                local pp = ns:PointPos(t.pts[i]) or prev
                local d = ns.Dist(prev, pp)
                inner = inner + (d and d / speed or 20) + 8
                prev, exit = pp, pp or exit
            end
            local kind = ns.KIND[t.kind]
            nodes[#nodes + 1] = {
                task = t, s = s, entry = entry, exit = exit or entry,
                inner = inner, work = t.work or (kind and kind.work) or 15,
                speed = speed, indoor = t.indoor, urgent = ns:IsUrgent(t),
            }
        end
    end
    return nodes
end

-- C[i][j]: seconds from node i's exit (i = 0 is the start) to node j's entry.
-- Between re-plans the steps usually stay the same and only you move, so the
-- table is kept per node set (key) and only row 0, your own, is redone.
local matCache = {}
local function signature(nodes)
    local parts = {tostring(ns.db.opts.speed)}
    for i, nd in ipairs(nodes) do parts[i + 1] = nd.task.id .. ":" .. nd.s end
    return table.concat(parts, ",")
end

local function matrix(nodes, start, key)
    local n = #nodes
    local sig = key and signature(nodes)
    local hit = key and matCache[key]
    if hit and hit.sig == sig then
        local C, row = hit.C, hit.C[0]
        for j = 1, n do row[j] = travelSec(start, nodes[j]) end
        return C
    end
    local C = {}
    for i = 0, n do
        local from = (i == 0) and start or nodes[i].exit
        local row = {}
        for j = 1, n do
            row[j] = (i == j) and 0 or travelSec(from, nodes[j])
        end
        C[i] = row
        if i % 16 == 0 then check() end
    end
    if key then matCache[key] = {sig = sig, C = C} end
    return C
end

local function pathCost(C, r, n)
    local c, prev = 0, 0
    for k = 1, n do
        c = c + C[prev][r[k]]
        prev = r[k]
    end
    return c
end

-------------------------------------------------------------------------------
-- Construction heuristics
-------------------------------------------------------------------------------
local function nearestNeighbour(C, n, fixed)
    local used, r, cur = {}, {}, 0
    if fixed then r[1], used[fixed], cur = fixed, true, fixed end
    for k = #r + 1, n do
        local best, bc, row = nil, huge, C[cur]
        for j = 1, n do
            if not used[j] and row[j] < bc then best, bc = j, row[j] end
        end
        r[k], used[best], cur = best, true, best
    end
    return r
end

local function farthestInsertion(C, n, fixed)
    local r, rest = {}, {}
    if fixed then r[1] = fixed end
    for j = 1, n do if j ~= fixed then rest[#rest + 1] = j end end
    table.sort(rest, function(a, b) return C[0][a] > C[0][b] end)
    local lo = fixed and 2 or 1
    for _, j in ipairs(rest) do
        local bestP, bestD = nil, huge
        for p = lo, #r + 1 do
            local prev = (p == 1) and 0 or r[p - 1]
            local nxt = r[p]
            local d = C[prev][j] + (nxt and (C[j][nxt] - C[prev][nxt]) or 0)
            if d < bestD then bestD, bestP = d, p end
        end
        table.insert(r, bestP, j)
        check()
    end
    return r
end

-- Exact for small n: DFS branch and bound.
--   * each row's neighbours are sorted once (nearest first, so the bound
--     tightens early) instead of building and sorting a list at every node
--   * lower bound: every step not yet visited still has to be entered, at no
--     less than its cheapest way in
--   * the greedy tour is the starting bound
local function exact(C, n, fixed)
    local nbr, minIn = {}, {}
    for i = 0, n do
        local row, l = C[i], {}
        for j = 1, n do if j ~= i then l[#l + 1] = j end end
        table.sort(l, function(a, b) return row[a] < row[b] end)
        nbr[i] = l
    end
    local lb0 = 0
    for j = 1, n do
        local m = huge
        for i = 0, n do
            if i ~= j and C[i][j] < m then m = C[i][j] end
        end
        minIn[j] = m
        lb0 = lb0 + m
    end
    local best = nearestNeighbour(C, n, fixed)
    local bestCost = pathCost(C, best, n)
    local r, used = {}, {}
    local function dfs(k, prev, cost, lb)
        if cost + lb >= bestCost - 1e-6 then return end
        if k > n then
            bestCost = cost
            best = {}
            for i = 1, n do best[i] = r[i] end
            return
        end
        local row, l = C[prev], nbr[prev]
        for m = 1, #l do
            local j = l[m]
            if not used[j] then
                used[j], r[k] = true, j
                dfs(k + 1, j, cost + row[j], lb - minIn[j])
                used[j] = nil
            end
        end
        if k <= 3 then check() end
    end
    if fixed then
        used[fixed], r[1] = true, fixed
        dfs(2, fixed, C[0][fixed], lb0 - minIn[fixed])
    else
        dfs(1, 0, 0, lb0)
    end
    return best, bestCost
end

-------------------------------------------------------------------------------
-- Local search: 2-opt + Or-opt with O(1) deltas
--   F[k] = forward cost of r[0..k], B[k] = cost of r[k..1] walked backwards
-------------------------------------------------------------------------------
local function prefix(C, r, n, F, B)
    F[0], B[0], B[1] = 0, 0, 0
    local prev = 0
    for k = 1, n do
        local x = r[k]
        F[k] = F[k - 1] + C[prev][x]
        if k >= 2 then B[k] = B[k - 1] + C[x][prev] end
        prev = x
    end
end

local seg, nr = {}, {}
local function localSearch(C, r, n, fixed)
    if n < 3 then return end
    local F, B = {}, {}
    local lo = fixed and 2 or 1
    local passes = 0
    local improved = true
    while improved and passes < 60 do
        improved = false
        passes = passes + 1
        prefix(C, r, n, F, B)

        -- 2-opt: reverse r[i..j]
        for i = lo, n - 1 do
            local a = (i == 1) and 0 or r[i - 1]
            for j = i + 1, n do
                local ri, rj, nx = r[i], r[j], r[j + 1]
                local old = C[a][ri] + (F[j] - F[i]) + (nx and C[rj][nx] or 0)
                local new = C[a][rj] + (B[j] - B[i]) + (nx and C[ri][nx] or 0)
                if new < old - 1e-6 then
                    local x, y = i, j
                    while x < y do r[x], r[y] = r[y], r[x]; x, y = x + 1, y - 1 end
                    prefix(C, r, n, F, B)
                    improved = true
                end
            end
            check()
        end

        -- Or-opt: move a 1-3 segment elsewhere, optionally reversed
        for L = 1, 3 do
            local i = lo
            while i <= n - L + 1 do
                local k = i + L - 1
                local a = (i == 1) and 0 or r[i - 1]
                local ri, rk, nx = r[i], r[k], r[k + 1]
                local removeGain = C[a][ri] + (nx and (C[rk][nx] - C[a][nx]) or 0)
                local segF, segB = F[k] - F[i], B[k] - B[i]
                local bestDelta, bestP, bestRev = -1e-6, nil, false
                for p = lo - 1, n do
                    if p < i - 1 or p > k then
                        local rp = (p == 0) and 0 or r[p]
                        local rq = r[p + 1]
                        local base = rq and C[rp][rq] or 0
                        local fwd = C[rp][ri] + segF + (rq and C[rk][rq] or 0) - base
                        local d = fwd - segF - removeGain
                        if d < bestDelta then bestDelta, bestP, bestRev = d, p, false end
                        if L > 1 then
                            local rev = C[rp][rk] + segB + (rq and C[ri][rq] or 0) - base
                            d = rev - segF - removeGain
                            if d < bestDelta then bestDelta, bestP, bestRev = d, p, true end
                        end
                    end
                end
                if bestP then
                    wipe(seg); wipe(nr)
                    for m = i, k do seg[#seg + 1] = r[m] end
                    if bestRev then
                        local x, y = 1, #seg
                        while x < y do seg[x], seg[y] = seg[y], seg[x]; x, y = x + 1, y - 1 end
                    end
                    if bestP == 0 then for _, v in ipairs(seg) do nr[#nr + 1] = v end end
                    for m = 1, n do
                        if m < i or m > k then nr[#nr + 1] = r[m] end
                        if m == bestP then for _, v in ipairs(seg) do nr[#nr + 1] = v end end
                    end
                    for m = 1, n do r[m] = nr[m] end
                    prefix(C, r, n, F, B)
                    improved = true
                end
                i = i + 1
                if i % 8 == 0 then check() end
            end
        end
    end
end

-- Seed from the previous plan: keep its order, slot new nodes in cheaply.
-- Re-plans while you move are then mostly "repair" work and very cheap.
local function warmSeed(C, nodes, prevOrder, fixed)
    if not prevOrder then return nil end
    local n = #nodes
    local idx = {}
    for i, nd in ipairs(nodes) do idx[nd.task.id] = i end
    local r, used, kept = {}, {}, 0
    if fixed then r[1], used[fixed] = fixed, true end
    for _, id in ipairs(prevOrder) do
        local i = idx[id]
        if i and not used[i] then r[#r + 1], used[i], kept = i, true, kept + 1 end
    end
    if kept < n * 0.5 then return nil end
    local lo = fixed and 2 or 1
    for j = 1, n do
        if not used[j] then
            local bestP, bestD = #r + 1, huge
            for p = lo, #r + 1 do
                local prev = (p == 1) and 0 or r[p - 1]
                local nxt = r[p]
                local d = C[prev][j] + (nxt and (C[j][nxt] - C[prev][nxt]) or 0)
                if d < bestD then bestD, bestP = d, p end
            end
            table.insert(r, bestP, j)
        end
    end
    return r
end

-- Iterated local search with double-bridge kicks
-- early(r): called once with the first good tour, before the slower kicks,
-- so a waiting window can show a route at once
local function optimize(C, n, fixed, warm, early)
    if n == 0 then return {}, 0 end
    if n <= 9 then
        local r, c = exact(C, n, fixed)
        return r, c
    end
    local best, bestCost
    if warm then
        localSearch(C, warm, n, fixed)
        best, bestCost = warm, pathCost(C, warm, n)
        -- cheap sanity check against a fresh greedy tour
        local r1 = nearestNeighbour(C, n, fixed)
        if pathCost(C, r1, n) < bestCost then
            localSearch(C, r1, n, fixed)
            local c1 = pathCost(C, r1, n)
            if c1 < bestCost then best, bestCost = r1, c1 end
        end
    else
        local r1 = nearestNeighbour(C, n, fixed)
        localSearch(C, r1, n, fixed)
        local c1 = pathCost(C, r1, n)
        local r2 = farthestInsertion(C, n, fixed)
        localSearch(C, r2, n, fixed)
        local c2 = pathCost(C, r2, n)
        best, bestCost = r1, c1
        if c2 < c1 then best, bestCost = r2, c2 end
    end
    if early then early(best) end

    local lo = fixed and 2 or 1
    if n - lo >= 4 then
        local iters = min(50, max(8, floor(3000 / n)))
        if warm then iters = max(4, floor(iters / 4)) end
        local cand = {}
        for _ = 1, iters do
            -- double bridge: A B C D -> A C B D
            local a = random(lo, n - 2)
            local b = random(a + 1, n - 1)
            local c = random(b + 1, n)
            wipe(cand)
            for m = 1, a - 1 do cand[#cand + 1] = best[m] end
            for m = b, c - 1 do cand[#cand + 1] = best[m] end
            for m = a, b - 1 do cand[#cand + 1] = best[m] end
            for m = c, n do cand[#cand + 1] = best[m] end
            localSearch(C, cand, n, fixed)
            local cc = pathCost(C, cand, n)
            if cc < bestCost - 1e-6 then
                bestCost = cc
                best = {}
                for m = 1, n do best[m] = cand[m] end
            end
            check()
        end
    end
    return best, bestCost
end

-------------------------------------------------------------------------------
-- Full plan for a node set from a start position
-------------------------------------------------------------------------------
local function indexOf(nodes, taskId)
    if not taskId then return nil end
    for i, nd in ipairs(nodes) do if nd.task.id == taskId then return i end end
end

local function plan(nodes, start, opts)
    local n = #nodes
    if n == 0 then return {}, 0 end
    local C = matrix(nodes, start, opts.key)
    local pinned = indexOf(nodes, opts.pinned)
    if pinned then
        local r = optimize(C, n, pinned, warmSeed(C, nodes, opts.prevOrder, pinned), opts.early)
        return r, pathCost(C, r, n)
    end
    if opts.lockOrder and opts.prevOrder then
        -- keep the previous relative order, insert anything new cheaply
        local keep = warmSeed(C, nodes, opts.prevOrder, nil) or nearestNeighbour(C, n, nil)
        return keep, pathCost(C, keep, n)
    end
    local nnr = nearestNeighbour(C, n, nil)
    local info = {nnCost = pathCost(C, nnr, n), nearest = nnr[1]}
    local r, cost = optimize(C, n, nil, warmSeed(C, nodes, opts.prevOrder, nil), opts.early)
    -- Hysteresis: don't switch targets for a small gain
    local prev = indexOf(nodes, opts.prevFirst)
    if opts.hysteresis and prev and r[1] ~= prev then
        local r2, cost2 = optimize(C, n, prev, warmSeed(C, nodes, opts.prevOrder, prev))
        if cost2 <= cost + max(15, cost * 0.04) then
            r, cost = r2, cost2
            info.kept = true
        end
    end
    info.cost = cost
    return r, cost, info
end

-------------------------------------------------------------------------------
-- Driver
-------------------------------------------------------------------------------
local co
local cur      -- the solve in progress: start, opts, stop, t0
local finish   -- defined below Router:Start
local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self)
    if not co then self:Hide(); return end
    sliceStart = debugprofilestop()
    local ok, err = coroutine.resume(co)
    if not ok then
        co = nil
        self:Hide()
        geterrorhandler()(err)
        return
    end
    if coroutine.status(co) == "dead" then
        co = nil
        self:Hide()
    end
end)
-- (timed for /varuz perf)
if varuz.PerfWrap then driver:SetScript("OnUpdate", varuz.PerfWrap("VAchieve route solve (one frame)", driver:GetScript("OnUpdate"))) end

function Router:Busy() return co ~= nil end

function Router:Start(tasks, start, stop)
    local opts = {
        pinned = ns.pinned,
        prevFirst = ns.route[1] and ns.route[1].task.id,
        hysteresis = ns.db.opts.hysteresis,
        lockOrder = ns.db.opts.lock,
        key = "rest",
    }
    if #ns.route > 0 then
        opts.prevOrder = {}
        for i, nd in ipairs(ns.route) do opts.prevOrder[i] = nd.task.id end
    end
    cur = {start = start, opts = opts, stop = stop, t0 = debugprofilestop()}
    co = coroutine.create(function()
        local nodes = buildNodes(tasks)
        check()

        -- 1) urgent first, 2) the rest from where the urgent ones leave you
        local urgent, rest = {}, {}
        for _, nd in ipairs(nodes) do
            if nd.urgent and nd.task.id ~= opts.pinned then urgent[#urgent + 1] = nd
            else rest[#rest + 1] = nd end
        end
        local ordered = {}
        local restInfo, restNodes
        local cursor = start
        if opts.pinned and indexOf(rest, opts.pinned) then
            -- a pinned step beats everything
            local r = plan(rest, cursor, opts)
            for _, i in ipairs(r) do ordered[#ordered + 1] = rest[i] end
            -- urgent steps get slotted right after it
            if #urgent > 0 then
                local first = table.remove(ordered, 1)
                local ru = plan(urgent, first.exit, {key = "urgentAfterPin"})
                local tail = ordered
                ordered = {first}
                for _, i in ipairs(ru) do ordered[#ordered + 1] = urgent[i] end
                for _, nd in ipairs(tail) do ordered[#ordered + 1] = nd end
            end
        else
            if #urgent > 0 then
                local ru = plan(urgent, cursor, {key = "urgent"})
                for _, i in ipairs(ru) do ordered[#ordered + 1] = urgent[i] end
                cursor = ordered[#ordered].exit
                opts.prevFirst = nil
            end
            -- nothing on screen yet (first plan, or the window just opened on
            -- an empty route): show the first good order now, refine after
            if #ns.route == 0 and #rest > 9 then
                local head = #ordered
                opts.early = function(r)
                    local prov = {}
                    for i = 1, head do prov[i] = ordered[i] end
                    for _, i in ipairs(r) do prov[#prov + 1] = rest[i] end
                    finish(prov, nodes, #urgent, nil, nil, true)
                end
            end
            local rr, _, info = plan(rest, cursor, opts)
            restInfo, restNodes = info, rest
            for _, i in ipairs(rr) do ordered[#ordered + 1] = rest[i] end
        end

        finish(ordered, nodes, #urgent, restInfo, restNodes, false)
    end)
    sliceStart = debugprofilestop()
    driver:Show()
end

-- Legs, ETA, comparison with the guide's own order, and the reason line;
-- then hand the route over. provisional: an early answer, more to come.
function finish(ordered, nodes, nUrgent, restInfo, restNodes, provisional)
    local start, opts, stop, t0 = cur.start, cur.opts, cur.stop, cur.t0
    local cum, yards, pos = 0, 0, start
    for _, nd in ipairs(ordered) do
        nd.leg = travelSec(pos, nd)
        nd.legYd = ns.Dist(pos, nd.entry)
        nd.cum = cum + nd.leg
        cum = nd.cum + nd.inner + nd.work
        nd.done_at = cum
        yards = yards + (nd.legYd or 0)
        pos = nd.exit or pos
    end
    local guide = {}
    for _, nd in ipairs(nodes) do guide[#guide + 1] = nd end
    table.sort(guide, function(a, b) return a.task.index < b.task.index end)
    local gcost, gpos = 0, start
    for _, nd in ipairs(guide) do
        gcost = gcost + travelSec(gpos, nd) + nd.inner + nd.work
        gpos = nd.exit or gpos
    end

    -- one-line explanation of why the first step is first
    local reason
    local first = ordered[1]
    if first then
        if not start then
            reason = "no position here, so steps follow the guide order"
        elseif opts.pinned and first.task.id == opts.pinned then
            reason = "you picked it"
        elseif first.urgent then
            reason = "it's live right now and won't wait"
        elseif restInfo and restInfo.kept then
            reason = "kept as your target (switching would save under 15s)"
        elseif restInfo and restNodes and restInfo.nearest and restNodes[restInfo.nearest] == first then
            reason = "closest open step" .. (first.legYd and (" (" .. ns.FormatDist(first.legYd) .. ")") or "")
        elseif restInfo and restInfo.nnCost and restInfo.cost then
            local gain = restInfo.nnCost - restInfo.cost
            if gain >= 10 then
                reason = "not the closest, but the full loop is ~" .. ns.FormatTimeShort(gain) .. " faster this way"
            else
                reason = "fastest overall loop from here"
            end
        end
    end

    local meta = {
        reason = reason,
        total = cum, travelYards = yards, count = #ordered,
        guideTotal = gcost, urgent = nUrgent, stop = stop,
        ms = debugprofilestop() - t0, at = GetTime(), hasPos = start ~= nil,
        provisional = provisional or nil,
    }
    ns:OnRouteReady(ordered, meta)
end
