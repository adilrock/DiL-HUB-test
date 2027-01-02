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
-- Draws a long aim line from the white cue ball to the mouse cursor, predicts
-- cushion bounces, the ghost ball, the target ball path and the cue ball
-- deflection. Works for center-ball hits only (the game has no cue spin).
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
hintLbl.Text = "ON: arahkan mouse ke meja. Garis cyan = jalur bola putih, garis kuning = jalur bola target, garis putih = pantulan bola putih setelah tumbukan."

local function setToggleText()
    billiardBtn.Text = S.billiardEnabled and "Billiard Aim: ON" or "Billiard Aim: OFF"
end

billiardBtn.MouseButton1Click:Connect(function()
    S.billiardEnabled = not S.billiardEnabled
    setToggleText()
    if F.Notify then
        F.Notify("Billiard Aim", S.billiardEnabled and "Garis pantulan ON. Arahkan mouse ke meja." or "Garis pantulan OFF.", 2)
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

-- ===== Ball scan =====
local ballCache = {}
local ballCacheSet = {}
local ballCacheTime = -10

local function isJunkName(name)
    local n = string.lower(tostring(name or ""))
    local keys = { "aim", "line", "guide", "indic", "stick", "beam", "marker", "ghost", "arrow", "outline", "highlight", "preview", "traject", "laser", "raycast", "ring", "circle" }
    for i = 1, #keys do
        if string.find(n, keys[i], 1, true) then return true end
    end
    return false
end

local function partInCharacter(part)
    local cur = part
    while cur and cur ~= Workspace do
        if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then return true end
        cur = cur.Parent
    end
    return false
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

local function refreshBalls()
    local now = os.clock()
    if (now - ballCacheTime) < 0.7 then return end
    ballCacheTime = now
    local nextList, nextSet = {}, {}
    local ok, descs = pcall(function() return Workspace:GetDescendants() end)
    if not ok or type(descs) ~= "table" then return end
    for i = 1, #descs do
        local d = descs[i]
        if candidateBall(d) and not partInCharacter(d) then
            nextList[#nextList + 1] = d
            nextSet[d] = true
        end
    end
    ballCache = nextList
    ballCacheSet = nextSet
end

local function pickCue()
    local best, bestScore = nil, -1
    for i = 1, #ballCache do
        local b = ballCache[i]
        if b.Parent then
            local c = b.Color
            local hi = math.max(c.R, math.max(c.G, c.B))
            local lo = math.min(c.R, math.min(c.G, c.B))
            if lo >= 0.72 and (hi - lo) <= 0.2 then
                local score = 0
                local bp = b.Position
                for j = 1, #ballCache do
                    local o = ballCache[j]
                    if o ~= b and o.Parent then
                        local d = o.Position - bp
                        if math.abs(d.Y) < 3 and math.sqrt(d.X * d.X + d.Z * d.Z) < 36 then
                            score = score + 1
                        end
                    end
                end
                if score > bestScore then
                    best = b
                    bestScore = score
                end
            end
        end
    end
    if best and bestScore >= 2 then return best end
    return nil
end

local function allBallsSlow(list)
    for i = 1, #list do
        local b = list[i]
        local v = b.AssemblyLinearVelocity
        if v and v.Magnitude > 1.5 then return false end
    end
    return true
end

-- ===== Ray prediction =====
local MAX_RAY = 400
local ExcludeType = Enum.RaycastFilterType.Exclude or Enum.RaycastFilterType.Blacklist

local function castAllowed(origin, dir, baseList, ballsSet, radius)
    local list = {}
    for i = 1, #baseList do list[i] = baseList[i] end
    for _ = 1, 8 do
        local params = RaycastParams.new()
        params.FilterType = ExcludeType
        params.FilterDescendantsInstances = list
        params.IgnoreWater = true
        pcall(function() params.RespectCanCollide = false end)
        local res = Workspace:Raycast(origin, dir * MAX_RAY, params)
        if not res then return nil end
        local inst = res.Instance
        if ballsSet[inst] then return res end
        local sz = inst.Size
        local minDim = math.min(sz.X, math.min(sz.Y, sz.Z))
        local junk = (inst.Transparency > 0.6)
            or isJunkName(inst.Name)
            or (minDim < radius * 0.3)
            or partInCharacter(inst)
        if not junk then return res end
        list[#list + 1] = inst
    end
    return nil
end

local function traceSteps(startPos, dir, ballsSet, baseList, radius, maxBounces, maxLen)
    local segs = {}
    local pos = startPos
    local curDir = dir
    local remaining = maxLen
    local bounces = 0
    local hitBall = nil
    local hitPos = nil
    for _ = 1, maxBounces + 2 do
        if remaining <= 0.5 then break end
        local res = castAllowed(pos, curDir, baseList, ballsSet, radius)
        if not res then break end
        local p = res.Position
        local segLen = (p - pos).Magnitude
        if segLen > remaining then
            p = pos + curDir * remaining
            segs[#segs + 1] = { a = pos, b = p }
            remaining = 0
            break
        end
        segs[#segs + 1] = { a = pos, b = p }
        remaining = remaining - segLen
        local inst = res.Instance
        if ballsSet[inst] then
            hitBall = inst
            hitPos = p
            break
        end
        local n = res.Normal
        local nh = Vector3.new(n.X, 0, n.Z)
        if nh.Magnitude < 0.2 then break end
        nh = nh.Unit
        bounces = bounces + 1
        if bounces > maxBounces then break end
        curDir = curDir - nh * (2 * curDir:Dot(nh))
        if curDir.Magnitude < 0.01 then break end
        curDir = curDir.Unit
        pos = p + curDir * 0.05
    end
    return segs, hitBall, hitPos
end

local lastStatus = 0
local function setStatus(text, force)
    local now = os.clock()
    if not force and (now - lastStatus) < 0.5 then return end
    lastStatus = now
    if statusLbl and statusLbl.Parent then statusLbl.Text = text end
end

local function updateOverlay()
    if not S.billiardEnabled or Hub.Alive == false then
        resetVisuals()
        setStatus("Billiard Aim: OFF")
        return
    end
    refreshBalls()
    local cam = Workspace.CurrentCamera
    local cue = pickCue()
    if not cue or not cam then
        resetVisuals()
        setStatus("Billiard Aim: ON | bola putih tidak ditemukan")
        return
    end
    local radius = math.min(cue.Size.X, math.min(cue.Size.Y, cue.Size.Z)) * 0.5
    local diameter = radius * 2
    local cuePos = cue.Position

    local tableBalls = { cue }
    for i = 1, #ballCache do
        local b = ballCache[i]
        if b ~= cue and b.Parent then
            local d = b.Position - cuePos
            if math.abs(d.Y) < 3 and math.sqrt(d.X * d.X + d.Z * d.Z) < 36 then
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

    local feltY = cuePos.Y - radius
    local mouse = player:GetMouse()
    local aimPoint = nil
    local okRay, ray = pcall(function() return cam:ScreenPointToRay(mouse.X, mouse.Y) end)
    if okRay and ray and math.abs(ray.Direction.Y) > 0.0001 then
        local t = (feltY - ray.Origin.Y) / ray.Direction.Y
        if t > 0 then aimPoint = ray.Origin + ray.Direction * t end
    end
    if not aimPoint then
        resetVisuals()
        setStatus("Billiard Aim: ON | arahkan mouse ke meja")
        return
    end
    local toAim = aimPoint - cuePos
    local dir = Vector3.new(toAim.X, 0, toAim.Z)
    if dir.Magnitude < 0.05 then
        resetVisuals()
        return
    end
    dir = dir.Unit

    local baseList = {}
    local players = Svc.Players:GetPlayers()
    for i = 1, #players do
        local ch = players[i].Character
        if ch then baseList[#baseList + 1] = ch end
    end
    if visualFolder then baseList[#baseList + 1] = visualFolder end

    local startPos = cuePos + dir * (radius + 0.03)
    local segs, hitBall, hitPos = traceSteps(startPos, dir, ballCacheSet, baseList, radius, S.billiardBounces, 600)

    resetVisuals()
    local colorMain = Color3.fromRGB(0, 220, 255)
    local colorTarget = Color3.fromRGB(255, 214, 64)
    local colorDeflect = Color3.fromRGB(255, 255, 255)
    local thick = math.max(radius * 0.2, 0.05)
    for i = 1, #segs do
        addLine(segs[i].a, segs[i].b, colorMain, thick)
    end

    if hitBall and hitPos then
        local ghostCenter = hitPos - dir * radius
        showGhost(ghostCenter, diameter)
        local sep = hitBall.Position - ghostCenter
        local tdir = Vector3.new(sep.X, 0, sep.Z)
        if tdir.Magnitude > 0.02 then
            tdir = tdir.Unit
            local tStart = hitBall.Position + tdir * (radius + 0.03)
            local tSegs = traceSteps(tStart, tdir, ballCacheSet, baseList, radius, 1, 160)
            for i = 1, #tSegs do
                addLine(tSegs[i].a, tSegs[i].b, colorTarget, thick * 0.9)
            end
            local proj = dir.X * tdir.X + dir.Z * tdir.Z
            local tangent = Vector3.new(dir.X - tdir.X * proj, 0, dir.Z - tdir.Z * proj)
            if tangent.Magnitude > 0.06 then
                tangent = tangent.Unit
                local cStart = ghostCenter + tangent * (radius + 0.03)
                local cSegs = traceSteps(cStart, tangent, ballCacheSet, baseList, radius, 1, 160)
                for i = 1, #cSegs do
                    addLine(cSegs[i].a, cSegs[i].b, colorDeflect, thick * 0.8)
                end
            end
        end
    end
    setStatus("Billiard Aim: ON | garis pantulan aktif")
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
    pcall(updateOverlay)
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
    end
})

return true
