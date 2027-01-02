local env = (getgenv and getgenv()) or nil
local Hub = env and env.__ui_bridge
if not Hub then return end

local Svc, S, THEME, UI, F = Hub.Services, Hub.State, Hub.THEME, Hub.UI, Hub.Funcs
local track = F.TrackConn or function(c) return c end
local Workspace = Svc.Workspace
local player = S.player
local RunService = Svc.RunService
local ReplicatedStorage = Svc.ReplicatedStorage or game:GetService("ReplicatedStorage")
local UIS = Svc.UIS or game:GetService("UserInputService")
local randomString = F.randomString or function(n) return tostring(math.random(100000, 999999)) end
local formatToggle = F.formatToggleText or function(label, state)
    return label .. ": " .. (state and "ON" or "OFF")
end

local poolPage = UI.poolPage or F.registerTab("POOL", 240)
UI.poolPage = poolPage
poolPage.CanvasSize = UDim2.new(0, 0, 0, 640)

-- ============================================================================
-- BILLIARD AIM (THE BUNKER) v4 logic, adapted to DiL HUB UI
-- ============================================================================

S.billiardEnabled = (S.billiardEnabled == true)
S.billiardFullAuto = (S.billiardFullAuto ~= false)
S.billiardAutoAim = (S.billiardAutoAim ~= false)
S.billiardShowGuide = (S.billiardShowGuide ~= false)
S.billiardShowNext = (S.billiardShowNext ~= false)
S.billiardAutoShoot = (S.billiardAutoShoot == true)
S.billiardRuleAware = (S.billiardRuleAware ~= false)
S.billiardPracticeOrder = (S.billiardPracticeOrder ~= false)
S.billiardAutoPlace = (S.billiardAutoPlace ~= false)
S.billiardLookahead = (S.billiardLookahead ~= false)
S.billiardMaxPower = math.clamp(tonumber(S.billiardMaxPower) or 0.9, 0.1, 1)
S.billiardDelay = math.clamp(tonumber(S.billiardDelay) or 0.6, 0, 3)

local settings = {
    fullAuto = S.billiardFullAuto,
    autoAim = S.billiardAutoAim,
    autoShoot = S.billiardAutoShoot,
    showGuide = S.billiardShowGuide,
    showNext = S.billiardShowNext,
    ruleAware = S.billiardRuleAware,
    practiceOrder = S.billiardPracticeOrder,
    autoPlace = S.billiardAutoPlace,
    lookahead = S.billiardLookahead,
    maxPower = S.billiardMaxPower,
    delay = S.billiardDelay,
}

local pendingSnap = false
local pendingFire = false
local forceRecalc = false
local lastSigRequested = nil
local currentShot = nil
local shotReadyAt = 0
local lastFiredSig = nil
local lastFiredAt = 0
local lastSolveFailAt = 0
local placingBusy = false
local placedSig = nil
local placedAt = 0
local lastPlaceFailAt = 0
local placeCount = 0

-- game refs (lazy)
local Bil, Cfg, Physics = nil, nil, nil
local BilliardScripts, AimController = nil, nil
local BilliardHUD, TableApproach = nil, nil
local BRemote = nil
local LocalPlayer = player
local gameRefsReady = false

local R, D, HALF_L, HALF_W, BX, BZ

local function ensureGameRefs()
    if gameRefsReady then
        return (Bil ~= nil and Cfg ~= nil and Physics ~= nil and AimController ~= nil)
    end
    gameRefsReady = true
    pcall(function()
        Bil = ReplicatedStorage:FindFirstChild("Billiard")
        if Bil then
            Cfg = require(Bil:WaitForChild("BilliardConfig", 5))
            Physics = require(Bil:WaitForChild("BilliardPhysics", 5))
        end
    end)
    pcall(function()
        BilliardScripts = LocalPlayer:WaitForChild("PlayerScripts", 5):WaitForChild("Billiard", 5)
        AimController = require(BilliardScripts:WaitForChild("AimController", 5))
    end)
    pcall(function()
        BilliardHUD = require(BilliardScripts:WaitForChild("BilliardHUD", 3))
    end)
    pcall(function()
        TableApproach = require(BilliardScripts:WaitForChild("TableApproach", 3))
    end)
    pcall(function()
        local rem = ReplicatedStorage:FindFirstChild("Remotes")
        local b = rem and rem:FindFirstChild("Billiard")
        BRemote = b and b:FindFirstChild("BilliardRemote")
    end)
    if Cfg then
        R = Cfg.BallRadius
        D = R * 2
        HALF_L = Cfg.HalfLength
        HALF_W = Cfg.HalfWidth
        BX = HALF_L - R
        BZ = HALF_W - R
    end
    return (Bil ~= nil and Cfg ~= nil and Physics ~= nil and AimController ~= nil)
end

-- UI (POOL tab, HUB style)
local statusLbl = Instance.new("TextLabel", poolPage)
statusLbl.Size = UDim2.new(0.9, 0, 0, 16)
statusLbl.Position = UDim2.new(0.05, 0, 0, 8)
statusLbl.BackgroundTransparency = 1
statusLbl.Font = Enum.Font.GothamMedium
statusLbl.TextSize = 10
statusLbl.TextColor3 = THEME.SUBTEXT
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Text = "Billiard Aim: OFF"

local function setBtn(btn, label, state)
    if btn then btn.Text = formatToggle(label, state) end
end

local masterBtn = F.createButton(poolPage, formatToggle("Billiard Aim", S.billiardEnabled), 28, THEME.CARD)
masterBtn.MouseButton1Click:Connect(function()
    S.billiardEnabled = not S.billiardEnabled
    setBtn(masterBtn, "Billiard Aim", S.billiardEnabled)
    if F.Notify then
        F.Notify("Billiard Aim", S.billiardEnabled and "Aktif. Buka meja billiard." or "Nonaktif.", 2)
    end
end)

local autoAimBtn = F.createButton(poolPage, formatToggle("Auto Aim", settings.autoAim), 62, THEME.CARD)
autoAimBtn.MouseButton1Click:Connect(function()
    settings.autoAim = not settings.autoAim
    S.billiardAutoAim = settings.autoAim
    setBtn(autoAimBtn, "Auto Aim", settings.autoAim)
end)

local guideBtn = F.createButton(poolPage, formatToggle("Show Guide", settings.showGuide), 96, THEME.CARD)
guideBtn.MouseButton1Click:Connect(function()
    settings.showGuide = not settings.showGuide
    S.billiardShowGuide = settings.showGuide
    setBtn(guideBtn, "Show Guide", settings.showGuide)
    if not settings.showGuide then
        hideGuide()
    else
        forceRecalc = true
    end
end)

local showNextBtn = F.createButton(poolPage, formatToggle("Prediksi Berikutnya", settings.showNext), 130, THEME.CARD)
showNextBtn.MouseButton1Click:Connect(function()
    settings.showNext = not settings.showNext
    S.billiardShowNext = settings.showNext
    setBtn(showNextBtn, "Prediksi Berikutnya", settings.showNext)
    if not settings.showNext then
        hideGuide()
    else
        shownGuideKey = nil
        forceRecalc = true
    end
end)

local autoShootBtn = F.createButton(poolPage, formatToggle("Auto Shoot", settings.autoShoot), 164, THEME.CARD)
autoShootBtn.MouseButton1Click:Connect(function()
    settings.autoShoot = not settings.autoShoot
    S.billiardAutoShoot = settings.autoShoot
    setBtn(autoShootBtn, "Auto Shoot", settings.autoShoot)
end)

local fullAutoBtn = F.createButton(poolPage, formatToggle("Full Auto", settings.fullAuto), 198, THEME.CARD)
fullAutoBtn.MouseButton1Click:Connect(function()
    settings.fullAuto = not settings.fullAuto
    S.billiardFullAuto = settings.fullAuto
    setBtn(fullAutoBtn, "Full Auto", settings.fullAuto)
    forceRecalc = true
end)

local ruleAwareBtn = F.createButton(poolPage, formatToggle("Aturan 8-Ball", settings.ruleAware), 232, THEME.CARD)
ruleAwareBtn.MouseButton1Click:Connect(function()
    settings.ruleAware = not settings.ruleAware
    S.billiardRuleAware = settings.ruleAware
    setBtn(ruleAwareBtn, "Aturan 8-Ball", settings.ruleAware)
    forceRecalc = true
end)

local practiceBtn = F.createButton(poolPage, formatToggle("Urutan Practice", settings.practiceOrder), 266, THEME.CARD)
practiceBtn.MouseButton1Click:Connect(function()
    settings.practiceOrder = not settings.practiceOrder
    S.billiardPracticeOrder = settings.practiceOrder
    setBtn(practiceBtn, "Urutan Practice", settings.practiceOrder)
    forceRecalc = true
end)

local autoPlaceBtn = F.createButton(poolPage, formatToggle("Auto Ball-in-Hand", settings.autoPlace), 300, THEME.CARD)
autoPlaceBtn.MouseButton1Click:Connect(function()
    settings.autoPlace = not settings.autoPlace
    S.billiardAutoPlace = settings.autoPlace
    setBtn(autoPlaceBtn, "Auto Ball-in-Hand", settings.autoPlace)
end)

local lookaheadBtn = F.createButton(poolPage, formatToggle("Position Play", settings.lookahead), 334, THEME.CARD)
lookaheadBtn.MouseButton1Click:Connect(function()
    settings.lookahead = not settings.lookahead
    S.billiardLookahead = settings.lookahead
    setBtn(lookaheadBtn, "Position Play", settings.lookahead)
    forceRecalc = true
end)

local shootNowBtn = F.createButton(poolPage, "Shoot Sekarang", 368, THEME.PRIMARY)
shootNowBtn.MouseButton1Click:Connect(function()
    pendingFire = true
end)

local recalcBtn = F.createButton(poolPage, "Hitung Ulang", 402, THEME.CARD)
recalcBtn.MouseButton1Click:Connect(function()
    forceRecalc = true
end)

local maxPowerLblY, maxPowerSlY = 436, 452
local delayLblY, delaySlY = 470, 486
F.createSlider(poolPage, "Max Power", maxPowerLblY, maxPowerSlY, 10, 100, math.floor(settings.maxPower * 100 + 0.5), function(n)
    settings.maxPower = n / 100
    S.billiardMaxPower = settings.maxPower
    forceRecalc = true
end)
F.createSlider(poolPage, "Jeda Tembak", delayLblY, delaySlY, 0, 30, math.floor(settings.delay * 10 + 0.5), function(n)
    settings.delay = n / 10
    S.billiardDelay = settings.delay
end)

local ruleLbl = Instance.new("TextLabel", poolPage)
ruleLbl.Size = UDim2.new(0.9, 0, 0, 14)
ruleLbl.Position = UDim2.new(0.05, 0, 0, 506)
ruleLbl.BackgroundTransparency = 1
ruleLbl.Font = Enum.Font.GothamMedium
ruleLbl.TextSize = 9
ruleLbl.TextColor3 = THEME.SUBTEXT
ruleLbl.TextXAlignment = Enum.TextXAlignment.Left
ruleLbl.Text = "Aturan: -"

local shotLbl = Instance.new("TextLabel", poolPage)
shotLbl.Size = UDim2.new(0.9, 0, 0, 14)
shotLbl.Position = UDim2.new(0.05, 0, 0, 522)
shotLbl.BackgroundTransparency = 1
shotLbl.Font = Enum.Font.GothamMedium
shotLbl.TextSize = 9
shotLbl.TextColor3 = THEME.SUBTEXT
shotLbl.TextXAlignment = Enum.TextXAlignment.Left
shotLbl.Text = "Belum ada bidikan"

local nextLbl = Instance.new("TextLabel", poolPage)
nextLbl.Size = UDim2.new(0.9, 0, 0, 14)
nextLbl.Position = UDim2.new(0.05, 0, 0, 538)
nextLbl.BackgroundTransparency = 1
nextLbl.Font = Enum.Font.GothamMedium
nextLbl.TextSize = 9
nextLbl.TextColor3 = THEME.SUBTEXT
nextLbl.TextXAlignment = Enum.TextXAlignment.Left
nextLbl.Text = "Berikutnya: -"

local function setStatus(text)
    statusLbl.Text = text
end
local function setShotText(text)
    shotLbl.Text = text
end
local function setRuleText(text)
    ruleLbl.Text = text
end
local function setNextText(text)
    nextLbl.Text = text
end

-- ============================================================================
-- AimController access
-- ============================================================================
local function getAimState()
    local ok, ups = pcall(getupvalues, AimController.Stop)
    if not ok or typeof(ups) ~= "table" then
        return nil
    end
    for _, u in ups do
        if typeof(u) == "table" and u.View ~= nil and typeof(u.OnShoot) == "function" then
            return u
        end
    end
    return nil
end

local function snapshot(d, ruleAware, practiceOrder)
    local V = d.View
    if not V or not V.Folder then
        return nil
    end
    local balls = {}
    for i, b in V.Balls do
        if b then
            balls[i] = { b[1], b[2] }
        end
    end
    balls[1] = { d.X, d.Z }
    local st = V.State or {}
    local seat = V:SeatIndex()
    local group = st.Groups and st.Groups[seat]
    local parts = {}
    for i = 1, 16 do
        local b = balls[i]
        if b then
            parts[#parts + 1] = i .. string.format(":%.3f,%.3f", b[1], b[2])
        end
    end
    local sig = tostring(V.Id)
        .. "|"
        .. tostring(st.Mode)
        .. "|"
        .. tostring(st.Phase)
        .. "|"
        .. tostring(seat)
        .. "|"
        .. tostring(group)
        .. "|"
        .. tostring(V.Playing)
        .. "|"
        .. table.concat(parts, ";")
    return {
        balls = balls,
        mode = st.Mode,
        phase = st.Phase,
        seat = seat,
        group = group,
        sig = sig,
        playing = V.Playing,
        ruleAware = ruleAware and true or false,
        practiceOrder = practiceOrder and true or false,
    }
end

-- ============================================================================
-- Target rules
-- ============================================================================
local function bucketBalls(balls)
    local solids, stripes, eights, all = {}, {}, {}, {}
    for i = 2, 16 do
        if balls[i] then
            all[#all + 1] = i
            local num = i - 1
            if num >= 1 and num <= 7 then
                solids[#solids + 1] = i
            elseif num >= 9 and num <= 15 then
                stripes[#stripes + 1] = i
            elseif num == 8 then
                eights[#eights + 1] = i
            end
        end
    end
    return solids, stripes, eights, all
end

local function eligibleTargets(snap)
    local solids, stripes, eights, all = bucketBalls(snap.balls)

    if snap.mode == "Practice" then
        if snap.practiceOrder then
            if #solids > 0 then
                return solids
            elseif #stripes > 0 then
                return stripes
            end
            return eights
        end
        return all
    end

    if snap.mode == "EightBall" and snap.ruleAware then
        local grp = snap.group
        if grp == "Solids" then
            if #solids > 0 then
                return solids
            end
            return eights
        elseif grp == "Stripes" then
            if #stripes > 0 then
                return stripes
            end
            return eights
        else
            local open = {}
            for _, i in all do
                if i - 1 ~= 8 then
                    open[#open + 1] = i
                end
            end
            return open
        end
    end
    return all
end

local function describeRule(snap)
    if snap.mode == "Practice" then
        if snap.practiceOrder then
            return "Aturan: Practice | urutan 1-7 -> 9-15 -> 8"
        end
        return "Aturan: Practice | bebas"
    end
    if snap.mode == "EightBall" then
        local grp = snap.group
        local who = "open table (belum ditentukan)"
        if grp == "Solids" then
            who = "kecil 1-7 (Solids)"
        elseif grp == "Stripes" then
            who = "besar 9-15 (Stripes)"
        end
        if not snap.ruleAware then
            return "Aturan: 8-Ball | aturan dimatikan"
        end
        return "Aturan: 8-Ball | kamu: " .. who
    end
    return "Aturan: mode " .. tostring(snap.mode)
end

local function shotTitle(res)
    if res.fallback then
        local t = res.breakShot and "Break" or "Safety"
        if res.kick then
            t = t .. " (kick)"
        end
        return t
    end
    local bankTag = res.bank and " (bank)" or ""
    return (POCKET_NAMES and POCKET_NAMES[res.pi] or ("pocket " .. tostring(res.pi))) .. bankTag
end

-- pocket names
local POCKET_NAMES = {
    "kiri-bawah",
    "kanan-bawah",
    "kiri-atas",
    "kanan-atas",
    "tengah-bawah",
    "tengah-atas",
}

-- redefine shotTitle with pocket names (above forward)
shotTitle = function(res)
    if res.fallback then
        local t = res.breakShot and "Break" or "Safety"
        if res.kick then
            t = t .. " (kick)"
        end
        return t
    end
    local bankTag = res.bank and " (bank)" or ""
    return (POCKET_NAMES[res.pi] or ("pocket " .. tostring(res.pi))) .. bankTag
end

local function nextTextFor(nx)
    if not nx then
        return "Berikutnya: -"
    end
    local pct = math.floor(nx.power * 100 + 0.5)
    if nx.fallback then
        return string.format("Berikutnya: %s #%d | power %d%%", nx.breakShot and "Break" or "Safety", nx.ti - 1, pct)
    end
    return string.format("Berikutnya: #%d -> %s | power %d%%", nx.ti - 1, shotTitle(nx), pct)
end

-- ============================================================================
-- Solver
-- ============================================================================
local function hasValue(list, v)
    for _, x in list do
        if x == v then
            return true
        end
    end
    return false
end

local function potsAllowed(snap, sim, ti, strict)
    local num = ti - 1
    if strict then
        for _, v in sim.Potted do
            if v ~= num then
                return false
            end
        end
        return true
    end
    for _, v in sim.Potted do
        if v == 0 then
            return false
        elseif v ~= num then
            if v == 8 then
                return false
            end
            if snap and snap.mode == "Practice" and snap.practiceOrder then
                if num >= 1 and num <= 7 and v >= 9 and v <= 15 then
                    return false
                end
            end
        end
    end
    if snap and snap.mode == "EightBall" and snap.ruleAware and snap.group == nil then
        local hasSolid, hasStripe = false, false
        for _, v in sim.Potted do
            if v >= 1 and v <= 7 then
                hasSolid = true
            elseif v >= 9 and v <= 15 then
                hasStripe = true
            end
        end
        if hasSolid and hasStripe then
            return false
        end
    end
    return true
end

local function pottedOk(snap, sim, ti)
    local num = ti - 1
    return hasValue(sim.Potted, num)
        and sim.FirstHit == num
        and potsAllowed(snap, sim, ti, false)
end

local function simulate(balls, ax, az, pw, ti, record, maxPts, events)
    maxPts = maxPts or 90
    local sim = Physics.New(balls)
    Physics.Strike(sim, ax, az, pw)
    local pathCue, pathTarget
    local lastCX, lastCZ, lastTX, lastTZ
    if record then
        pathCue = { { sim.X[1], sim.Z[1] } }
        pathTarget = { { sim.X[ti], sim.Z[ti] } }
        lastCX, lastCZ = sim.X[1], sim.Z[1]
        lastTX, lastTZ = sim.X[ti], sim.Z[ti]
    end
    local guard = 0
    while Physics.Step(sim, events) and guard < 5000 do
        guard = guard + (1)
        if record and guard % 3 == 0 then
            local x, z = sim.X[1], sim.Z[1]
            if (x - lastCX) ^ 2 + (z - lastCZ) ^ 2 > 0.0081 then
                if #pathCue < maxPts then
                    pathCue[#pathCue + 1] = { x, z }
                end
                lastCX, lastCZ = x, z
            end
            x, z = sim.X[ti], sim.Z[ti]
            if (x - lastTX) ^ 2 + (z - lastTZ) ^ 2 > 0.0081 then
                if #pathTarget < maxPts then
                    pathTarget[#pathTarget + 1] = { x, z }
                end
                lastTX, lastTZ = x, z
            end
        end
    end
    if record then
        local x, z = sim.X[1], sim.Z[1]
        if (x - lastCX) ^ 2 + (z - lastCZ) ^ 2 > 0.0004 then
            if #pathCue < maxPts + 2 then
                pathCue[#pathCue + 1] = { x, z }
            end
        end
        x, z = sim.X[ti], sim.Z[ti]
        if (x - lastTX) ^ 2 + (z - lastTZ) ^ 2 > 0.0004 then
            if #pathTarget < maxPts + 2 then
                pathTarget[#pathTarget + 1] = { x, z }
            end
        end
    end
    return sim, pathCue, pathTarget
end

local solve, nextPrediction, layoutAfter, buildCandidates

layoutAfter = function(sim, balls)
    local nb = {}
    for i = 1, 16 do
        if balls[i] and not hasValue(sim.Potted, i - 1) and sim.X[i] ~= nil then
            nb[i] = { sim.X[i], sim.Z[i] }
        end
    end
    return nb
end

local function lineBlocked(balls, fromX, fromZ, toX, toZ, skipA, skipB)
    local dx, dz = toX - fromX, toZ - fromZ
    local len2 = dx * dx + dz * dz
    if len2 < 1e-6 then
        return true
    end
    local clearR2 = (D - 0.004) ^ 2
    for i, b in balls do
        if b and i ~= skipA and i ~= skipB then
            local t = ((b[1] - fromX) * dx + (b[2] - fromZ) * dz) / len2
            if t > 0.001 and t < 0.999 then
                local ex = b[1] - (fromX + dx * t)
                local ez = b[2] - (fromZ + dz * t)
                if ex * ex + ez * ez < clearR2 then
                    return true
                end
            end
        end
    end
    return false
end

local function legalAfterContact(events)
    if not events then
        return true
    end
    local contacted = false
    for _, ev in events do
        local kind = ev[1]
        if kind == "Hit" then
            if ev[2] == 1 then
                contacted = true
            end
        elseif contacted and (kind == "Cushion" or kind == "Pot") then
            return true
        end
    end
    return false
end

local function kickAims(balls, cueX, cueZ, ti)
    local T = balls[ti]
    if not T then
        return {}
    end
    local tx, tz = T[1], T[2]
    local res = {}
    for _, wk in ipairs({
        { axis = "x", v = BX },
        { axis = "x", v = -BX },
        { axis = "z", v = BZ },
        { axis = "z", v = -BZ },
    }) do
        local mx, mz
        if wk.axis == "x" then
            mx, mz = 2 * wk.v - tx, tz
        else
            mx, mz = tx, 2 * wk.v - tz
        end
        local dx, dz = mx - cueX, mz - cueZ
        local len = math.sqrt(dx * dx + dz * dz)
        if len > 0.08 then
            local ux, uz = dx / len, dz / len
            local t
            if wk.axis == "x" then
                if math.abs(ux) < 1e-4 then
                    t = nil
                else
                    t = (wk.v - cueX) / ux
                end
            else
                if math.abs(uz) < 1e-4 then
                    t = nil
                else
                    t = (wk.v - cueZ) / uz
                end
            end
            if t and t > 0.02 and t < len - 0.02 then
                local qx, qz = cueX + ux * t, cueZ + uz * t
                local inRange
                if wk.axis == "x" then
                    inRange = math.abs(qz) <= BZ - 0.02
                else
                    inRange = math.abs(qx) <= BX - 0.02
                end
                if inRange then
                    for _, da in ipairs({ 0, 0.02, -0.02, 0.045, -0.045, 0.075, -0.075 }) do
                        local c, s = math.cos(da), math.sin(da)
                        res[#res + 1] = {
                            ti = ti,
                            ax = ux * c - uz * s,
                            az = ux * s + uz * c,
                            len = len,
                            key = ti,
                            kick = true,
                            off = math.abs(da),
                        }
                    end
                end
            end
        end
    end
    table.sort(res, function(a, b)
        if a.len ~= b.len then
            return a.len < b.len
        end
        return (a.off or 0) < (b.off or 0)
    end)
    return res
end

local function findFallback(snap, maxPower, light)
    local balls = snap.balls
    local cueX, cueZ = balls[1][1], balls[1][2]
    local function directAim(ti)
        local T = balls[ti]
        local dx, dz = T[1] - cueX, T[2] - cueZ
        local len = math.sqrt(dx * dx + dz * dz)
        if len < 1e-4 then
            return nil
        end
        dx, dz = dx / len, dz / len
        local _, _, key = Physics.Predict(balls, cueX, cueZ, dx, dz)
        return { ti = ti, ax = dx, az = dz, len = len, key = key }
    end

    local function collect(list)
        local res = {}
        for _, ti in list do
            local a = directAim(ti)
            if a and a.key == ti then
                res[#res + 1] = a
            end
        end
        table.sort(res, function(a, b)
            return a.len < b.len
        end)
        return res
    end

    local targets = eligibleTargets(snap)
    local picks = collect(targets)
    if #picks == 0 and snap.mode == "Practice" then
        local others = {}
        for i = 2, 16 do
            if balls[i] then
                others[#others + 1] = i
            end
        end
        picks = collect(others)
    end
    if #picks == 0 then
        local kicks = {}
        for _, ti in targets do
            for _, k in ipairs(kickAims(balls, cueX, cueZ, ti)) do
                kicks[#kicks + 1] = k
            end
        end
        table.sort(kicks, function(a, b)
            if a.len ~= b.len then
                return a.len < b.len
            end
            return (a.off or 0) < (b.off or 0)
        end)
        picks = kicks
    end
    if #picks == 0 then
        for _, ti in targets do
            local a = directAim(ti)
            if a then
                picks[#picks + 1] = a
            end
        end
    end
    if #picks == 0 then
        return nil
    end

    local ballCount = 0
    for i = 2, 16 do
        if balls[i] then
            ballCount = ballCount + (1)
        end
    end
    local isBreak = ballCount >= 13

    local raw
    if isBreak then
        raw = { maxPower, 0.85, 0.7, 0.55 }
    else
        raw = { 0.32, 0.22, 0.45, 0.6, 0.78, maxPower, 0.15 }
    end
    local powerList, seen = {}, {}
    for _, p in raw do
        local v = math.min(p, maxPower)
        local k = math.floor(v * 100 + 0.5)
        if v > 0.02 and not seen[k] then
            seen[k] = true
            powerList[#powerList + 1] = v
        end
    end
    if light then
        local pl = {}
        for i = 1, math.min(#picks, 2) do
            pl[#pl + 1] = picks[i]
        end
        picks = pl
        local pw2 = {}
        for i = 1, math.min(#powerList, 3) do
            pw2[#pw2 + 1] = powerList[i]
        end
        powerList = pw2
    end

    local maxTries = light and 1 or 3
    local maxPicks = light and 2 or (isBreak and 2 or 5)
    local valid = {}
    local checkedPicks = 0
    for _, c in ipairs(picks) do
        checkedPicks = checkedPicks + (1)
        if checkedPicks > maxPicks or #valid >= maxTries then
            break
        end
        for _, pw in powerList do
            local events = {}
            local sim = simulate(balls, c.ax, c.az, pw, c.ti, false, nil, events)
            local potOk
            if isBreak then
                potOk = potsAllowed(snap, sim, c.ti, true)
            else
                potOk = #sim.Potted == 0
            end
            if sim.FirstHit == c.ti - 1 and potOk and legalAfterContact(events) then
                local sFinal, pathCue, pathTarget = simulate(balls, c.ax, c.az, pw, c.ti, true, 75)
                local okFinal
                if isBreak then
                    okFinal = potsAllowed(snap, sFinal, c.ti, true)
                else
                    okFinal = #sFinal.Potted == 0
                end
                if sFinal.FirstHit == c.ti - 1 and okFinal then
                    local T = balls[c.ti]
                    local cand = {
                        ti = c.ti,
                        pi = nil,
                        ax = c.ax,
                        az = c.az,
                        cut = 1,
                        cueLen = c.len,
                        potLen = 0,
                        power = pw,
                        pathCue = pathCue,
                        pathTarget = pathTarget,
                        sig = snap.sig,
                        bank = false,
                        gx = T[1] - c.ax * D,
                        gz = T[2] - c.az * D,
                        tx = T[1],
                        tz = T[2],
                        endX = sFinal.X[1],
                        endZ = sFinal.Z[1],
                        fallback = true,
                        breakShot = isBreak,
                        kick = c.kick == true,
                        potted = table.clone(sFinal.Potted),
                        _sim = sFinal,
                    }
                    if light then
                        cand._sim = nil
                        return cand
                    end
                    valid[#valid + 1] = cand
                    break
                end
            end
        end
    end
    if #valid == 0 then
        return nil
    end
    if light then
        return valid[1]
    end

    local best, bestScore = nil, -math.huge
    for _, cand in ipairs(valid) do
        local score = -cand.power * 0.3
        local nb = layoutAfter(cand._sim, balls)
        local oppGroup = snap.group
        if snap.mode == "EightBall" and snap.ruleAware then
            if snap.group == "Solids" then
                oppGroup = "Stripes"
            elseif snap.group == "Stripes" then
                oppGroup = "Solids"
            end
        end
        local oppSnap = {
            balls = nb,
            mode = snap.mode,
            group = oppGroup,
            ruleAware = snap.ruleAware,
            practiceOrder = snap.practiceOrder,
            sig = snap.sig .. "|opp",
            playing = false,
        }
        local oppCands = buildCandidates(oppSnap)
        if #oppCands > 0 then
            score = score - (math.max(0, oppCands[1].score) * 1.6)
        end
        local cue = nb[1]
        if cue then
            local near = math.huge
            for _, i in ipairs(eligibleTargets(oppSnap)) do
                local b = nb[i]
                if b then
                    local d = math.sqrt((b[1] - cue[1]) ^ 2 + (b[2] - cue[2]) ^ 2)
                    if d < near then
                        near = d
                    end
                end
            end
            if near < math.huge then
                score = score + (math.min(near, 7) * 0.12)
            end
        end
        local nx = nextPrediction(snap, cand._sim, balls, maxPower)
        if nx then
            cand.nextShot = nx
            if not nx.fallback then
                score = score + ((nx.cut or 0) * 0.8 - nx.power * 0.6 - (nx.bank and 0.3 or 0))
            end
        end
        if score > bestScore then
            bestScore = score
            best = cand
        end
    end
    if best then
        best._sim = nil
    end
    return best
end

buildCandidates = function(snap)
    local balls = snap.balls
    local targets = eligibleTargets(snap)
    local cands = {}
    if #targets == 0 then
        return cands
    end
    local clearR2 = (D - 0.004) ^ 2

    local function blocked(fromX, fromZ, toX, toZ, skipA, skipB)
        local dx, dz = toX - fromX, toZ - fromZ
        local len2 = dx * dx + dz * dz
        if len2 < 1e-6 then
            return true
        end
        for i, b in balls do
            if b and i ~= skipA and i ~= skipB then
                local t = ((b[1] - fromX) * dx + (b[2] - fromZ) * dz) / len2
                if t > 0.001 and t < 0.999 then
                    local ex = b[1] - (fromX + dx * t)
                    local ez = b[2] - (fromZ + dz * t)
                    if ex * ex + ez * ez < clearR2 then
                        return true
                    end
                end
            end
        end
        return false
    end

    local cx, cz = balls[1][1], balls[1][2]

    for _, ti in targets do
        local T = balls[ti]
        local tx, tz = T[1], T[2]

        -- direct pot
        for pi, pk in Cfg.Pockets do
            local px, pz = pk[1], pk[2]
            local ddx, ddz = px - tx, pz - tz
            local potLen = math.sqrt(ddx * ddx + ddz * ddz)
            if potLen > 1e-4 then
                local dirx, dirz = ddx / potLen, ddz / potLen
                local gx, gz = tx - dirx * D, tz - dirz * D
                if math.abs(gx) <= BX and math.abs(gz) <= BZ then
                    local ax, az = gx - cx, gz - cz
                    local cueLen = math.sqrt(ax * ax + az * az)
                    if cueLen > 0.02 then
                        ax, az = ax / cueLen, az / cueLen
                        local cut = ax * dirx + az * dirz
                        if cut > 0.25 then
                            local _, _, key = Physics.Predict(balls, cx, cz, ax, az)
                            if key == ti and not blocked(tx, tz, px, pz, ti, 1) then
                                cands[#cands + 1] = {
                                    ti = ti,
                                    pi = pi,
                                    ax = ax,
                                    az = az,
                                    cut = cut,
                                    cueLen = cueLen,
                                    potLen = potLen,
                                    score = cut * 4 - cueLen * 0.06 - potLen * 0.05,
                                    gx = gx,
                                    gz = gz,
                                    tx = tx,
                                    tz = tz,
                                    bank = false,
                                }
                            end
                        end
                    end
                end
            end
        end

        -- bank 1 cushion
        for _, wk in ipairs({
            { kind = "x", v = BX },
            { kind = "x", v = -BX },
            { kind = "z", v = BZ },
            { kind = "z", v = -BZ },
        }) do
            for pi, pk in Cfg.Pockets do
                local px, pz = pk[1], pk[2]
                local qx, qz = px, pz
                if wk.kind == "x" then
                    qx = 2 * wk.v - px
                else
                    qz = 2 * wk.v - pz
                end
                local rdx, rdz = qx - tx, qz - tz
                local t
                if wk.kind == "x" then
                    if math.abs(rdx) >= 1e-5 then
                        t = (wk.v - tx) / rdx
                    end
                else
                    if math.abs(rdz) >= 1e-5 then
                        t = (wk.v - tz) / rdz
                    end
                end
                if t > 0.04 and t < 0.96 then
                    local bx, bz = tx + rdx * t, tz + rdz * t
                    local inRange = false
                    if wk.kind == "x" then
                        inRange = math.abs(bz) <= BZ - 0.04
                    else
                        inRange = math.abs(bx) <= BX - 0.04
                    end
                    if inRange then
                        local inx, inz = bx - tx, bz - tz
                        local inLen = math.sqrt(inx * inx + inz * inz)
                        if inLen > 0.05 then
                            inx, inz = inx / inLen, inz / inLen
                            local outx, outz = px - bx, pz - bz
                            local outLen = math.sqrt(outx * outx + outz * outz)
                            if outLen > 0.05 then
                                outx, outz = outx / outLen, outz / outLen
                                local gx, gz = tx - inx * D, tz - inz * D
                                if math.abs(gx) <= BX and math.abs(gz) <= BZ then
                                    local ax, az = gx - cx, gz - cz
                                    local cueLen = math.sqrt(ax * ax + az * az)
                                    if cueLen > 0.02 then
                                        ax, az = ax / cueLen, az / cueLen
                                        local cut = ax * inx + az * inz
                                        if cut > 0.25 then
                                            local _, _, key = Physics.Predict(balls, cx, cz, ax, az)
                                            if
                                                key == ti
                                                and not blocked(tx, tz, bx, bz, ti, 1)
                                                and not blocked(bx, bz, px, pz, ti, 1)
                                            then
                                                local totalLen = inLen + outLen
                                                cands[#cands + 1] = {
                                                    ti = ti,
                                                    pi = pi,
                                                    ax = ax,
                                                    az = az,
                                                    cut = cut,
                                                    cueLen = cueLen,
                                                    potLen = totalLen,
                                                    score = cut * 4 - cueLen * 0.06 - totalLen * 0.05 - 0.75,
                                                    gx = gx,
                                                    gz = gz,
                                                    tx = tx,
                                                    tz = tz,
                                                    bank = true,
                                                }
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(cands, function(a, b)
        return a.score > b.score
    end)
    return cands
end

nextPrediction = function(snap, sFinal, balls, maxPower)
    local nb = layoutAfter(sFinal, balls)
    if not nb[1] then
        return nil
    end
    local remain = 0
    for i = 2, 16 do
        if nb[i] then
            remain = remain + (1)
        end
    end
    if remain == 0 then
        return nil
    end
    local grp = snap.group
    if snap.mode == "EightBall" and snap.ruleAware and not grp then
        local hasSolid, hasStripe = false, false
        for _, v in sFinal.Potted do
            if v >= 1 and v <= 7 then
                hasSolid = true
            elseif v >= 9 and v <= 15 then
                hasStripe = true
            end
        end
        if hasSolid and not hasStripe then
            grp = "Solids"
        elseif hasStripe and not hasSolid then
            grp = "Stripes"
        end
    end
    local ns = {
        balls = nb,
        mode = snap.mode,
        group = grp,
        ruleAware = snap.ruleAware,
        practiceOrder = snap.practiceOrder,
        sig = snap.sig .. "|next",
        playing = false,
    }
    local res = solve(ns, maxPower, true)
    if not res then
        return nil
    end
    return {
        ti = res.ti,
        pi = res.pi,
        ax = res.ax,
        az = res.az,
        power = res.power,
        bank = res.bank,
        gx = res.gx,
        gz = res.gz,
        cut = res.cut,
        cueLen = res.cueLen,
        potLen = res.potLen,
        pathCue = res.pathCue,
        pathTarget = res.pathTarget,
        fallback = res.fallback,
        breakShot = res.breakShot,
        kick = res.kick,
    }
end

solve = function(snap, maxPower, light)
    local balls = snap.balls
    local cands = buildCandidates(snap)
    if #cands == 0 then
        return findFallback(snap, maxPower, light)
    end

    local grid = {}
    local p, step = 0.1, 0.055
    if light then
        p, step = 0.12, 0.085
    end
    while p < maxPower - 0.001 do
        grid[#grid + 1] = p
        p = p + (step)
    end
    grid[#grid + 1] = maxPower

    local lookahead = settings.lookahead and not light
    local maxCands = light and 5 or 12
    local maxPts = light and 55 or 90
    local maxSuccess = lookahead and 4 or 1

    local best, bestScore = nil, -math.huge
    local successes = 0

    local function evaluate(snapIn, c, ballsIn, pw, maxPowerIn, maxPtsIn)
        local sFinal, pathCue, pathTarget = simulate(ballsIn, c.ax, c.az, pw, c.ti, true, maxPtsIn)
        if not pottedOk(snapIn, sFinal, c.ti) then
            return nil
        end
        local cand = {
            ti = c.ti,
            pi = c.pi,
            ax = c.ax,
            az = c.az,
            cut = c.cut,
            cueLen = c.cueLen,
            potLen = c.potLen,
            power = pw,
            pathCue = pathCue,
            pathTarget = pathTarget,
            sig = snapIn.sig,
            endX = sFinal.X[1],
            endZ = sFinal.Z[1],
            bank = c.bank,
            gx = c.gx,
            gz = c.gz,
            tx = c.tx,
            tz = c.tz,
            potted = table.clone(sFinal.Potted),
            fallback = false,
            breakShot = false,
            kick = false,
        }
        if not lookahead then
            return cand
        end
        local remain = 0
        for i = 2, 16 do
            if ballsIn[i] and not hasValue(sFinal.Potted, i - 1) then
                remain = remain + (1)
            end
        end
        local nx = nextPrediction(snapIn, sFinal, ballsIn, maxPowerIn)
        cand.nextShot = nx
        local base = c.cut * 4 - c.cueLen * 0.06 - c.potLen * 0.05 - (c.bank and 0.75 or 0) - pw * 0.9
        local score = base
        if remain == 0 then
            score = score + (1.2)
        elseif nx then
            local nq
            if nx.fallback then
                nq = -1.2
            else
                nq = nx.cut * 4
                    - (nx.cueLen or 0) * 0.06
                    - (nx.potLen or 0) * 0.05
                    - (nx.bank and 0.75 or 0)
                    - nx.power * 1.3
                nq = math.clamp(nq, -2.5, 3.2)
            end
            score = score + (nq * 0.55)
        else
            score = score - (1.4)
        end
        cand.score = score
        return cand
    end

    for ci, c in ipairs(cands) do
        if ci > maxCands or successes >= maxSuccess then
            break
        end
        if ci % 2 == 0 then
            task.wait()
        end
        local prevFail = nil
        for _, pw in grid do
            local sim = simulate(balls, c.ax, c.az, pw, c.ti, false)
            if pottedOk(snap, sim, c.ti) then
                local final = pw
                if prevFail then
                    local lo, hi = prevFail, pw
                    for _ = 1, 5 do
                        local mid = (lo + hi) / 2
                        local s2 = simulate(balls, c.ax, c.az, mid, c.ti, false)
                        if pottedOk(snap, s2, c.ti) then
                            hi = mid
                        else
                            lo = mid
                        end
                    end
                    final = math.min(hi + 0.012, maxPower)
                end
                local cand = evaluate(snap, c, balls, final, maxPower, maxPts)
                if not cand then
                    cand = evaluate(snap, c, balls, pw, maxPower, maxPts)
                end
                if cand then
                    if not lookahead then
                        return cand
                    end
                    if not best or cand.score > bestScore then
                        best, bestScore = cand, cand.score
                    end
                    local nx = cand.nextShot
                    local weakNext = (not nx)
                        or nx.fallback
                        or (nx.cut or 1) < 0.72
                        or (nx.power or 0) > 0.55
                        or nx.bank
                    if weakNext and final + 0.11 <= maxPower + 0.001 then
                        local upw = math.min(final + 0.13, maxPower)
                        local cand2 = evaluate(snap, c, balls, upw, maxPower, maxPts)
                        if cand2 and cand2.score > bestScore then
                            best, bestScore = cand2, cand2.score
                        end
                    end
                    successes = successes + (1)
                    break
                end
            end
            prevFail = pw
        end
    end

    if best then
        return best
    end
    return findFallback(snap, maxPower, light)
end

-- ============================================================================
-- Auto ball-in-hand
-- ============================================================================
local function bestCuePlacement(balls, snap, maxPower)
    if not balls[1] then
        return nil
    end
    local function canPlace(x, z)
        if math.abs(x) > BX - 0.02 or math.abs(z) > BZ - 0.02 then
            return false
        end
        local ok, res = pcall(Physics.CanPlace, balls, x, z, 1)
        return ok and res == true
    end
    local function withCue(x, z)
        local nb = {}
        for i = 1, 16 do
            if balls[i] then
                nb[i] = { balls[i][1], balls[i][2] }
            end
        end
        nb[1] = { x, z }
        return nb
    end

    local targets = eligibleTargets(snap)
    local posList, seen = {}, {}
    local function addPos(x, z, bonus)
        if not canPlace(x, z) then
            return
        end
        local kx, kz = math.floor(x * 10 + 0.5), math.floor(z * 10 + 0.5)
        local key = kx .. ":" .. kz
        if seen[key] then
            return
        end
        seen[key] = true
        posList[#posList + 1] = { x = x, z = z, bonus = bonus or 0 }
    end

    for _, ti in ipairs(targets) do
        local T = balls[ti]
        if T then
            for _, pk in Cfg.Pockets do
                local ddx, ddz = pk[1] - T[1], pk[2] - T[2]
                local potLen = math.sqrt(ddx * ddx + ddz * ddz)
                if potLen > 0.1 then
                    local dirx, dirz = ddx / potLen, ddz / potLen
                    local gx, gz = T[1] - dirx * D, T[2] - dirz * D
                    for _, dist in ipairs({ 1.1, 1.8, 2.7 }) do
                        local x = T[1] - dirx * (D + dist)
                        local z = T[2] - dirz * (D + dist)
                        if
                            canPlace(x, z)
                            and not lineBlocked(balls, x, z, gx, gz, 1, ti)
                            and not lineBlocked(balls, T[1], T[2], pk[1], pk[2], 1, ti)
                        then
                            local near = math.abs(dist - 1.8)
                            addPos(x, z, 2.0 - near * 0.6 - potLen * 0.04)
                        end
                    end
                end
            end
        end
    end

    for gx = -4.8, 4.8, 2.4 do
        for gz = -2.4, 2.4, 2.4 do
            addPos(gx, gz, 0)
        end
    end

    table.sort(posList, function(a, b)
        return a.bonus > b.bonus
    end)
    local maxTry = math.min(#posList, 8)
    local bestX, bestZ, bestScore = nil, nil, -math.huge
    for i = 1, maxTry do
        local pos = posList[i]
        local ns = {
            balls = withCue(pos.x, pos.z),
            mode = snap.mode,
            group = snap.group,
            ruleAware = snap.ruleAware,
            practiceOrder = snap.practiceOrder,
            sig = snap.sig .. "|place" .. i,
            playing = false,
        }
        local res = solve(ns, maxPower, true)
        local score = pos.bonus * 0.1
        if res then
            if res.fallback then
                score = score + (0.5 - (res.power or 0) * 0.3)
            else
                score = score + (8)
                    + (res.cut or 1) * 4
                    - (res.power or 0) * 3
                    - (res.bank and 2 or 0)
                    - (res.cueLen or 0) * 0.05
            end
        end
        if score > bestScore then
            bestScore = score
            bestX, bestZ = pos.x, pos.z
        end
        if bestScore >= 10 and i >= 3 then
            break
        end
        if i % 2 == 0 then
            task.wait()
        end
    end
    return bestX, bestZ
end

-- ============================================================================
-- Guide overlay
-- ============================================================================
local guideFolder = nil
local ghostPart = nil
local nextGhostPart = nil
local cueStopPart = nil
local highlight = nil
local nextHighlight = nil
local pathPools = {}
local shownGuideKey = nil
local POOL_NAMES = { "cue", "target", "nextCue", "nextTarget" }

local function resetGuide()
    if guideFolder then
        guideFolder:Destroy()
    end
    guideFolder = nil
    ghostPart = nil
    nextGhostPart = nil
    cueStopPart = nil
    highlight = nil
    nextHighlight = nil
    pathPools = {}
    shownGuideKey = nil
end

local function hideGuide()
    if ghostPart then
        ghostPart.Transparency = 1
    end
    if nextGhostPart then
        nextGhostPart.Transparency = 1
    end
    if cueStopPart then
        cueStopPart.Transparency = 1
    end
    if highlight then
        highlight.Enabled = false
    end
    if nextHighlight then
        nextHighlight.Enabled = false
    end
    for _, pool in pairs(pathPools) do
        for _, part in pool do
            part.Transparency = 1
        end
    end
    shownGuideKey = nil
end

local function makeBallPart(parent, name, color)
    local part = Instance.new("Part")
    part.Name = name
    part.Shape = Enum.PartType.Ball
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.CastShadow = false
    part.Material = Enum.Material.Neon
    part.Color = color
    part.Size = Vector3.new(0.05, 0.05, 0.05)
    part.Transparency = 1
    part.Parent = parent
    return part
end

local function ensureGuide()
    if guideFolder and guideFolder.Parent then
        return
    end
    pathPools = {}
    guideFolder = Instance.new("Folder")
    guideFolder.Name = "SN_BilliardGuide"
    guideFolder.Parent = Workspace

    ghostPart = makeBallPart(guideFolder, "GhostBall", Color3.fromRGB(70, 255, 160))
    nextGhostPart = makeBallPart(guideFolder, "NextGhostBall", Color3.fromRGB(255, 160, 60))
    cueStopPart = makeBallPart(guideFolder, "CueStop", Color3.fromRGB(200, 230, 255))

    highlight = Instance.new("Highlight")
    highlight.Name = "TargetHighlight"
    highlight.FillColor = Color3.fromRGB(70, 255, 160)
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.FillTransparency = 0.7
    highlight.OutlineTransparency = 0.05
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Enabled = false
    highlight.Parent = guideFolder

    nextHighlight = Instance.new("Highlight")
    nextHighlight.Name = "NextTargetHighlight"
    nextHighlight.FillColor = Color3.fromRGB(255, 160, 60)
    nextHighlight.OutlineColor = Color3.fromRGB(255, 235, 160)
    nextHighlight.FillTransparency = 0.7
    nextHighlight.OutlineTransparency = 0.08
    nextHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    nextHighlight.Enabled = false
    nextHighlight.Parent = guideFolder

    for _, name in POOL_NAMES do
        pathPools[name] = {}
    end
end

local function newPathPart(poolName)
    local pool = pathPools[poolName]
    if not pool then
        pool = {}
        pathPools[poolName] = pool
    end
    local part = Instance.new("Part")
    part.Name = "SN_Path_" .. poolName
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.CastShadow = false
    part.Material = Enum.Material.Neon
    part.Size = Vector3.new(0.05, 0.05, 0.05)
    part.Transparency = 0.4
    part.Parent = guideFolder
    table.insert(pool, part)
    return part
end

local function drawPath(V, points, color, poolName, alpha)
    local pool = pathPools[poolName]
    if not pool then
        pool = {}
        pathPools[poolName] = pool
    end
    if not points or #points < 2 then
        for _, part in pool do
            part.Transparency = 1
        end
        return
    end
    local scale = V.Scale or 1
    local thick = 0.06 * scale
    local used = 0
    for i = 1, #points - 1 do
        if used >= 140 then
            break
        end
        local a = points[i]
        local b = points[i + 1]
        local wa = V:ToWorld(a[1], a[2], R + 0.05)
        local wb = V:ToWorld(b[1], b[2], R + 0.05)
        local dist = (wb - wa).Magnitude
        if dist > 0.04 then
            used = used + (1)
            local part = pool[used]
            if not part then
                part = newPathPart(poolName)
            end
            part.Color = color
            part.Size = Vector3.new(thick, thick, dist)
            part.CFrame = CFrame.lookAt((wa + wb) / 2, wb)
            part.Transparency = alpha or 0.35
        end
    end
    for i = used + 1, #pool do
        pool[i].Transparency = 1
    end
end

local function showGuide(d, shot, force)
    local V = d.View
    if not V or not V.Scale then
        return
    end
    local nx = shot.nextShot
    local key = tostring(shot.sig)
        .. "|"
        .. tostring(shot.ti)
        .. "|"
        .. tostring(shot.pi)
        .. string.format("|%.3f", shot.power)
        .. "|"
        .. tostring(shot.bank)
        .. ":"
        .. tostring(shot.fallback)
        .. ":"
        .. tostring(shot.kick)
        .. "|next="
        .. (
            nx
                and (
                    tostring(nx.ti)
                    .. ":"
                    .. tostring(nx.pi)
                    .. string.format(":%.3f", nx.power)
                    .. ":"
                    .. tostring(nx.bank)
                    .. ":"
                    .. tostring(nx.fallback)
                    .. ":"
                    .. tostring(nx.kick)
                )
            or "-"
        )
        .. "|showNext="
        .. tostring(settings.showNext)
    if not force and shownGuideKey == key and guideFolder and guideFolder.Parent then
        return
    end
    shownGuideKey = key
    ensureGuide()
    local scale = V.Scale

    local p = V:ToWorld(shot.gx, shot.gz, R)
    ghostPart.Size = Vector3.new(D, D, D) * scale
    ghostPart.CFrame = CFrame.new(p)
    ghostPart.Transparency = 0.45

    local targetPart = V.Parts and V.Parts[shot.ti]
    highlight.Adornee = targetPart
    highlight.Enabled = targetPart ~= nil

    drawPath(V, shot.pathCue, Color3.fromRGB(90, 200, 255), "cue", 0.35)
    drawPath(V, shot.pathTarget, Color3.fromRGB(70, 255, 160), "target", 0.3)

    if shot.endX and shot.endZ then
        local sp = V:ToWorld(shot.endX, shot.endZ, R + 0.06)
        cueStopPart.Size = Vector3.new(D * 0.62, D * 0.62, D * 0.62) * scale
        cueStopPart.CFrame = CFrame.new(sp)
        cueStopPart.Transparency = 0.2
    else
        cueStopPart.Transparency = 1
    end

    if settings.showNext and nx then
        local np = V:ToWorld(nx.gx, nx.gz, R)
        nextGhostPart.Size = Vector3.new(D, D, D) * scale
        nextGhostPart.CFrame = CFrame.new(np)
        nextGhostPart.Transparency = 0.55

        local nTargetPart = V.Parts and V.Parts[nx.ti]
        nextHighlight.Adornee = nTargetPart
        nextHighlight.Enabled = nTargetPart ~= nil

        drawPath(V, nx.pathCue, Color3.fromRGB(255, 150, 50), "nextCue", 0.45)
        drawPath(V, nx.pathTarget, Color3.fromRGB(255, 225, 80), "nextTarget", 0.42)
    else
        nextGhostPart.Transparency = 1
        nextHighlight.Enabled = false
        drawPath(V, nil, Color3.fromRGB(255, 150, 50), "nextCue", 0.45)
        drawPath(V, nil, Color3.fromRGB(255, 225, 80), "nextTarget", 0.42)
    end
end

-- ============================================================================
-- Fire
-- ============================================================================
local function fireShot(d, shot)
    if not shot then
        return false, "no shot"
    end
    local cur = getAimState()
    if cur ~= d then
        return false, "aim state berubah"
    end
    if d.Placing or d.Power then
        return false, "sedang sibuk"
    end
    local snap = snapshot(d, settings.ruleAware, settings.practiceOrder)
    if not snap or snap.sig ~= shot.sig then
        return false, "posisi bola berubah"
    end
    if d.View.Playing then
        return false, "bola masih bergerak"
    end
    d.TX, d.TZ = shot.ax, shot.az
    d.DX, d.DZ = shot.ax, shot.az
    d.Dirty = true
    AimController.Stop(true)
    local ok, err = pcall(function()
        d.OnShoot(shot.ax, shot.az, shot.power, d.X, d.Z)
    end)
    if not ok then
        return false, tostring(err)
    end
    return true
end

-- ============================================================================
-- Auto detect / auto recover
-- ============================================================================
local lastView = nil
local lastAimSeen = 0
local lastRecoverTry = 0
local viewLookup = nil
local recoverCount = 0

local function findViewLookup()
    if viewLookup then
        local ok, aliveLookup = pcall(function()
            for _, V in viewLookup do
                if typeof(V) == "table" and (V.State ~= nil or V.Seated ~= nil or V.Holding ~= nil) then
                    return true
                end
            end
            return false
        end)
        if ok and aliveLookup then
            return viewLookup
        end
        viewLookup = nil
    end
    if not BRemote then
        return nil
    end
    local okC, conns = pcall(getconnections, BRemote.OnClientEvent)
    if not okC or typeof(conns) ~= "table" then
        return nil
    end
    for _, c in conns do
        local okF, f = pcall(function()
            return c.Function
        end)
        if okF and typeof(f) == "function" then
            local okU, ups = pcall(getupvalues, f)
            if okU and typeof(ups) == "table" then
                for _, u in ups do
                    if
                        typeof(u) == "table"
                        and typeof(u.West) == "table"
                        and typeof(u.East) == "table"
                        and (u.West.State ~= nil or u.West.Seated ~= nil or u.West.Holding ~= nil)
                    then
                        viewLookup = u
                        return viewLookup
                    end
                end
            end
        end
    end
    return nil
end

local function mySeatView()
    local lookup = findViewLookup()
    if not lookup then
        return nil, nil
    end
    for _, V in lookup do
        local okS, seat = pcall(function()
            return V:SeatIndex()
        end)
        if okS and seat ~= nil and V.State then
            return V, seat
        end
    end
    return nil, nil
end

local isApproaching = function()
    if not TableApproach then
        return false
    end
    local ok, ups = pcall(getupvalues, TableApproach.Start)
    if not ok or typeof(ups) ~= "table" then
        return false
    end
    local function isWalkState(w)
        return typeof(w) == "table" and w.Humanoid ~= nil and w.Goal ~= nil
    end
    for _, u in ups do
        if isWalkState(u) then
            return true
        elseif typeof(u) == "function" then
            local ok2, ups2 = pcall(getupvalues, u)
            if ok2 and typeof(ups2) == "table" then
                for _, w in ups2 do
                    if isWalkState(w) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function hudVisible()
    local ok, res = pcall(function()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local g = pg and pg:FindFirstChild("BilliardHUD")
        return g ~= nil and g.Enabled == true
    end)
    return ok and res == true
end

local function recoverOnShoot(V)
    return function(dx, dz, power, x, z)
        if BilliardHUD and type(BilliardHUD.PauseTimer) == "function" then
            pcall(BilliardHUD.PauseTimer)
        end
        if BRemote then
            pcall(function()
                BRemote:FireServer("Shoot", V.Id, dx, dz, power, x, z)
            end)
        end
    end
end

local function tryRecover(V)
    if not V or not V.Folder or not V.Folder.Parent then
        return false
    end
    local st = V.State
    if not st or st.Phase ~= "Playing" or V.Playing then
        return false
    end
    local okSeat, seat = pcall(function()
        return V:SeatIndex()
    end)
    if not okSeat or seat == nil or st.Turn ~= seat then
        return false
    end
    if Workspace:GetAttribute("LayoutSwitching") == true then
        return false
    end
    if isApproaching() then
        return false
    end
    local hrp = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return false
    end
    local okPos, center = pcall(function()
        return V:ToWorld(0, 0, 0)
    end)
    if not okPos or not center then
        return false
    end
    if (hrp.Position - center).Magnitude > 16 then
        return false
    end
    if AimController.HasCamera() then
        return false
    end
    local ok, done = pcall(function()
        if not AimController.EnterOverhead(V) then
            return false
        end
        AimController.Start(V, {
            CanPlace = st.BallInHand,
            OnShoot = recoverOnShoot(V),
        })
        return true
    end)
    if ok and done then
        recoverCount = recoverCount + (1)
        print("[Billiard] auto-recover aim #" .. recoverCount)
        return true
    end
    return false
end

-- ============================================================================
-- Main loop
-- ============================================================================
local cleaned = false
local connection = nil

local function alive()
    return Hub.Alive ~= false
end

local function cleanup()
    if cleaned then
        return
    end
    cleaned = true
    if connection then
        connection:Disconnect()
        connection = nil
    end
    resetGuide()
end

local function tick()
    local now = os.clock()
    if not alive() then
        cleanup()
        return
    end
    if not S.billiardEnabled then
        hideGuide()
        setStatus("Billiard Aim: OFF")
        return
    end
    if not ensureGameRefs() then
        setStatus("Billiard Aim: menunggu game...")
        return
    end

    local d = getAimState()
    if d and d.View then
        lastView = d.View
        lastAimSeen = now
    end
    if not d or not d.View or not d.View.Folder then
        lastSigRequested = nil
        currentShot = nil
        pendingSnap = false
        pendingFire = false
        shotReadyAt = 0
        hideGuide()
        setShotText("Belum ada bidikan")
        setNextText("Berikutnya: -")
        local meView, meSeat = mySeatView()
        local st = meView and meView.State
        if st and st.Phase == "Playing" then
            if meView.Playing then
                setStatus("Status: bola masih bergerak...")
            elseif st.Turn == meSeat then
                if now - lastAimSeen >= 1.2 and now - lastRecoverTry >= 1.5 then
                    lastRecoverTry = now
                    tryRecover(meView)
                end
                setStatus("Status: giliranmu - menyiapkan bidikan...")
            else
                setStatus("Status: menunggu giliran lawan...")
            end
        elseif meView then
            setStatus("Status: di meja billiard - menunggu game mulai...")
        elseif hudVisible() then
            setStatus("Status: mendeteksi billiard...")
        else
            setStatus("Status: di luar billiard - auto detect aktif")
        end
        return
    end

    local V = d.View
    if d.Placing then
        hideGuide()
        pendingSnap = false
        local snap = snapshot(d, settings.ruleAware, settings.practiceOrder)
        if snap then
            setRuleText(describeRule(snap))
        end
        if not settings.autoPlace then
            pendingFire = false
            setStatus("Status: letakkan cue ball dulu")
            return
        end
        setStatus("Status: menempatkan cue ball otomatis...")
        setShotText("Mencari posisi cue ball terbaik...")
        setNextText("Berikutnya: -")
        if snap and not placingBusy and (now - lastPlaceFailAt) > 1.0 then
            local psig = snap.sig
            if placedSig ~= psig or (now - placedAt) > 2.5 then
                placingBusy = true
                local solverSnap = snap
                task.spawn(function()
                    local ok, px, pz = pcall(bestCuePlacement, solverSnap.balls, solverSnap, settings.maxPower)
                    placingBusy = false
                    if not ok then
                        lastPlaceFailAt = os.clock()
                        print("[Billiard] place error: " .. tostring(px))
                        return
                    end
                    if not px or not alive() then
                        if alive() then
                            lastPlaceFailAt = os.clock()
                        end
                        return
                    end
                    local cur = getAimState()
                    if not cur or not cur.Placing or not cur.View then
                        return
                    end
                    local cs = snapshot(cur, settings.ruleAware, settings.practiceOrder)
                    if not cs or cs.sig ~= psig then
                        return
                    end
                    cur.X, cur.Z = px, pz
                    pcall(function()
                        cur.View:SetCueBall(px, pz)
                    end)
                    cur.Placing = false
                    cur.Locked = false
                    cur.Dirty = true
                    placedSig = psig
                    placedAt = os.clock()
                    placeCount = placeCount + (1)
                    currentShot = nil
                    lastSigRequested = nil
                    lastPlaceFailAt = 0
                    print(string.format("[Billiard] cue ball ditempatkan otomatis di %.2f, %.2f", px, pz))
                end)
            end
        end
        return
    end
    if V.Playing then
        hideGuide()
        pendingSnap = false
        pendingFire = false
        setStatus("Status: bola masih bergerak...")
        return
    end

    if forceRecalc then
        forceRecalc = false
        lastSigRequested = nil
        currentShot = nil
    end

    local snap = snapshot(d, settings.ruleAware, settings.practiceOrder)
    if not snap then
        hideGuide()
        return
    end
    setRuleText(describeRule(snap))

    if snap.sig ~= lastSigRequested and (now - lastSolveFailAt) > 1.5 then
        lastSigRequested = snap.sig
        currentShot = nil
        shownGuideKey = nil
        shotReadyAt = 0
        pendingSnap = false
        pendingFire = false
        setStatus("Status: menghitung bidikan terbaik...")
        setShotText("Menganalisa meja...")
        setNextText("Berikutnya: -")
        local solverSnap = snap
        task.spawn(function()
            local ok, res = pcall(solve, solverSnap, settings.maxPower, false)
            if not alive() or lastSigRequested ~= solverSnap.sig then
                return
            end
            if not ok then
                lastSolveFailAt = os.clock()
                lastSigRequested = nil
                currentShot = nil
                setShotText("Gagal menghitung bidikan, coba lagi...")
                setStatus("Status: error solver: " .. tostring(res))
                print("[Billiard] solver error: " .. tostring(res))
                return
            end
            currentShot = res
            shotReadyAt = os.clock()
            if res then
                local title = shotTitle(res)
                local pct = math.floor(res.power * 100 + 0.5)
                local nextTxt = nextTextFor(res.nextShot)
                setNextText(nextTxt)
                if res.fallback then
                    print(string.format("[Billiard] %s -> target #%d, power %d%% | next: %s", title, res.ti - 1, pct, nextTxt))
                    setShotText(string.format("%s: #%d | power %d%%", title, res.ti - 1, pct))
                else
                    print(string.format(
                        "[Billiard] target #%d -> %s, power %d%%, cut %.2f | next: %s",
                        res.ti - 1,
                        title,
                        pct,
                        res.cut,
                        nextTxt
                    ))
                    setShotText(string.format("Target: #%d -> %s | power %d%%", res.ti - 1, title, pct))
                end
                setStatus("Status: bidikan siap")
            else
                setShotText("Tidak ada tembakan terverifikasi")
                setStatus("Status: tidak ada bidikan jelas")
                print("[Billiard] no verified shot for this layout")
            end
        end)
    end

    local shot = currentShot
    if shot and shot.sig == snap.sig then
        if (settings.autoAim or pendingSnap) and d.Power == nil then
            if d.TX ~= shot.ax or d.TZ ~= shot.az or d.DX ~= shot.ax or d.DZ ~= shot.az then
                d.TX, d.TZ = shot.ax, shot.az
                d.DX, d.DZ = shot.ax, shot.az
                d.Dirty = true
            end
        end
        if pendingSnap then
            pendingSnap = false
        end

        if settings.showGuide then
            showGuide(d, shot, false)
        else
            hideGuide()
        end

        do
            local effectiveAuto = settings.fullAuto or settings.autoShoot
            local take = pendingFire
            local autoReady = effectiveAuto
                and snap.sig ~= lastFiredSig
                and (now - shotReadyAt) >= settings.delay
            if take and d.Power ~= nil then
                pendingFire = false
                setStatus("Status: lepas klik mouse dulu")
            elseif take or autoReady then
                if (now - lastFiredAt) < 0.5 then
                    pendingFire = false
                else
                    pendingFire = false
                    local ok, err = fireShot(d, shot)
                    if ok then
                        lastFiredSig = snap.sig
                        lastFiredAt = now
                        shotReadyAt = 0
                        currentShot = nil
                        hideGuide()
                        setStatus("Status: menembak!")
                        local title = shotTitle(shot)
                        local pct = math.floor(shot.power * 100 + 0.5)
                        setShotText(string.format("Ditembak: #%d -> %s | power %d%%", shot.ti - 1, title, pct))
                        setNextText("Berikutnya: -")
                        print(string.format("[Billiard] fired target #%d -> %s power %d%%", shot.ti - 1, title, pct))
                    else
                        setStatus("Status: gagal menembak (" .. tostring(err) .. ")")
                    end
                end
            elseif effectiveAuto and snap.sig ~= lastFiredSig then
                local remain = settings.delay - (now - shotReadyAt)
                if remain > 0 then
                    setStatus(string.format("Status: menembak dalam %.1fs...", remain))
                end
            end
        end
    else
        hideGuide()
        if pendingFire then
            setStatus("Status: menunggu hasil analisa...")
        end
    end
end

connection = RunService.RenderStepped:Connect(function()
    if not alive() then
        cleanup()
        return
    end
    local ok, err = pcall(tick)
    if not ok then
        print("[Billiard] loop error: " .. tostring(err))
    end
end)
track(connection)

-- hotkeys
track(UIS.InputBegan:Connect(function(input, gp)
    if gp or not alive() or not S.billiardEnabled then
        return
    end
    if input.KeyCode == Enum.KeyCode.Q then
        pendingSnap = true
    elseif input.KeyCode == Enum.KeyCode.T then
        pendingFire = true
    elseif input.KeyCode == Enum.KeyCode.F then
        settings.fullAuto = not settings.fullAuto
        S.billiardFullAuto = settings.fullAuto
        setBtn(fullAutoBtn, "Full Auto", settings.fullAuto)
        forceRecalc = true
    elseif input.KeyCode == Enum.KeyCode.R then
        settings.autoShoot = not settings.autoShoot
        S.billiardAutoShoot = settings.autoShoot
        setBtn(autoShootBtn, "Auto Shoot", settings.autoShoot)
    elseif input.KeyCode == Enum.KeyCode.G then
        settings.showGuide = not settings.showGuide
        S.billiardShowGuide = settings.showGuide
        setBtn(guideBtn, "Show Guide", settings.showGuide)
        if not settings.showGuide then
            hideGuide()
        else
            forceRecalc = true
        end
    end
end))

-- expose
getgenv().DiLBilliard = {
    settings = settings,
    fire = function() pendingFire = true end,
    snap = function() pendingSnap = true end,
    recalc = function() forceRecalc = true end,
}

track({
    Disconnect = function()
        cleanup()
    end
})

return true