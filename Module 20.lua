local env = (getgenv and getgenv()) or nil
local Hub = env and env.__ui_bridge
if not Hub then return end

local Svc, S, THEME, UI, F = Hub.Services, Hub.State, Hub.THEME, Hub.UI, Hub.Funcs
local track = F.TrackConn or function(c) return c end
local Workspace = Svc.Workspace
local player = S.player
local randomString = F.randomString or function(n) return tostring(math.random(100000, 999999)) end

local poolPage = UI.poolPage or F.registerTab("POOL", 240)
UI.poolPage = poolPage
poolPage.CanvasSize = UDim2.new(0, 0, 0, 240)

S.billiardEnabled = (S.billiardEnabled == true)
S.billiardBounces = math.clamp(tonumber(S.billiardBounces) or 3, 1, 6)

-- ============================================================================
-- BILLIARD AIM OVERLAY
-- Reads the game's own thin teal aim line near the white cue ball (Part, Beam
-- or Trail), or falls back to the cue stick direction, then extends it into a
-- long line with cushion bounces inside the table felt, the ghost ball, the
-- target ball path and the cue ball deflection.
-- Works for center-ball hits only (the game has no cue spin).
-- ============================================================================

local statusLbl = Instance.new("TextLabel", poolPage)
statusLbl.Size = UDim2.new(0.9, 0, 0, 16)
statusLbl.Position = UDim2.new(0.05, 0, 0, 8)
statusLbl.BackgroundTransparency = 1
statusLbl.Font = Enum.Font.GothamMedium
statusLbl.TextSize = 10
statusLbl.TextColor3 = THEME.SUBTEXT
statusLbl.TextXAlignment = Enum.TextXAlignment.Left
statusLbl.Text = "Billiard Aim: OFF"

local billiardBtn = F.createButton(poolPage, "Billiard Aim: OFF", 28, THEME.CARD)

local hintLbl = Instance.new("TextLabel", poolPage)
hintLbl.Size = UDim2.new(0.9, 0, 0, 44)
hintLbl.Position = UDim2.new(0.05, 0, 0, 118)
hintLbl.BackgroundTransparency = 1
hintLbl.Font = Enum.Font.GothamMedium
hintLbl.TextSize = 9
hintLbl.TextWrapped = true
hintLbl.TextColor3 = THEME.SUBTEXT
hintLbl.TextXAlignment = Enum.TextXAlignment.Left
hintLbl.TextYAlignment = Enum.TextYAlignment.Top
hintLbl.Text = "ON: garis cyan = arah garis bidik game yang dipanjangkan + pantulan. Garis kuning = jalur bola target, garis putih = pantulan bola putih setelah tumbukan."

local function setToggleText()
    billiardBtn.Text = S.billiardEnabled and "Billiard Aim: ON" or "Billiard Aim: OFF"
end

billiardBtn.MouseButton1Click:Connect(function()
    S.billiardEnabled = not S.billiardEnabled
    setToggleText()
    if F.Notify then
        F.Notify("Billiard Aim", S.billiardEnabled and "Garis pantulan ON. Arahkan bidikan ke meja." or "Garis pantulan OFF.", 2)
    end
end)

F.createSlider(poolPage, "Pantulan", 64, 82, 1, 6, S.billiardBounces, function(v)
    S.billiardBounces = math.clamp(v, 1, 6)
end)

-- ===== Visual parts =====
local visualFolder = nil
local MAX_SEGMENTS = 22
local segParts = {}
local segCount = 0
local ghostPart = nil

local function ensureFolder()
    if not visualFolder or visualFolder.Parent == nil then
        visualFolder = Instance.new("Folder")
        visualFolder.Name = randomString(10)
        visualFolder.Parent = Workspace
    end
    return visualFolder
end

local function makeSegPart()
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.Massless = true
    p.Material = Enum.Material.Neon
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Shape = Enum.PartType.Block
    p.Transparency = 1
    p.Color = Color3.fromRGB(0, 220, 255)
    p.Parent = ensureFolder()
    return p
end

local function resetVisuals()
    for i = 1, #segParts do
        local p = segParts[i]
        if p and p.Parent then p.Transparency = 1 end
    end
    segCount = 0
    if ghostPart and ghostPart.Parent then ghostPart.Transparency = 1 end
end

local function addLine(a, b, color, thick)
    local d = b - a
    local len = d.Magnitude
    if len < 0.05 then return end
    if segCount >= MAX_SEGMENTS then return end
    segCount = segCount + 1
    local p = segParts[segCount]
    if not p or p.Parent == nil then
        p = makeSegPart()
        segParts[segCount] = p
    end
    local dir = d.Unit
    local mid = a + dir * (len * 0.5)
    p.Size = Vector3.new(thick, thick, len)
    p.CFrame = CFrame.lookAt(mid, Vector3.new(mid.X + dir.X, mid.Y, mid.Z + dir.Z), Vector3.yAxis)
    p.Color = color or Color3.fromRGB(0, 220, 255)
    p.Transparency = 0.1
end

local function showGhost(center, diameter)
    if not ghostPart or ghostPart.Parent == nil then
        ghostPart = Instance.new("Part")
        ghostPart.Anchored = true
        ghostPart.CanCollide = false
        ghostPart.CanTouch = false
        ghostPart.CanQuery = false
        ghostPart.CastShadow = false
        ghostPart.Massless = true
        ghostPart.Material = Enum.Material.SmoothPlastic
        ghostPart.Shape = Enum.PartType.Ball
        ghostPart.Color = Color3.fromRGB(255, 255, 255)
        ghostPart.Parent = ensureFolder()
    end
    ghostPart.Size = Vector3.new(diameter, diameter, diameter)
    ghostPart.CFrame = CFrame.new(center)
    ghostPart.Transparency = 0.55
end

-- ===== World scan =====
local ballCache = {}
local aimPartCache = {}
local aimBeamCache = {}
local objectBeamCache = {}
local stickCache = {}
local feltCache = nil
local debugParts = {}
local aimDebugParts = {}
local stickDebugParts = {}
local scanTime = -10
local debugDone = false
local debugReady = false

local function partInCharacter(part)
    local cur = part
    while cur and cur ~= Workspace do
        if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then return true end
        cur = cur.Parent
    end
    return false
end

local function isOwnOverlay(d)
    if visualFolder and d:IsDescendantOf(visualFolder) then return true end
    return false
end

local function isTeal(c)
    if not c then return false end
    if c.G < 0.4 or c.B < 0.4 then return false end
    if c.R > 0.75 then return false end
    return ((c.B - c.R) >= 0.12) or ((c.G - c.R) >= 0.12)
end

local function isWoody(c)
    if not c then return false end
    if c.R < 0.4 then return false end
    if c.R < c.G or c.G < c.B then return false end
    return (c.R - c.B) >= 0.1
end

local function candidateBall(part)
    if not part:IsA("BasePart") then return false end
    if part.Transparency >= 0.9 then return false end
    local sz = part.Size
    local mx = math.max(sz.X, math.max(sz.Y, sz.Z))
    local mn = math.min(sz.X, math.min(sz.Y, sz.Z))
    if mn < 0.2 or mx > 3.5 then return false end
    if part:IsA("MeshPart") then
        local mesh = string.lower(tostring(part.MeshId or ""))
        if string.find(mesh, "sphere", 1, true) or string.find(mesh, "ball", 1, true) then return true end
    end
    local mesh = part:FindFirstChildOfClass("SpecialMesh")
    if mesh and mesh.MeshType == Enum.MeshType.Sphere then return true end
    return (mx / mn) <= 1.3
end

-- Thin teal part = the game's aim line.
local function candidateAimPart(part)
    if not part:IsA("BasePart") then return false end
    if part.Transparency >= 0.95 then return false end
    if not isTeal(part.Color) then return false end
    local sz = part.Size
    local mx = math.max(sz.X, math.max(sz.Y, sz.Z))
    local mn = math.min(sz.X, math.min(sz.Y, sz.Z))
    if mx < 0.6 or mx > 80 then return false end
    if mn > math.max(0.8, mx * 0.2) then return false end
    return true
end

-- Long thin wooden part = cue stick.
local function candidateStick(part)
    if not part:IsA("BasePart") then return false end
    if part.Transparency >= 0.9 then return false end
    local sz = part.Size
    local sorted = { sz.X, sz.Y, sz.Z }
    table.sort(sorted)
    local mn, md, mx = sorted[1], sorted[2], sorted[3]
    if mx < 10 or mx > 90 then return false end
    if mn > 2.2 or md > 4.5 then return false end
    if not isWoody(part.Color) then return false end
    return true
end

local function candidateFelt(part)
    if not part:IsA("BasePart") then return false end
    if part.Transparency > 0.05 then return false end
    local sz = part.Size
    local lo = math.min(sz.X, sz.Z)
    local hi = math.max(sz.X, sz.Z)
    if lo < 20 or hi > 120 then return false end
    return true
end

local function beamEndpoints(d)
    local a0, a1 = d.Attachment0, d.Attachment1
    if not a0 or not a1 then return nil end
    local ok0, p0 = pcall(function() return a0.WorldPosition end)
    local ok1, p1 = pcall(function() return a1.WorldPosition end)
    if not ok0 or not ok1 or not p0 or not p1 then return nil end
    return p0, p1
end

local function lineEndpoints(d)
    local cs
    if d:IsA("Beam") or d:IsA("Trail") then
        cs = d.Color
    else
        return nil
    end
    local kps = cs and cs.Keypoints
    local kp = kps and kps[1]
    if not kp or not isTeal(kp.Value) then return nil end
    return beamEndpoints(d)
end

local function refreshWorld(cue, radius)
    local now = os.clock()
    if (now - scanTime) < 0.6 then return end
    scanTime = now
    local nextBalls, nextParts, nextBeams, nextSticks, nextObjBeams = {}, {}, {}, {}, {}
    local feltCands = {}
    local bestFelt, bestDiff = nil, math.huge
    local dbg = {}
    local ok, descs = pcall(function() return Workspace:GetDescendants() end)
    if not ok or type(descs) ~= "table" then return end
    local cuePos = cue and cue.Position or nil
    local targetTop = nil
    if cuePos and radius then targetTop = cuePos.Y - radius end

    for i = 1, #descs do
        local d = descs[i]
        if d:IsA("Beam") or d:IsA("Trail") then
            if not isOwnOverlay(d) then
                local p0, p1 = lineEndpoints(d)
                if p0 and p1 and cuePos then
                    local hd = Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z).Magnitude
                    if hd >= 0.6 and math.abs(p0.Y - cuePos.Y) < 5 then
                        nextBeams[#nextBeams + 1] = { a = p0, b = p1, name = lname }
                    end
                end
                local lname = string.lower(tostring(d.Name))
                if d:IsA("Beam") and string.find(lname, "object", 1, true) then
                    local q0, q1 = beamEndpoints(d)
                    if q0 and q1 and cuePos then
                        local hd = Vector3.new(q1.X - q0.X, 0, q1.Z - q0.Z).Magnitude
                        if hd >= 0.6 then
                            nextObjBeams[#nextObjBeams + 1] = { a = q0, b = q1 }
                        end
                    end
                end
            end
        elseif d:IsA("BasePart") and not isOwnOverlay(d) and not partInCharacter(d) then
            if candidateBall(d) then
                nextBalls[#nextBalls + 1] = d
            elseif candidateAimPart(d) then
                nextParts[#nextParts + 1] = d
            elseif candidateFelt(d) and targetTop and cuePos then
                local sz = d.Size
                local pos = d.Position
                local top = pos.Y + (sz.Y * 0.5)
                local okLocal, localPos = pcall(function() return d.CFrame:PointToObjectSpace(cuePos) end)
                local inside = okLocal and localPos
                    and math.abs(localPos.X) <= (sz.X * 0.5 + 2)
                    and math.abs(localPos.Z) <= (sz.Z * 0.5 + 2)
                if inside and top <= cuePos.Y + 0.5 and top >= cuePos.Y - 10 then
                    feltCands[#feltCands + 1] = d
                end
            end
            if candidateStick(d) then
                nextSticks[#nextSticks + 1] = d
            end
        end
    end
    ballCache = nextBalls
    aimPartCache = nextParts
    aimBeamCache = nextBeams
    objectBeamCache = nextObjBeams
    stickCache = nextSticks

    -- Choose the felt: the part that contains the most table balls, then the
    -- smallest area. This avoids floors and shadows that also sit under a ball.
    if #feltCands > 0 then
        local bestPart, bestContain, bestArea = nil, -1, math.huge
        for i = 1, #feltCands do
            local d = feltCands[i]
            local sz = d.Size
            local cf = d.CFrame
            local contain = 0
            for j = 1, #nextBalls do
                local b = nextBalls[j]
                if b.Parent then
                    local okL, lp = pcall(function() return cf:PointToObjectSpace(b.Position) end)
                    if okL and lp and math.abs(lp.X) <= sz.X * 0.5 and math.abs(lp.Z) <= sz.Z * 0.5 then
                        contain = contain + 1
                    end
                end
            end
            local area = sz.X * sz.Z
            if contain > bestContain or (contain == bestContain and area < bestArea) then
                bestContain = contain
                bestArea = area
                bestPart = d
            end
        end
        bestFelt = bestPart
    end
    feltCache = bestFelt

    -- Collect nearby info for one-shot debug output.
    local adbg, sdbg = {}, {}
    if cuePos and not debugDone then
        for i = 1, #descs do
            local d = descs[i]
            if d:IsA("BasePart") and not isOwnOverlay(d) and not candidateBall(d) then
                local dp = d.Position - cuePos
                local hd = math.sqrt(dp.X * dp.X + dp.Z * dp.Z)
                local sz = d.Size
                local top = d.Position.Y + (sz.Y * 0.5)
                local okL, lp = pcall(function() return d.CFrame:PointToObjectSpace(cuePos) end)
                local contains = okL and lp and math.abs(lp.X) <= sz.X * 0.5 and math.abs(lp.Z) <= sz.Z * 0.5
                if contains and top <= cuePos.Y + 0.5 and top >= cuePos.Y - 9 then
                    if #dbg < 30 then
                        dbg[#dbg + 1] = string.format("UNDER %s|%s|sz %.2f,%.2f,%.2f|pos %.1f,%.1f,%.1f|top %.2f|tr %.2f|col %d,%d,%d",
                            d.ClassName, tostring(d.Name), sz.X, sz.Y, sz.Z,
                            d.Position.X, d.Position.Y, d.Position.Z, top, d.Transparency,
                            math.floor(d.Color.R * 255), math.floor(d.Color.G * 255), math.floor(d.Color.B * 255))
                    end
                end
            end
        end
        for i = 1, #descs do
            local d = descs[i]
            if d:IsA("BasePart") and not isOwnOverlay(d) and candidateAimPart(d) then
                local sz = d.Size
                adbg[#adbg + 1] = string.format("%s|%s|sz %.2f,%.2f,%.2f|pos %.1f,%.1f,%.1f|col %d,%d,%d|tr %.2f",
                    d.ClassName, tostring(d.Name), sz.X, sz.Y, sz.Z,
                    d.Position.X, d.Position.Y, d.Position.Z,
                    math.floor(d.Color.R * 255), math.floor(d.Color.G * 255), math.floor(d.Color.B * 255),
                    d.Transparency)
            end
            if d:IsA("Beam") or d:IsA("Trail") then
                local cs = d.Color
                local kp = cs and cs.Keypoints and cs.Keypoints[1]
                local p0, p1 = lineEndpoints(d)
                if kp and #adbg < 12 then
                    adbg[#adbg + 1] = string.format("%s|%s|col %d,%d,%d|pts %s|att0 %s|att1 %s",
                        d.ClassName, tostring(d.Name),
                        math.floor(kp.Value.R * 255), math.floor(kp.Value.G * 255), math.floor(kp.Value.B * 255),
                        p0 and string.format("%.1f,%.1f,%.1f->%.1f,%.1f,%.1f", p0.X, p0.Y, p0.Z, p1.X, p1.Y, p1.Z) or "?",
                        tostring(d.Attachment0 and d.Attachment0.Name), tostring(d.Attachment1 and d.Attachment1.Name))
                end
            end
            if d:IsA("LineHandleAdornment") and #adbg < 16 then
                adbg[#adbg + 1] = string.format("LineHandleAdornment|%s|len %s|col %s|adornee %s",
                    tostring(d.Name), tostring(d.Length), tostring(d.Color), tostring(d.Adornee))
            end
        end
        for i = 1, #nextSticks do
            local d = nextSticks[i]
            local sz = d.Size
            sdbg[#sdbg + 1] = string.format("%s|%s|sz %.2f,%.2f,%.2f|pos %.1f,%.1f,%.1f|col %d,%d,%d",
                d.ClassName, tostring(d.Name), sz.X, sz.Y, sz.Z,
                d.Position.X, d.Position.Y, d.Position.Z,
                math.floor(d.Color.R * 255), math.floor(d.Color.G * 255), math.floor(d.Color.B * 255))
        end
    end
    debugParts = dbg
    aimDebugParts = adbg
    stickDebugParts = sdbg
    if cuePos then debugReady = true end
end

local function playerPos()
    local ch = player and player.Character
    if ch then
        local hrp = ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso")
        if hrp and hrp:IsA("BasePart") then return hrp.Position end
    end
    return nil
end

local function isWhiteBall(b)
    local c = b.Color
    local hi = math.max(c.R, math.max(c.G, c.B))
    local lo = math.min(c.R, math.min(c.G, c.B))
    return lo >= 0.72 and (hi - lo) <= 0.2
end

local function stickEnds(p)
    local cf = p.CFrame
    local sz = p.Size
    local axes = {
        { v = cf.RightVector, s = sz.X },
        { v = cf.UpVector, s = sz.Y },
        { v = cf.LookVector, s = sz.Z },
    }
    local axis, len = nil, 0
    for k = 1, 3 do
        local ax = axes[k]
        local hv = Vector3.new(ax.v.X, 0, ax.v.Z)
        local hl = hv.Magnitude
        if hl > 0.75 and ax.s > len then
            axis = hv / hl
            len = ax.s
        end
    end
    if not axis or len < 8 then return nil end
    local half = len * 0.5
    local c = p.Position
    return c + axis * half, c - axis * half, axis, len
end

-- Pick the cue ball: the white ball closest to a cue stick tip on the same table.
local lastStick = nil
local function pickCue()
    local ballY = nil
    for i = 1, #ballCache do
        local b = ballCache[i]
        if b.Parent then
            ballY = b.Position.Y
            break
        end
    end
    local sticks = {}
    if ballY then
        for i = 1, #stickCache do
            local p = stickCache[i]
            if p and p.Parent and math.abs(p.Position.Y - ballY) < 8 then
                local e1, e2 = stickEnds(p)
                if e1 and e2 then
                    sticks[#sticks + 1] = { part = p, e1 = e1, e2 = e2 }
                end
            end
        end
    end
    -- Primary: the white ball closest to the game's aim line start point.
    local aimPts = {}
    for i = 1, #aimBeamCache do
        aimPts[#aimPts + 1] = aimBeamCache[i].a
        aimPts[#aimPts + 1] = aimBeamCache[i].b
    end
    local ab, abDist = nil, math.huge
    if #aimPts > 0 then
        for i = 1, #ballCache do
            local b = ballCache[i]
            if b and b.Parent and isWhiteBall(b) then
                local bp = b.Position
                for k = 1, #aimPts do
                    local e = aimPts[k]
                    local dx = bp.X - e.X
                    local dz = bp.Z - e.Z
                    local d = math.sqrt(dx * dx + dz * dz)
                    if d < abDist then
                        abDist = d
                        ab = b
                    end
                end
            end
        end
    end
    if ab and abDist <= 9 then
        lastStick = nil
        return ab
    end

    local best, bestStick, bestDist = nil, nil, math.huge
    if #sticks > 0 then
        for i = 1, #ballCache do
            local b = ballCache[i]
            if b and b.Parent and isWhiteBall(b) then
                local bp = b.Position
                for k = 1, #sticks do
                    local st = sticks[k]
                    for _, e in ipairs({ st.e1, st.e2 }) do
                        local dx = bp.X - e.X
                        local dz = bp.Z - e.Z
                        local d = math.sqrt(dx * dx + dz * dz)
                        if d < bestDist then
                            bestDist = d
                            best = b
                            bestStick = st.part
                        end
                    end
                end
            end
        end
    end
    if best and bestDist <= 7 then
        lastStick = bestStick
        return best
    end
    lastStick = nil
    -- Fallback: white ball nearest to the player character.
    local pp = playerPos()
    local fb, fbDist = nil, math.huge
    for i = 1, #ballCache do
        local b = ballCache[i]
        if b.Parent and isWhiteBall(b) then
            local score = 0
            local bp = b.Position
            for j = 1, #ballCache do
                local o = ballCache[j]
                if o ~= b and o.Parent then
                    local d = o.Position - bp
                    if math.abs(d.Y) < 3 and math.sqrt(d.X * d.X + d.Z * d.Z) < 36 then score = score + 1 end
                end
            end
            if score >= 2 then
                local dist = 0
                if pp then
                    local dx = bp.X - pp.X
                    local dz = bp.Z - pp.Z
                    dist = math.sqrt(dx * dx + dz * dz)
                end
                if dist < fbDist then
                    fb = b
                    fbDist = dist
                end
            end
        end
    end
    return fb
end

local function allBallsSlow(list)
    for i = 1, #list do
        local b = list[i]
        local v = b.AssemblyLinearVelocity
        if v and v.Magnitude > 1.5 then return false end
    end
    return true
end

-- Try one candidate line segment p1-p2 near the cue ball. Returns dir, len.
local function aimFromSegment(p1, p2, cuePos, radius)
    local ax = Vector3.new(p2.X - p1.X, 0, p2.Z - p1.Z)
    local len = ax.Magnitude
    if len < 0.5 then return nil end
    local axis = ax / len
    local cx = (p1.X + p2.X) * 0.5
    local cz = (p1.Z + p2.Z) * 0.5
    local relX = cuePos.X - cx
    local relZ = cuePos.Z - cz
    local along = relX * axis.X + relZ * axis.Z
    local half = len * 0.5
    if along < -half then along = -half elseif along > half then along = half end
    local qx = cx + axis.X * along
    local qz = cz + axis.Z * along
    local dx = qx - cuePos.X
    local dz = qz - cuePos.Z
    local dist = math.sqrt(dx * dx + dz * dz)
    if dist > radius + 2.5 then return nil end
    local d1x, d1z = p1.X - cuePos.X, p1.Z - cuePos.Z
    local d2x, d2z = p2.X - cuePos.X, p2.Z - cuePos.Z
    local m1 = d1x * d1x + d1z * d1z
    local m2 = d2x * d2x + d2z * d2z
    if m1 > m2 then axis = -axis end
    return axis, len
end

-- Read the game's aim line direction. Returns unit Vector3 or nil.
local lastAimBeam = "?"
local function readGameAimDir(cuePos, radius)
    local bestDir, bestLen = nil, 0
    local prefDir, prefLen = nil, 0
    for i = 1, #aimBeamCache do
        local b = aimBeamCache[i]
        local nm = b.name or ""
        local skip = string.find(nm, "ghost", 1, true) or string.find(nm, "object", 1, true) or string.find(nm, "far", 1, true)
        if not skip then
            local dir, len = aimFromSegment(b.a, b.b, cuePos, radius)
            if dir then
                if len > bestLen then
                    bestLen = len
                    bestDir = dir
                    lastAimBeam = nm
                end
                if string.find(nm, "aimline", 1, true) and len > prefLen then
                    prefLen = len
                    prefDir = dir
                end
            end
        end
    end
    if prefDir then
        bestDir = prefDir
        lastAimBeam = "aimline"
    end
    for i = 1, #aimPartCache do
        local p = aimPartCache[i]
        if p and p.Parent then
            local cf = p.CFrame
            local sz = p.Size
            local axes = {
                { v = cf.RightVector, s = sz.X },
                { v = cf.UpVector, s = sz.Y },
                { v = cf.LookVector, s = sz.Z },
            }
            local axis, len = nil, 0
            for k = 1, 3 do
                local ax = axes[k]
                local hv = Vector3.new(ax.v.X, 0, ax.v.Z)
                local hl = hv.Magnitude
                if hl > 0.7 and ax.s > len then
                    axis = hv / hl
                    len = ax.s
                end
            end
            if axis and len >= 0.8 then
                local center = p.Position
                if math.abs(center.Y - cuePos.Y) < 4 then
                    local half = len * 0.5
                    local e1 = center + axis * half
                    local e2 = center - axis * half
                    local dir, segLen = aimFromSegment(e1, e2, cuePos, radius)
                    if dir and segLen > bestLen then
                        bestLen = segLen
                        bestDir = dir
                    end
                end
            end
        end
    end
    if bestDir then
        return Vector3.new(bestDir.X, 0, bestDir.Z).Unit
    end
    return nil
end

-- Direction from the cue stick: from far end to the tip near the cue ball.
local function readStickDir(cuePos, radius)
    local bestDir, bestLen = nil, 0
    local list = {}
    if lastStick then list[#list + 1] = lastStick end
    for i = 1, #stickCache do
        if stickCache[i] ~= lastStick then list[#list + 1] = stickCache[i] end
    end
    for i = 1, #list do
        local p = list[i]
        if p and p.Parent then
            local cf = p.CFrame
            local sz = p.Size
            local axes = {
                { v = cf.RightVector, s = sz.X },
                { v = cf.UpVector, s = sz.Y },
                { v = cf.LookVector, s = sz.Z },
            }
            local axis, len = nil, 0
            for k = 1, 3 do
                local ax = axes[k]
                local hv = Vector3.new(ax.v.X, 0, ax.v.Z)
                local hl = hv.Magnitude
                if hl > 0.75 and ax.s > len then
                    axis = hv / hl
                    len = ax.s
                end
            end
            if axis and len >= 10 then
                local center = p.Position
                if math.abs(center.Y - cuePos.Y) < 6 then
                    local half = len * 0.5
                    local e1 = center + axis * half
                    local e2 = center - axis * half
                    local d1x, d1z = e1.X - cuePos.X, e1.Z - cuePos.Z
                    local d2x, d2z = e2.X - cuePos.X, e2.Z - cuePos.Z
                    local m1 = math.sqrt(d1x * d1x + d1z * d1z)
                    local m2 = math.sqrt(d2x * d2x + d2z * d2z)
                    local nearPt, farPt
                    if m1 <= m2 then
                        nearPt, farPt = e1, e2
                    else
                        nearPt, farPt = e2, e1
                    end
                    local nd = m1 <= m2 and m1 or m2
                    if nd <= radius + 9 then
                        -- cue center must be near the stick axis line
                        local relx = cuePos.X - center.X
                        local relz = cuePos.Z - center.Z
                        local along = relx * axis.X + relz * axis.Z
                        local qx = center.X + axis.X * along
                        local qz = center.Z + axis.Z * along
                        local perp = math.sqrt((cuePos.X - qx) ^ 2 + (cuePos.Z - qz) ^ 2)
                        if perp <= radius + 2 then
                            local dir = Vector3.new(nearPt.X - farPt.X, 0, nearPt.Z - farPt.Z)
                            if dir.Magnitude > 0.5 then
                                dir = dir.Unit
                                if len > bestLen then
                                    bestLen = len
                                    bestDir = dir
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return bestDir
end

local lastDebug = -10
local lastCue = nil
local function dumpDebug(cuePos)
    if debugDone or not debugReady then return end
    local now = os.clock()
    if (now - lastDebug) < 3 then return end
    lastDebug = now
    debugDone = true
    local f = feltCache
    local fs = "nil"
    if f then
        fs = string.format("%s|%s|sz %.2f,%.2f,%.2f|pos %.2f,%.2f,%.2f", f.ClassName, tostring(f.Name),
            f.Size.X, f.Size.Y, f.Size.Z, f.Position.X, f.Position.Y, f.Position.Z)
    end
    local cu = lastCue
    local cs = "nil"
    if cu then
        local mesh = cu:FindFirstChildOfClass("SpecialMesh")
        cs = string.format("%s|%s|sz %.2f,%.2f,%.2f|col %d,%d,%d|mesh %s|scale %.2f|parent %s|parentScale %s", cu.ClassName, tostring(cu.Name),
            cu.Size.X, cu.Size.Y, cu.Size.Z,
            math.floor(cu.Color.R * 255), math.floor(cu.Color.G * 255), math.floor(cu.Color.B * 255),
            mesh and string.format("%s %.1f,%.1f,%.1f", tostring(mesh.MeshType), mesh.Scale.X, mesh.Scale.Y, mesh.Scale.Z) or "none",
            ballScale(cu), tostring(cu.Parent and cu.Parent.Name),
            tostring((function()
                local ok, gs = pcall(function() return cu.Parent:GetScale() end)
                if ok then return gs end
                return "n/a"
            end)()))
    end
    warn("[Billiard debug] felt=" .. fs ..
        " aimParts=" .. tostring(#aimPartCache) .. " aimBeams=" .. tostring(#aimBeamCache) ..
        " sticks=" .. tostring(#stickCache) ..
        " cue=" .. string.format("%.2f,%.2f,%.2f", cuePos.X, cuePos.Y, cuePos.Z) ..
        " cuePart=" .. cs .. " beam=" .. tostring(lastAimBeam))
    for i = 1, #aimDebugParts do
        warn("[Billiard debug] aim " .. i .. ": " .. aimDebugParts[i])
    end
    for i = 1, #stickDebugParts do
        warn("[Billiard debug] stick " .. i .. ": " .. stickDebugParts[i])
    end
    for i = 1, #debugParts do
        warn("[Billiard debug] part " .. i .. ": " .. debugParts[i])
    end
end

-- ===== Rectangle table prediction =====
local function makeBounds(felt, radius)
    local inset = radius * 0.8
    return {
        cf = felt.CFrame,
        hx = felt.Size.X * 0.5 - inset,
        hz = felt.Size.Z * 0.5 - inset,
    }
end

-- Trace inside the felt's own rectangle (works for any table rotation).
local function traceRect(bnd, start, dir, balls, exclude, radius, maxBounces, maxLen)
    local cf = bnd.cf
    local okS, ls = pcall(function() return cf:PointToObjectSpace(start) end)
    if not okS or not ls then return {}, nil, nil end
    local okD, ld = pcall(function() return cf:VectorToObjectSpace(dir) end)
    if not okD or not ld then return {}, nil, nil end
    local su, sv = ls.X, ls.Z
    local lu, lv = ld.X, ld.Z
    local dl = math.sqrt(lu * lu + lv * lv)
    if dl < 1e-5 then return {}, nil, nil end
    lu = lu / dl
    lv = lv / dl
    local u0, u1 = -bnd.hx, bnd.hx
    local v0, v1 = -bnd.hz, bnd.hz

    local lb = {}
    if balls and radius then
        for i = 1, #balls do
            local b = balls[i]
            if b ~= exclude and b.Parent then
                local ok, lp = pcall(function() return cf:PointToObjectSpace(b.Position) end)
                if ok and lp then lb[#lb + 1] = { u = lp.X, v = lp.Z, part = b } end
            end
        end
    end

    local function toWorld(u, v)
        local ok, wp = pcall(function() return cf:PointToWorldSpace(Vector3.new(u, ls.Y, v)) end)
        if ok and wp then return Vector3.new(wp.X, start.Y, wp.Z) end
        return Vector3.new(start.X, start.Y, start.Z)
    end

    local segs = {}
    local pu, pv = su, sv
    local du, dv = lu, lv
    local remaining = maxLen
    local bounces = 0
    local hitBall, ghost = nil, nil

    for _ = 1, maxBounces + 1 do
        if remaining <= 0.05 then break end
        local tU = math.huge
        local nU = 0
        if du > 1e-6 then
            tU = (u1 - pu) / du
            nU = -1
        elseif du < -1e-6 then
            tU = (u0 - pu) / du
            nU = 1
        end
        if tU < 0 then tU = math.huge end

        local tV = math.huge
        local nV = 0
        if dv > 1e-6 then
            tV = (v1 - pv) / dv
            nV = -1
        elseif dv < -1e-6 then
            tV = (v0 - pv) / dv
            nV = 1
        end
        if tV < 0 then tV = math.huge end

        local tw = math.min(tU, tV)
        if tw == math.huge then break end
        local wnU, wnV = 0, 0
        if tU <= tV then wnU = nU else wnV = nV end

        local bestT = tw
        local bestBall = nil
        if radius then
            local rr = radius * 2
            local rr2 = rr * rr
            for i = 1, #lb do
                local e = lb[i]
                local cu = e.u - pu
                local cv = e.v - pv
                local along = cu * du + cv * dv
                if along > 0 and along < bestT + rr then
                    local perp2 = cu * cu + cv * cv - along * along
                    if perp2 <= rr2 then
                        local t = along - math.sqrt(rr2 - perp2)
                        if t >= 0 and t < bestT then
                            bestT = t
                            bestBall = e
                        end
                    end
                end
            end
        end

        if bestT > remaining then
            local eu, ev = pu + du * remaining, pv + dv * remaining
            segs[#segs + 1] = { a = toWorld(pu, pv), b = toWorld(eu, ev) }
            remaining = 0
            break
        end

        local gu, gv = pu + du * bestT, pv + dv * bestT
        segs[#segs + 1] = { a = toWorld(pu, pv), b = toWorld(gu, gv) }

        if bestBall then
            hitBall = bestBall.part
            ghost = toWorld(gu, gv)
            break
        end

        remaining = remaining - bestT
        bounces = bounces + 1
        if bounces > maxBounces then break end
        local dot = du * wnU + dv * wnV
        du = du - 2 * dot * wnU
        dv = dv - 2 * dot * wnV
        local nl = math.sqrt(du * du + dv * dv)
        if nl < 1e-5 then break end
        du = du / nl
        dv = dv / nl
        pu = gu + du * 0.03
        pv = gv + dv * 0.03
    end
    return segs, hitBall, ghost
end

local lastStatus = 0
local lastText = ""
local function setStatus(text, force)
    local now = os.clock()
    if not force and (now - lastStatus) < 0.5 then return end
    if text == lastText and not force then return end
    lastStatus = now
    lastText = text
    if statusLbl and statusLbl.Parent then statusLbl.Text = text end
end

local function ballScale(part)
    local sc = 1
    local mesh = part:FindFirstChildOfClass("SpecialMesh")
    if mesh then
        local ms = math.max(math.abs(mesh.Scale.X), math.max(math.abs(mesh.Scale.Y), math.abs(mesh.Scale.Z)))
        if ms > 1.01 then sc = sc * ms end
    end
    local cur = part.Parent
    while cur and cur ~= Workspace do
        if cur:IsA("Model") then
            local ok, gs = pcall(function() return cur:GetScale() end)
            if ok and type(gs) == "number" and gs > 1.01 then sc = sc * gs end
        end
        cur = cur.Parent
    end
    return sc
end

local function ballRadius(part)
    local r = math.min(part.Size.X, math.min(part.Size.Y, part.Size.Z)) * 0.5 * ballScale(part)
    if r < 0.05 then r = 0.3 end
    return r
end

-- Direction of the game's target ball line (AimObjectLine) near the hit ball.
local function readObjectDir(hitBall)
    local bestDir, bestLen = nil, 0
    if not hitBall then return nil end
    local hp = hitBall.Position
    for i = 1, #objectBeamCache do
        local b = objectBeamCache[i]
        local da = Vector3.new(b.a.X - hp.X, 0, b.a.Z - hp.Z).Magnitude
        local db = Vector3.new(b.b.X - hp.X, 0, b.b.Z - hp.Z).Magnitude
        local len = Vector3.new(b.b.X - b.a.X, 0, b.b.Z - b.a.Z).Magnitude
        if len >= 0.6 and math.min(da, db) <= 8 and len > bestLen then
            local pn, pf
            if da <= db then pn, pf = b.a, b.b else pn, pf = b.b, b.a end
            local dir = Vector3.new(pf.X - pn.X, 0, pf.Z - pn.Z)
            if dir.Magnitude > 0.3 then
                bestLen = len
                bestDir = dir.Unit
            end
        end
    end
    return bestDir
end

local function updateOverlay()
    if not S.billiardEnabled or Hub.Alive == false then
        resetVisuals()
        setStatus("Billiard Aim: OFF")
        return
    end
    local cam = Workspace.CurrentCamera
    local cue = pickCue()
    local radius = cue and ballRadius(cue) or 0.25
    refreshWorld(cue, radius)
    if not cue or not cam then
        resetVisuals()
        setStatus("Billiard Aim: ON | bola putih tidak ditemukan")
        return
    end
    lastCue = cue
    refreshWorld(cue, radius)
    local diameter = radius * 2
    local cuePos = cue.Position

    local tableBalls = { cue }
    for i = 1, #ballCache do
        local b = ballCache[i]
        if b ~= cue and b.Parent then
            local d = b.Position - cuePos
            if math.abs(d.Y) < 3 and math.sqrt(d.X * d.X + d.Z * d.Z) < 40 then
                tableBalls[#tableBalls + 1] = b
            end
        end
    end
    if #tableBalls < 3 then
        resetVisuals()
        setStatus("Billiard Aim: ON | meja billiard tidak ditemukan")
        return
    end
    if not allBallsSlow(tableBalls) then
        resetVisuals()
        setStatus("Billiard Aim: ON | bola masih bergerak")
        return
    end

    -- The game's own aim line is exact. Use it first, then the mouse ray on
    -- the cloth top, then the cue stick.
    local dir = nil
    local src = "garis game"
    dir = readGameAimDir(cuePos, radius)
    if not dir then
        local feltY = cuePos.Y - radius
        if feltCache and feltCache.Parent then
            local fs = feltCache.Size
            feltY = feltCache.Position.Y + fs.Y * 0.5
        end
        local mouse = player:GetMouse()
        local okRay, ray = pcall(function() return cam:ScreenPointToRay(mouse.X, mouse.Y) end)
        if okRay and ray and math.abs(ray.Direction.Y) > 0.0001 then
            local t = (feltY - ray.Origin.Y) / ray.Direction.Y
            if t > 0 then
                local aimPoint = ray.Origin + ray.Direction * t
                local toAim = aimPoint - cuePos
                local h = Vector3.new(toAim.X, 0, toAim.Z)
                if h.Magnitude > 0.05 then
                    dir = h.Unit
                    src = "mouse"
                end
            end
        end
    end
    if not dir then
        dir = readStickDir(cuePos, radius)
        src = "stick"
    end
    if not dir then
        resetVisuals()
        setStatus("Billiard Aim: ON | garis bidik belum terbaca")
        return
    end

    dumpDebug(cuePos)
    resetVisuals()
    local colorMain = Color3.fromRGB(0, 220, 255)
    local colorTarget = Color3.fromRGB(255, 214, 64)
    local colorDeflect = Color3.fromRGB(255, 255, 255)
    local thick = math.max(radius * 0.22, 0.06)

    local felt = feltCache
    if felt and felt.Parent then
        local bnd = makeBounds(felt, radius)
        local segs, hitBall, ghost = traceRect(bnd, cuePos, dir, tableBalls, cue, radius, S.billiardBounces, 600)
        for i = 1, #segs do
            addLine(segs[i].a, segs[i].b, colorMain, thick)
        end
        if hitBall and ghost then
            showGhost(ghost, diameter)
            local sep = hitBall.Position - ghost
            local tdir = Vector3.new(sep.X, 0, sep.Z)
            if tdir.Magnitude > 0.02 then
                tdir = tdir.Unit
                local tBalls = {}
                for i = 1, #tableBalls do
                    if tableBalls[i] ~= hitBall then tBalls[#tBalls + 1] = tableBalls[i] end
                end
                local tStart = Vector3.new(hitBall.Position.X, cuePos.Y, hitBall.Position.Z)
                local tSegs = traceRect(bnd, tStart, tdir, tBalls, hitBall, radius, 1, 160)
                for i = 1, #tSegs do
                    addLine(tSegs[i].a, tSegs[i].b, colorTarget, thick * 0.9)
                end
                local proj = dir.X * tdir.X + dir.Z * tdir.Z
                local tangent = Vector3.new(dir.X - tdir.X * proj, 0, dir.Z - tdir.Z * proj)
                if tangent.Magnitude > 0.06 then
                    tangent = tangent.Unit
                    local cSegs = traceRect(bnd, ghost, tangent, tableBalls, cue, radius, 1, 160)
                    for i = 1, #cSegs do
                        addLine(cSegs[i].a, cSegs[i].b, colorDeflect, thick * 0.8)
                    end
                end
            end
        end
        setStatus("Billiard Aim: ON | " .. src .. " | pantulan aktif")
    else
        -- No felt found: draw a short straight line only.
        local a = cuePos
        local b = cuePos + dir * 30
        addLine(a, b, colorMain, thick)
        setStatus("Billiard Aim: ON | " .. src .. " | meja tidak terbaca")
    end
end

local acc = 0
track(Svc.RunService.RenderStepped:Connect(function(dt)
    if not S.billiardEnabled then
        if segCount > 0 or (ghostPart and ghostPart.Transparency < 1) then
            resetVisuals()
            setStatus("Billiard Aim: OFF")
        end
        return
    end
    acc = acc + dt
    if acc < 0.03 then return end
    acc = 0
    local ok, err = pcall(updateOverlay)
    if not ok and not debugDone then
        debugDone = true
        warn("[Billiard debug] error: " .. tostring(err))
    end
end))

F.TrackConn({
    Disconnect = function()
        resetVisuals()
        if visualFolder then
            pcall(function() visualFolder:Destroy() end)
            visualFolder = nil
        end
        segParts = {}
        ghostPart = nil
        feltCache = nil
    end
})

return true
