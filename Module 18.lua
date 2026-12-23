local env = (getgenv and getgenv()) or nil
local Hub = env and env.__ui_bridge
if not Hub then return end

local Svc, S, THEME, UI, F = Hub.Services, Hub.State, Hub.THEME, Hub.UI, Hub.Funcs
local track = F.TrackConn or function(c) return c end

local miscPage = UI.miscPage or F.registerTab("MISC", 695)
UI.miscPage = miscPage
miscPage.CanvasSize = UDim2.new(0, 0, 0, 695)

S.fpsBoosted = false
S.instantEnabled = true
S.farClickEnabled = true
S.infZoomEnabled = true
S.antiVoidEnabled = true
if S.antiAFK == nil then S.antiAFK = true end
if not S.adminGuardMode then S.adminGuardMode = "Notify" end

local fireProxPrompt = (type(fireproximityprompt) == "function" and fireproximityprompt) or nil
local copyClip = (type(setclipboard) == "function" and setclipboard)
  or (type(toclipboard) == "function" and toclipboard) or nil

local function createHalfButton(label, xScale, yPos, bgColor)
  local b = Instance.new("TextButton", miscPage)
  b.Size = UDim2.new(0.44, 0, 0, 30)
  b.Position = UDim2.new(xScale, 0, 0, yPos)
  b.BackgroundColor3 = bgColor or THEME.CARD
  b.Text = label
  b.TextColor3 = THEME.TEXT or Color3.new(1, 1, 1)
  b.Font = Enum.Font.GothamBold
  b.TextSize = 10
  b.AutoButtonColor = true
  Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
  local st = Instance.new("UIStroke", b)
  st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
  st.Color = Color3.new(1, 1, 1)
  st.Thickness = 1
  st.Transparency = 0.86
  return b
end

-- ===== Utility Dropdown Group =====
-- Fitur utilitas dikelompokkan dalam satu menu yang bisa membuka ke bawah atau ke atas.
local UTILITY_ROW_H = 29
local UTILITY_ROW_GAP = 4
local UTILITY_PAD = 6
local UTILITY_COUNT = 6
local UTILITY_CONTENT_H = (UTILITY_PAD * 2) + (UTILITY_COUNT * UTILITY_ROW_H) + ((UTILITY_COUNT - 1) * UTILITY_ROW_GAP)

local utilityGroupBtn = F.createButton(miscPage, "🛠️ Menu Utility (0/6 ON) ▼", 110, THEME.CARD)
UI.utilityGroupBtn = utilityGroupBtn

local utilityParent = miscPage.Parent or miscPage

local utilityScrim = Instance.new("TextButton", utilityParent)
utilityScrim.Name = F.randomString(9)
utilityScrim.Size = UDim2.new(1, 0, 1, 0)
utilityScrim.Position = UDim2.new(0, 0, 0, 0)
utilityScrim.BackgroundTransparency = 1
utilityScrim.Text = ""
utilityScrim.AutoButtonColor = false
utilityScrim.Visible = false
utilityScrim.ZIndex = 55

local utilityPanel = Instance.new("ScrollingFrame", utilityParent)
utilityPanel.Name = F.randomString(9)
utilityPanel.BackgroundColor3 = THEME.BG
utilityPanel.BorderSizePixel = 0
utilityPanel.ScrollBarThickness = 3
utilityPanel.ScrollBarImageColor3 = THEME.PRIMARY
utilityPanel.ScrollingDirection = Enum.ScrollingDirection.Y
utilityPanel.CanvasSize = UDim2.new(0, 0, 0, UTILITY_CONTENT_H)
utilityPanel.Visible = false
utilityPanel.ZIndex = 60
Instance.new("UICorner", utilityPanel).CornerRadius = UDim.new(0, 10)
local utilityStroke = Instance.new("UIStroke", utilityPanel)
utilityStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
utilityStroke.Color = THEME.DARK_LIGHT
utilityStroke.Thickness = 1.2
utilityStroke.Transparency = 0.1
UI.utilityPanel = utilityPanel

local utilityOpen = false
local utilityRows = {}

local function refreshUtilityGroupBtn()
  if not utilityGroupBtn or not utilityGroupBtn.Parent then return end
  local onCount = 0
  for _, row in ipairs(utilityRows) do
    if row and row.Parent and tostring(row.Text):match(":%s*ON%s*$") then
      onCount = onCount + 1
    end
  end
  utilityGroupBtn.Text = string.format("🛠️ Menu Utility (%d/%d ON) %s", onCount, #utilityRows, utilityOpen and "▲" or "▼")
end

local function createUtilityRow(text, idx, customColor)
  local y = UTILITY_PAD + (idx - 1) * (UTILITY_ROW_H + UTILITY_ROW_GAP)
  local b = F.createButton(utilityPanel, text, y, customColor)
  b.Size = UDim2.new(1, -(UTILITY_PAD * 2), 0, UTILITY_ROW_H)
  b.Position = UDim2.new(0, UTILITY_PAD, 0, y)
  utilityRows[idx] = b
  b:GetPropertyChangedSignal("Text"):Connect(function()
    if Hub.Alive ~= false then refreshUtilityGroupBtn() end
  end)
  return b
end

local function hideUtilityPanel()
  if not utilityOpen and not utilityPanel.Visible and not utilityScrim.Visible then return end
  utilityOpen = false
  utilityPanel.Visible = false
  utilityScrim.Visible = false
  refreshUtilityGroupBtn()
end

local function showUtilityPanel()
  if utilityOpen then return end
  local pages = UI.pages or miscPage.Parent
  if not pages or not utilityGroupBtn.Parent then return end
  local scale = (UI.uiScale and tonumber(UI.uiScale.Scale)) or 1
  if scale <= 0 then scale = 1 end

  local pagesAbs = pages.AbsolutePosition
  local pagesSize = pages.AbsoluteSize
  if pagesSize.Y <= 8 or pagesSize.X <= 8 then return end

  local btnPos = utilityGroupBtn.AbsolutePosition
  local btnSize = utilityGroupBtn.AbsoluteSize
  local margin = 4 * scale
  local gap = 4 * scale
  local pagesTop = pagesAbs.Y + margin
  local pagesBottom = pagesAbs.Y + pagesSize.Y - margin
  local desiredPx = math.min(UTILITY_CONTENT_H * scale, pagesBottom - pagesTop)
  local spaceBelow = pagesBottom - (btnPos.Y + btnSize.Y + gap)
  local spaceAbove = (btnPos.Y - gap) - pagesTop

  local openDown
  if spaceBelow >= desiredPx then
    openDown = true
  elseif spaceAbove >= desiredPx then
    openDown = false
  else
    openDown = spaceBelow >= spaceAbove
  end

  local sideSpace = openDown and spaceBelow or spaceAbove
  local hPx = math.min(desiredPx, math.max(sideSpace, 0))
  if hPx < math.min(40 * scale, desiredPx) then
    hPx = desiredPx
  end

  local topPx = openDown and (btnPos.Y + btnSize.Y + gap) or (btnPos.Y - gap - hPx)
  if topPx + hPx > pagesBottom then topPx = pagesBottom - hPx end
  if topPx < pagesTop then topPx = pagesTop end

  local leftPx = math.clamp(btnPos.X, pagesAbs.X + margin, pagesAbs.X + pagesSize.X - margin - btnSize.X)
  local wPx = btnSize.X

  utilityPanel.Size = UDim2.new(0, math.floor(wPx / scale + 0.5), 0, math.floor(hPx / scale + 0.5))
  utilityPanel.Position = UDim2.new(
    0, math.floor((leftPx - pagesAbs.X) / scale + 0.5),
    0, math.floor((topPx - pagesAbs.Y) / scale + 0.5)
  )
  utilityPanel.Visible = true
  utilityScrim.Visible = true
  utilityOpen = true
  refreshUtilityGroupBtn()
end

utilityGroupBtn.MouseButton1Click:Connect(function()
  if utilityOpen then hideUtilityPanel() else showUtilityPanel() end
end)
track(utilityScrim.MouseButton1Click:Connect(hideUtilityPanel))
track(miscPage:GetPropertyChangedSignal("Visible"):Connect(function()
  if not miscPage.Visible then hideUtilityPanel() end
end))
track(miscPage:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
  if utilityOpen then hideUtilityPanel() end
end))
if UI.uiScale then
  track(UI.uiScale:GetPropertyChangedSignal("Scale"):Connect(function()
    if utilityOpen then hideUtilityPanel() end
  end))
end
if UI.main and typeof(UI.main) == "Instance" and UI.main:IsA("GuiObject") then
  track(UI.main:GetPropertyChangedSignal("Size"):Connect(function()
    if utilityOpen then hideUtilityPanel() end
  end))
end

-- 1. Chat Filter Box (Default: OFF)
local chatSpyBtn = F.createButton(miscPage, F.formatToggleText("💬 Chat Filter Box", S.chatSpyVisible == true), 8)
UI.chatSpyBtn = chatSpyBtn

local function syncChatSpyBtn()
  if chatSpyBtn and chatSpyBtn.Parent then
    chatSpyBtn.Text = F.formatToggleText("💬 Chat Filter Box", S.chatSpyVisible == true)
  end
end
F.syncChatSpyBtn = syncChatSpyBtn

if UI.chatWindow then
  track(UI.chatWindow:GetPropertyChangedSignal("Visible"):Connect(function()
    S.chatSpyVisible = (UI.chatWindow.Visible == true)
    syncChatSpyBtn()
  end))
end

chatSpyBtn.MouseButton1Click:Connect(function()
  local nextVis = not (S.chatSpyVisible == true)
  S.chatSpyVisible = nextVis
  if UI.chatWindow then
    UI.chatWindow.Visible = nextVis
    if nextVis then
      if F.clampGuiToViewport then pcall(F.clampGuiToViewport, UI.chatWindow) end
      if F.rebuildChatDisplay then pcall(F.rebuildChatDisplay) end
    end
  end
  syncChatSpyBtn()
end)

-- 2. Freecam Mode [Alt+F] (Default: OFF)
local freecamBtn = F.createButton(miscPage, F.formatToggleText("🎥 Freecam Mode", S.freecamEnabled == true), 42)
UI.freecamToggleBtn = freecamBtn
UI.freecamBtn = freecamBtn

local function syncFreecamBtn()
  if freecamBtn and freecamBtn.Parent then
    freecamBtn.Text = F.formatToggleText("🎥 Freecam Mode", S.freecamEnabled == true)
  end
end
F.syncFreecamBtn = syncFreecamBtn

freecamBtn.MouseButton1Click:Connect(function()
  local nextFc = not (S.freecamEnabled == true)
  if F.setFreecamState then
    F.setFreecamState(nextFc)
  elseif F.toggleFreecam then
    F.toggleFreecam()
  else
    S.freecamEnabled = nextFc
  end
  syncFreecamBtn()
end)

track(Svc.UIS.InputEnded:Connect(function(inp)
  if F.isHotkey and F.isHotkey(inp, "freecam") then
    task.defer(syncFreecamBtn)
  end
end))

local camTypeConn = nil
local function bindCamTypeSync()
  if camTypeConn then pcall(function() camTypeConn:Disconnect() end); camTypeConn = nil end
  local cam = Svc.Workspace.CurrentCamera
  if cam then
    camTypeConn = track(cam:GetPropertyChangedSignal("CameraType"):Connect(function()
      task.defer(syncFreecamBtn)
    end))
  end
end
bindCamTypeSync()
track(Svc.Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamTypeSync))

-- 3. ESP Player (Default: OFF)
local espBtn = F.createButton(miscPage, F.formatToggleText("👁️ ESP Player", S.espEnabled == true), 76)
UI.espBtn = espBtn

espBtn.MouseButton1Click:Connect(function()
  local nextEsp = not (S.espEnabled == true)
  if F.setEspState then
    F.setEspState(nextEsp)
  elseif F.toggleEsp then
    F.toggleEsp()
  else
    S.espEnabled = nextEsp
    if F.refreshEsp then pcall(F.refreshEsp)
    elseif F.updateAllEsp then pcall(F.updateAllEsp) end
  end
  espBtn.Text = F.formatToggleText("👁️ ESP Player", S.espEnabled == true)
end)

-- 4. Fullbright & No Fog (Default: OFF)
local fullbrightBtn = createUtilityRow(F.formatToggleText("☀️ Fullbright & No Fog", S.fullbrightEnabled == true), 6)
UI.fullbrightBtn = fullbrightBtn

local applyingFb = false
local FB_AMBIENT = Color3.fromRGB(178, 178, 178)

local function enforceFullbrightProps()
  if applyingFb or not S.fullbrightEnabled or Hub.Alive == false then return end
  applyingFb = true
  pcall(function()
    if Svc.Lighting.Brightness ~= 2 then Svc.Lighting.Brightness = 2 end
    if Svc.Lighting.ClockTime ~= 14 then Svc.Lighting.ClockTime = 14 end
    if Svc.Lighting.FogStart ~= 0 then Svc.Lighting.FogStart = 0 end
    if Svc.Lighting.FogEnd < 100000 then Svc.Lighting.FogEnd = 100000 end
    if Svc.Lighting.GlobalShadows ~= false then Svc.Lighting.GlobalShadows = false end
    if Svc.Lighting.OutdoorAmbient ~= FB_AMBIENT then Svc.Lighting.OutdoorAmbient = FB_AMBIENT end
  end)
  applyingFb = false
end

track(Svc.Lighting.LightingChanged:Connect(function()
  if S.fullbrightEnabled then enforceFullbrightProps() end
end))

local function setFullbrightState(state, silent)
  local want = (state == true)
  if want and not S.fullbrightEnabled then
    S.origLighting = S.origLighting or {}
    S.origLighting.Brightness = Svc.Lighting.Brightness
    S.origLighting.ClockTime = Svc.Lighting.ClockTime
    S.origLighting.FogStart = Svc.Lighting.FogStart
    S.origLighting.FogEnd = Svc.Lighting.FogEnd
    S.origLighting.OutdoorAmbient = Svc.Lighting.OutdoorAmbient
    if not S.fpsBoosted then
      S.origLighting.GlobalShadows = Svc.Lighting.GlobalShadows
    end
  end
  S.fullbrightEnabled = want
  if fullbrightBtn and fullbrightBtn.Parent then
    fullbrightBtn.Text = F.formatToggleText("☀️ Fullbright & No Fog", want)
  end
  if want then
    enforceFullbrightProps()
  elseif S.origLighting then
    applyingFb = true
    pcall(function()
      Svc.Lighting.Brightness = S.origLighting.Brightness
      Svc.Lighting.ClockTime = S.origLighting.ClockTime
      if S.origLighting.FogStart ~= nil then Svc.Lighting.FogStart = S.origLighting.FogStart end
      Svc.Lighting.FogEnd = S.origLighting.FogEnd
      Svc.Lighting.OutdoorAmbient = S.origLighting.OutdoorAmbient
      if not S.fpsBoosted and S.origLighting.GlobalShadows ~= nil then
        Svc.Lighting.GlobalShadows = S.origLighting.GlobalShadows
      end
    end)
    applyingFb = false
  end
  if F.syncAtmospheres then pcall(F.syncAtmospheres) end
  if not silent and F.Notify then
    F.Notify("Fullbright", want and "Pencahayaan terang & bebas kabut aktif!" or "Pencahayaan kembali normal.", 2)
  end
end
F.setFullbrightState = setFullbrightState

fullbrightBtn.MouseButton1Click:Connect(function()
  setFullbrightState(not S.fullbrightEnabled, false)
end)

-- 5. Boost FPS (Potato) (Default: OFF)
local fpsBtn = F.createButton(miscPage, F.formatToggleText("🥔 Boost FPS (Potato)", false), 144)
UI.fpsBtn = fpsBtn

fpsBtn.MouseButton1Click:Connect(function()
  if F.togglePotatoFps then
    F.togglePotatoFps()
  end
end)

-- 6. Instant Interact (Default: ON - Zero Lag Event-Driven)
local origPromptHold = setmetatable({}, { __mode = "k" })
local instantBtn = createUtilityRow(F.formatToggleText("⚡ Instant Interact", true), 1)
UI.instantBtn = instantBtn

local function applyInstantToPrompt(prompt)
  if not prompt or not prompt:IsA("ProximityPrompt") then return end
  if origPromptHold[prompt] == nil then
    origPromptHold[prompt] = prompt.HoldDuration
  end
  if prompt.HoldDuration ~= 0 then
    pcall(function() prompt.HoldDuration = 0 end)
  end
end

local function restorePromptDurations()
  for prompt, origDur in pairs(origPromptHold) do
    if prompt and prompt.Parent ~= nil then
      pcall(function() prompt.HoldDuration = origDur end)
    end
  end
  table.clear(origPromptHold)
end

local function applyNearPromptsRadius()
  local myHrp = F.getHRP(S.player)
  if not myHrp or not Svc.Workspace.GetPartBoundsInRadius then return end
  local ok, parts = pcall(function()
    return Svc.Workspace:GetPartBoundsInRadius(myHrp.Position, 30)
  end)
  if not ok or type(parts) ~= "table" then return end
  for i = 1, #parts do
    local p = parts[i]
    if p then
      local pp = p:FindFirstChildWhichIsA("ProximityPrompt", true)
      if pp then applyInstantToPrompt(pp) end
      if p.Parent and p.Parent ~= Svc.Workspace then
        local pp2 = p.Parent:FindFirstChildOfClass("ProximityPrompt")
        if pp2 then applyInstantToPrompt(pp2) end
      end
    end
  end
end

local function setInstantState(state)
  local want = (state == true)
  S.instantEnabled = want
  if instantBtn and instantBtn.Parent then
    instantBtn.Text = F.formatToggleText("⚡ Instant Interact", want)
  end
  if want then
    task.defer(function()
      if Hub.Alive ~= false and S.instantEnabled then
        applyNearPromptsRadius()
      end
    end)
  else
    restorePromptDurations()
  end
end
F.setInstantState = setInstantState

track(Svc.ProximityPromptService.PromptShown:Connect(function(prompt)
  if S.instantEnabled then applyInstantToPrompt(prompt) end
end))

track(Svc.ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
  if not S.instantEnabled or not prompt then return end
  applyInstantToPrompt(prompt)
  if fireProxPrompt then
    pcall(fireProxPrompt, prompt)
  else
    pcall(function()
      prompt:InputHoldBegin()
      task.defer(function()
        if prompt and prompt.Parent then pcall(function() prompt:InputHoldEnd() end) end
      end)
    end)
  end
end))

instantBtn.MouseButton1Click:Connect(function()
  setInstantState(not S.instantEnabled)
end)

setInstantState(true)

-- 7. Far Click (Default: ON)
local FAR_CLICK_LABEL = "🖱️ Far Click"
local farClickBtn = createUtilityRow(F.formatToggleText(FAR_CLICK_LABEL, true), 5)
UI.farClickBtn = farClickBtn

farClickBtn.MouseButton1Click:Connect(function()
  if F.toggleFarClick then
    F.toggleFarClick()
  else
    S.farClickEnabled = not S.farClickEnabled
    farClickBtn.Text = F.formatToggleText(FAR_CLICK_LABEL, S.farClickEnabled)
  end
end)

if F.setFarClickState and not S.farClickEnabled then
  F.setFarClickState(true, true)
end

-- 8. Infinite Zoom (Default: ON)
local infZoomBtn = createUtilityRow(F.formatToggleText("🔭 Infinite Zoom", true), 4)
UI.infZoomBtn = infZoomBtn

if not S.defaultMaxZoom or S.defaultMaxZoom <= 0 or S.defaultMaxZoom >= 99999 then
  local curMax = S.player.CameraMaxZoomDistance
  S.defaultMaxZoom = (curMax > 0 and curMax < 99999) and curMax or 128
end

local lockingZoom = false

local function setInfZoomState(state)
  local want = (state == true)
  S.infZoomEnabled = want
  if infZoomBtn and infZoomBtn.Parent then
    infZoomBtn.Text = F.formatToggleText("🔭 Infinite Zoom", want)
  end
  lockingZoom = true
  pcall(function()
    if want then
      local curMax = S.player.CameraMaxZoomDistance
      if curMax > 0 and curMax < 99999 then
        S.defaultMaxZoom = curMax
      end
      S.player.CameraMaxZoomDistance = 100000
    else
      S.player.CameraMaxZoomDistance = S.defaultMaxZoom or 128
    end
  end)
  lockingZoom = false
end
F.setInfZoomState = setInfZoomState

track(S.player:GetPropertyChangedSignal("CameraMaxZoomDistance"):Connect(function()
  if lockingZoom or Hub.Alive == false then return end
  local curMax = S.player.CameraMaxZoomDistance
  if S.infZoomEnabled then
    if curMax > 0 and curMax < 99999 then
      S.defaultMaxZoom = curMax
    end
    if curMax < 100000 then
      lockingZoom = true
      pcall(function() S.player.CameraMaxZoomDistance = 100000 end)
      lockingZoom = false
    end
  elseif curMax > 0 and curMax < 99999 then
    S.defaultMaxZoom = curMax
  end
end))

infZoomBtn.MouseButton1Click:Connect(function()
  setInfZoomState(not S.infZoomEnabled)
end)

setInfZoomState(true)

-- 9. Anti-Void (Default: ON)
local antiVoidBtn = createUtilityRow(F.formatToggleText("🛡️ Anti-Void", true), 2)
UI.antiVoidBtn = antiVoidBtn

local function setAntiVoidState(state)
  local want = (state == true)
  S.antiVoidEnabled = want
  if antiVoidBtn and antiVoidBtn.Parent then
    antiVoidBtn.Text = F.formatToggleText("🛡️ Anti-Void", want)
  end
  if want then
    local myHrp = F.getHRP(S.player)
    local curHum = (S.player.Character and S.player.Character:FindFirstChildOfClass("Humanoid")) or S.hum
    if myHrp then
      local voidFloor = (tonumber(Svc.Workspace.FallenPartsDestroyHeight) or -500) + 80
      if (curHum and curHum.FloorMaterial ~= Enum.Material.Air) or (not S.lastSafePosition and myHrp.Position.Y > voidFloor) then
        S.lastSafePosition = myHrp.CFrame
      end
    end
  end
end
F.setAntiVoidState = setAntiVoidState

antiVoidBtn.MouseButton1Click:Connect(function()
  setAntiVoidState(not S.antiVoidEnabled)
end)

setAntiVoidState(true)

-- 10. Anti-AFK (Default: ON)
local antiAfkBtn = createUtilityRow(F.formatToggleText("💤 Anti-AFK", S.antiAFK ~= false), 3)
UI.antiAfkBtn = antiAfkBtn

antiAfkBtn.MouseButton1Click:Connect(function()
  local nextAfk = not (S.antiAFK ~= false)
  if F.setAntiAfkState then
    F.setAntiAfkState(nextAfk)
  else
    S.antiAFK = nextAfk
  end
  antiAfkBtn.Text = F.formatToggleText("💤 Anti-AFK", S.antiAFK ~= false)
  if F.Notify then
    F.Notify("Anti-AFK", (S.antiAFK ~= false) and "Proteksi idle 20 menit aktif (ON)" or "Anti-AFK dimatikan (OFF)", 2)
  end
end)

refreshUtilityGroupBtn()

-- 11. Admin Guard (Default: Notify)
local GUARD_MODES = { "Notify", "Auto-Hop", "OFF" }
local adminGuardBtn = F.createButton(miscPage, "🚨 Admin Guard: " .. tostring(S.adminGuardMode), 178)
UI.adminGuardBtn = adminGuardBtn

adminGuardBtn.MouseButton1Click:Connect(function()
  if F.cycleAdminGuardMode then
    F.cycleAdminGuardMode()
  else
    local curIdx = table.find(GUARD_MODES, S.adminGuardMode) or 1
    S.adminGuardMode = GUARD_MODES[(curIdx % #GUARD_MODES) + 1]
    if F.setAdminGuardMode then pcall(F.setAdminGuardMode, S.adminGuardMode) end
    if S.adminGuardMode ~= "OFF" and F.scanServerAdmins then pcall(F.scanServerAdmins) end
  end
  adminGuardBtn.Text = "🚨 Admin Guard: " .. tostring(S.adminGuardMode)
  if F.Notify then
    F.Notify("Admin Guard", "Mode diubah ke: " .. tostring(S.adminGuardMode), 2)
  end
end)

-- 12. Respawn (In-Place Void-Safe) & Rejoin
local respawnBtn = createHalfButton("🔄 Respawn", 0.05, 212, THEME.CARD)
local rejoinBtn = createHalfButton("🔁 Rejoin", 0.52, 212, THEME.PRIMARY)

local pendingRespawnCF = nil
local pendingRespawnCamCF = nil
local pendingRespawnUntil = 0
local respawnToken = 0
local respawnHoldConn = nil
local lastKnownAliveCF = nil
local lastKnownGroundedCF = nil
local lastAliveTrackT = 0

local function getSafeVoidFloor()
  return (tonumber(Svc.Workspace.FallenPartsDestroyHeight) or -500) + 40
end

local function isAboveVoid(cf)
  return typeof(cf) == "CFrame" and cf.Position.Y > getSafeVoidFloor()
end

local function isCustomCameraActive()
  return (S.freecamEnabled == true)
    or (S.spectatingPlayer ~= nil)
    or (S.activeSpectateTarget ~= nil)
end

local function makeUprightCFrame(cf)
  local pos = cf.Position
  local look = cf.LookVector
  local flat = Vector3.new(look.X, 0, look.Z)
  if flat.Magnitude > 0.001 then
    return CFrame.lookAt(pos, pos + flat.Unit, Vector3.yAxis)
  end
  return CFrame.new(pos)
end

local function clearRespawnHold()
  if respawnHoldConn then
    pcall(function() respawnHoldConn:Disconnect() end)
    respawnHoldConn = nil
  end
end

track(Svc.RunService.Heartbeat:Connect(function()
  local now = os.clock()
  if (now - lastAliveTrackT) < 0.35 then return end
  lastAliveTrackT = now
  local chr = S.player and S.player.Character
  local hum = chr and chr:FindFirstChildOfClass("Humanoid")
  local hrp = chr and chr:FindFirstChild("HumanoidRootPart")
  if not hrp or not hum or hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead then
    return
  end
  local voidY = getSafeVoidFloor()
  if hrp.Position.Y > voidY then
    local upright = makeUprightCFrame(hrp.CFrame)
    if hum.FloorMaterial ~= Enum.Material.Air then
      lastKnownGroundedCF = upright
      lastKnownAliveCF = upright
    elseif hrp.AssemblyLinearVelocity.Y > -110 or S.airwalkEnabled or S.freecamEnabled or S.freezeEnabled then
      lastKnownAliveCF = upright
    end
  end
end))

local function captureCurrentCharacterCF()
  local chr = S.player and S.player.Character
  local hum = chr and chr:FindFirstChildOfClass("Humanoid")
  local hrp = F.getHRP(S.player) or (chr and (chr:FindFirstChild("HumanoidRootPart") or chr.PrimaryPart))
  local voidY = getSafeVoidFloor()
  local isAlive = (hum ~= nil) and (hum.Health > 0) and (hum:GetState() ~= Enum.HumanoidStateType.Dead)

  if hrp and isAlive and hrp.Position.Y > voidY then
    local fallingToVoid = (hrp.Position.Y <= (voidY + 45)) and (hrp.AssemblyLinearVelocity.Y < -90)
    if not fallingToVoid then
      return makeUprightCFrame(hrp.CFrame)
    end
  end

  if isAboveVoid(lastKnownGroundedCF) and (not hrp or hrp.Position.Y <= (voidY + 45)) then
    return makeUprightCFrame(lastKnownGroundedCF)
  end
  if isAboveVoid(lastKnownAliveCF) then
    return makeUprightCFrame(lastKnownAliveCF)
  end
  if isAboveVoid(S.lastSafePosition) then
    return makeUprightCFrame(S.lastSafePosition)
  end
  if hrp and isAboveVoid(hrp.CFrame) then
    return makeUprightCFrame(hrp.CFrame)
  end
  return nil
end

track(S.player.CharacterAdded:Connect(function(newChr)
  if not pendingRespawnCF or Hub.Alive == false then return end
  if os.clock() > pendingRespawnUntil then
    pendingRespawnCF = nil
    pendingRespawnCamCF = nil
    return
  end

  local targetCF = pendingRespawnCF
  local targetCamCF = pendingRespawnCamCF
  local myTok = respawnToken
  pendingRespawnCF = nil
  pendingRespawnCamCF = nil
  clearRespawnHold()

  if Svc.Workspace.StreamingEnabled and S.player and S.player.RequestStreamAroundAsync then
    task.spawn(function()
      pcall(function() S.player:RequestStreamAroundAsync(targetCF.Position, 3) end)
    end)
  end

  task.spawn(function()
    if Hub.Alive == false or myTok ~= respawnToken or not newChr then return end
    local newHrp = newChr:WaitForChild("HumanoidRootPart", 8)
    local newHum = newChr:WaitForChild("Humanoid", 5)
    if not newHrp or Hub.Alive == false or myTok ~= respawnToken then return end

    local tWait = os.clock()
    while newChr.Parent == nil and (os.clock() - tWait) < 3 do
      task.wait()
      if Hub.Alive == false or myTok ~= respawnToken then return end
    end

    local function placeAtTarget()
      pcall(function()
        newHrp.AssemblyLinearVelocity = Vector3.zero
        newHrp.AssemblyAngularVelocity = Vector3.zero
        newChr:PivotTo(targetCF)
        newHrp.CFrame = targetCF
      end)
      if isAboveVoid(targetCF) then
        S.lastSafePosition = targetCF
      end
    end

    placeAtTarget()
    task.defer(function()
      if Hub.Alive ~= false and myTok == respawnToken and newHrp.Parent then
        placeAtTarget()
        if targetCamCF and not isCustomCameraActive() then
          local cam = Svc.Workspace.CurrentCamera or S.camera
          if cam and (not newHum or cam.CameraSubject == newHum) then
            pcall(function() cam.CFrame = targetCamCF end)
          end
        end
      end
    end)

    local holdStart = os.clock()
    local camRestored = false
    respawnHoldConn = Svc.RunService.Heartbeat:Connect(function()
      if Hub.Alive == false or myTok ~= respawnToken or not newHrp or not newHrp.Parent or (newHum and newHum.Health <= 0) then
        clearRespawnHold()
        return
      end

      local elapsed = os.clock() - holdStart
      if not camRestored and targetCamCF and not isCustomCameraActive() then
        local cam = Svc.Workspace.CurrentCamera or S.camera
        if cam and (not newHum or cam.CameraSubject == newHum) then
          camRestored = true
          pcall(function() cam.CFrame = targetCamCF end)
        end
      end

      if elapsed <= 0.15 then
        placeAtTarget()
      elseif elapsed <= 0.65 then
        if (newHrp.Position - targetCF.Position).Magnitude > 12 then
          placeAtTarget()
        end
      else
        if isAboveVoid(newHrp.CFrame) then
          S.lastSafePosition = makeUprightCFrame(newHrp.CFrame)
        end
        clearRespawnHold()
      end
    end)
  end)
end))

local function respawnInPlace()
  local targetCF = captureCurrentCharacterCF()
  if not targetCF then
    if F.Notify then F.Notify("Respawn", "Posisi aman belum tersedia untuk Respawn di tempat.", 2) end
    return
  end

  respawnToken = respawnToken + 1
  local myTok = respawnToken
  clearRespawnHold()

  local cam = Svc.Workspace.CurrentCamera or S.camera
  pendingRespawnCF = targetCF
  pendingRespawnCamCF = (not isCustomCameraActive() and cam) and cam.CFrame or nil
  local waitBudget = (tonumber(Svc.Players.RespawnTime) or 5) + 10
  pendingRespawnUntil = os.clock() + math.max(waitBudget, 12)
  if isAboveVoid(targetCF) then
    S.lastSafePosition = targetCF
  end

  if Svc.Workspace.StreamingEnabled and S.player and S.player.RequestStreamAroundAsync then
    task.spawn(function()
      pcall(function() S.player:RequestStreamAroundAsync(targetCF.Position, 3) end)
    end)
  end

  if S.freezeEnabled and F.setFreezeState then
    pcall(F.setFreezeState, false, true)
  end

  if F.Notify then
    F.Notify("Respawn di Tempat", "Mereset karakter di titik posisi aman terakhir...", 2)
  end

  local chr = S.player and S.player.Character
  local hum = chr and chr:FindFirstChildOfClass("Humanoid")
  if hum then
    pcall(function() hum.Sit = false end)
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.Dead) end)
    pcall(function() hum.Health = 0 end)
  elseif chr then
    pcall(function() chr:BreakJoints() end)
  end

  if chr then
    task.delay(0.08, function()
      if Hub.Alive == false or myTok ~= respawnToken then return end
      if S.player.Character == chr then
        local h2 = chr:FindFirstChildOfClass("Humanoid")
        if not h2 or h2.Health > 0 then
          pcall(function() chr:BreakJoints() end)
        end
      end
    end)
  end
end
F.respawnInPlace = respawnInPlace

respawnBtn.MouseButton1Click:Connect(respawnInPlace)

rejoinBtn.MouseButton1Click:Connect(function()
  if F.rejoinServer then
    F.rejoinServer()
    return
  end
  if F.Notify then F.Notify("Rejoin", "Memuat ulang ke server ini...", 2) end
  task.spawn(function()
    local ok = false
    if #tostring(game.JobId) > 0 then
      ok = pcall(function()
        Svc.TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, S.player)
      end)
    end
    if not ok then
      pcall(function() Svc.TeleportService:Teleport(game.PlaceId, S.player) end)
    end
  end)
end)

-- 13. Hop Normal & Low Server
local hopNormalBtn = createHalfButton("🌐 Hop Normal", 0.05, 244, THEME.CARD)
local hopLowBtn = createHalfButton("🔉 Low Server", 0.52, 244, THEME.SECONDARY)

local hoppingBusy = false
local function fallbackServerHop(preferLow)
  if hoppingBusy then return end
  hoppingBusy = true
  if F.Notify then
    F.Notify("Server Hop", preferLow and "Mencari server sepi..." or "Mencari server publik lain...", 2.4)
  end
  task.spawn(function()
    local order = preferLow and "Asc" or "Desc"
    local path = string.format("/v1/games/%d/servers/Public?sortOrder=%s&excludeFullGames=true&limit=100", game.PlaceId, order)
    local targetId = nil
    for _, host in ipairs({ "https://games.roblox.com", "https://games.roproxy.com" }) do
      local raw = F.httpGet and F.httpGet(host .. path) or nil
      if type(raw) == "string" and #raw > 0 then
        local okDec, decoded = pcall(function() return Svc.HttpService:JSONDecode(raw) end)
        if okDec and type(decoded) == "table" and type(decoded.data) == "table" then
          local candidates = {}
          for _, srv in ipairs(decoded.data) do
            local sid = type(srv) == "table" and tostring(srv.id or "") or ""
            local playing = tonumber(srv and srv.playing) or 0
            local maxP = tonumber(srv and srv.maxPlayers) or 0
            if sid ~= "" and sid ~= game.JobId and playing > 0 and playing < maxP then
              candidates[#candidates + 1] = sid
              if preferLow and #candidates >= 3 then break end
            end
          end
          if #candidates > 0 then
            targetId = preferLow and candidates[1] or candidates[math.random(1, math.min(#candidates, 12))]
            break
          end
        end
      end
    end
    hoppingBusy = false
    if targetId then
      pcall(function()
        Svc.TeleportService:TeleportToPlaceInstance(game.PlaceId, targetId, S.player)
      end)
    elseif F.Notify then
      F.Notify("Server Hop", "Tidak menemukan server alternatif yang tersedia.", 2.5)
    end
  end)
end

hopNormalBtn.MouseButton1Click:Connect(function()
  if F.serverHop then F.serverHop(false) else fallbackServerHop(false) end
end)

hopLowBtn.MouseButton1Click:Connect(function()
  if F.serverHop then F.serverHop(true) else fallbackServerHop(true) end
end)

-- 14. Copy JobId
local copyJobBtn = F.createButton(miscPage, "📋 Copy JobId (" .. tostring(S.serverId or "Server") .. ")", 276)

copyJobBtn.MouseButton1Click:Connect(function()
  local jid = tostring(game.JobId or "")
  if copyClip and jid ~= "" then
    pcall(copyClip, jid)
    if F.Notify then F.Notify("JobId Disalin", "Server ID: " .. tostring(S.serverId), 2) end
  elseif F.Notify then
    F.Notify("Copy JobId", jid ~= "" and jid or "Studio / Local Server", 2.5)
  end
end)


-- 15. Hotkey Settings (bisa diubah)
local HOTKEY_ROWS = {
  { action = "toggleUI", label = "UI Toggle" },
  { action = "freecam", label = "Freecam" },
  { action = "panic", label = "Panic Unload" }
}
local hkButtons = {}

local function hotkeyDisplayText(action)
  local keyName = (F.getHotkey and F.getHotkey(action)) or "?"
  if action == "freecam" then return "Alt + " .. tostring(keyName) end
  return tostring(keyName)
end

local function refreshHotkeyButtons()
  for _, row in ipairs(HOTKEY_ROWS) do
    local btn = hkButtons[row.action]
    if btn and btn.Parent then
      if S.bindingHotkey == row.action then
        btn.Text = "⌨️ " .. row.label .. ": tekan tombol... (Esc batal)"
      else
        btn.Text = "⌨️ " .. row.label .. ": " .. hotkeyDisplayText(row.action)
      end
    end
  end
end

local hkTitle = Instance.new("TextLabel", miscPage)
hkTitle.Size = UDim2.new(0.9, 0, 0, 16)
hkTitle.Position = UDim2.new(0.05, 0, 0, 346)
hkTitle.BackgroundTransparency = 1
hkTitle.Text = "HOTKEY (klik lalu tekan tombol baru)"
hkTitle.TextColor3 = THEME.SUBTEXT
hkTitle.Font = Enum.Font.GothamBold
hkTitle.TextSize = 9
hkTitle.TextXAlignment = Enum.TextXAlignment.Left

for idx, row in ipairs(HOTKEY_ROWS) do
  local btn = F.createButton(miscPage, "⌨️ " .. row.label, 366 + ((idx - 1) * 32), THEME.CARD)
  hkButtons[row.action] = btn
  btn.MouseButton1Click:Connect(function()
    if S.bindingHotkey == row.action then
      S.bindingHotkey = nil
    else
      S.bindingHotkey = row.action
    end
    refreshHotkeyButtons()
  end)
end
refreshHotkeyButtons()

track(Svc.UIS.InputBegan:Connect(function(input, gpe)
  if not S.bindingHotkey or gpe then return end
  if Svc.UIS:GetFocusedTextBox() then return end
  if input.KeyCode == Enum.KeyCode.Unknown then return end
  local action = S.bindingHotkey
  if input.KeyCode == Enum.KeyCode.Escape then
    S.bindingHotkey = nil
    refreshHotkeyButtons()
    return
  end
  if F.setHotkey and F.setHotkey(action, input.KeyCode.Name) then
    -- Clear after this input event so other key handlers skip it too.
    task.defer(function()
      S.bindingHotkey = nil
      refreshHotkeyButtons()
    end)
    if F.Notify then F.Notify("Hotkey", "Hotkey disimpan: " .. tostring(input.KeyCode.Name), 2) end
  end
end))

-- 16. Panic Unload [End] & Full Environment Teardown
local panicBtn = F.createButton(miscPage, "⚠️ Panic Unload [End]", 310, THEME.DANGER)
local unloadingNow = false
local envRestored = false

local function restoreMiscEnvironment()
  if envRestored then return end
  envRestored = true
  pendingRespawnCF = nil
  pendingRespawnCamCF = nil
  respawnToken = respawnToken + 1
  clearRespawnHold()
  if camTypeConn then
    pcall(function() camTypeConn:Disconnect() end)
    camTypeConn = nil
  end
  S.bindingHotkey = nil
  if F.stopLayout then pcall(F.stopLayout) end
  if S.freecamEnabled and F.setFreecamState then
    pcall(F.setFreecamState, false)
  end
  if S.farClickEnabled and F.setFarClickState then
    pcall(F.setFarClickState, false, true)
  end
  if S.fpsBoosted and F.restoreFpsBoost then
    pcall(F.restoreFpsBoost)
  end
  if S.fullbrightEnabled then
    pcall(setFullbrightState, false, true)
  end
  if S.infZoomEnabled then
    pcall(setInfZoomState, false)
  end
  S.instantEnabled = false
  S.antiVoidEnabled = false
  if F.setAntiAfkState then
    pcall(F.setAntiAfkState, false)
  else
    S.antiAFK = false
  end
  restorePromptDurations()
end

local function triggerPanicUnload()
  if unloadingNow or not Hub.Alive then return end
  unloadingNow = true
  restoreMiscEnvironment()
  if Hub.Cleanup then
    pcall(Hub.Cleanup)
  end
end
F.triggerPanicUnload = triggerPanicUnload

panicBtn.MouseButton1Click:Connect(triggerPanicUnload)

track(Svc.UIS.InputBegan:Connect(function(input, gpe)
  if gpe or S.bindingHotkey or Svc.UIS:GetFocusedTextBox() then return end
  if F.isHotkey and F.isHotkey(input, "panic") then
    triggerPanicUnload()
  end
end))

track({
  Disconnect = function()
    restoreMiscEnvironment()
  end
})

-- Extra settings (saran 5, 8, 9, 10)
local clearCacheBtn = F.createButton(miscPage, "🧹 Clear Module Cache", 462, THEME.DANGER)
clearCacheBtn.MouseButton1Click:Connect(function()
  if env.__dil_clear_cache then pcall(env.__dil_clear_cache) end
  if F.Notify then F.Notify("Cache", "Cache modul dihapus. Reload script untuk unduh ulang.", 3) end
end)

local afkIntervalBtn = F.createButton(miscPage, "⏱️ Anti-AFK Interval: " .. tostring(S.antiAfkInterval or 60) .. "s", 494)
afkIntervalBtn.MouseButton1Click:Connect(function()
  local presets = { 30, 45, 60, 90, 120 }
  local cur = tonumber(S.antiAfkInterval) or 60
  local nextVal = presets[1]
  for i, v in ipairs(presets) do
    if v == cur then nextVal = presets[(i % #presets) + 1]; break end
  end
  if F.setAntiAfkInterval then pcall(F.setAntiAfkInterval, nextVal) end
  S.antiAfkInterval = nextVal
  if afkIntervalBtn and afkIntervalBtn.Parent then
    afkIntervalBtn.Text = "⏱️ Anti-AFK Interval: " .. tostring(nextVal) .. "s"
  end
end)

local espDistBtn = F.createButton(miscPage, "👁️ ESP Jarak Max: " .. tostring(S.espMaxDistance or 2500) .. "m", 526)
espDistBtn.MouseButton1Click:Connect(function()
  local presets = { 250, 500, 1000, 2500, 5000 }
  local cur = tonumber(S.espMaxDistance) or 2500
  local nextVal = presets[1]
  for i, v in ipairs(presets) do
    if v == cur then nextVal = presets[(i % #presets) + 1]; break end
  end
  S.espMaxDistance = nextVal
  if espDistBtn and espDistBtn.Parent then
    espDistBtn.Text = "👁️ ESP Jarak Max: " .. tostring(nextVal) .. "m"
  end
  if F.updateESP then pcall(F.updateESP) end
end)

local espTeamBtn = F.createButton(miscPage, "👁️ ESP Tim: " .. tostring(S.espTeamFilter or "All"), 558)
espTeamBtn.MouseButton1Click:Connect(function()
  local presets = { "All", "Enemies", "Friends" }
  local cur = tostring(S.espTeamFilter or "All")
  local nextVal = presets[1]
  for i, v in ipairs(presets) do
    if v == cur then nextVal = presets[(i % #presets) + 1]; break end
  end
  S.espTeamFilter = nextVal
  if espTeamBtn and espTeamBtn.Parent then
    espTeamBtn.Text = "👁️ ESP Tim: " .. tostring(nextVal)
  end
  if F.updateESP then pcall(F.updateESP) end
end)

local espColorBtn = F.createButton(miscPage, "👁️ ESP Warna: " .. tostring(S.espBoxColor or "Default"), 590)
espColorBtn.MouseButton1Click:Connect(function()
  local presets = { "Default", "Red", "Green", "Blue", "Yellow", "Purple" }
  local cur = tostring(S.espBoxColor or "Default")
  local nextVal = presets[1]
  for i, v in ipairs(presets) do
    if v == cur then nextVal = presets[(i % #presets) + 1]; break end
  end
  S.espBoxColor = nextVal
  if espColorBtn and espColorBtn.Parent then
    espColorBtn.Text = "👁️ ESP Warna: " .. tostring(nextVal)
  end
  if F.updateESP then pcall(F.updateESP) end
end)

local fcSpeedBtn = F.createButton(miscPage, "🎥 Freecam Speed: " .. tostring(S.freecamSpeed or 48), 622)
fcSpeedBtn.MouseButton1Click:Connect(function()
  local presets = { 24, 48, 96, 192 }
  local cur = tonumber(S.freecamSpeed) or 48
  local nextVal = presets[1]
  for i, v in ipairs(presets) do
    if v == cur then nextVal = presets[(i % #presets) + 1]; break end
  end
  S.freecamSpeed = nextVal
  if fcSpeedBtn and fcSpeedBtn.Parent then
    fcSpeedBtn.Text = "🎥 Freecam Speed: " .. tostring(nextVal)
  end
end)

local fcDistBtn = F.createButton(miscPage, "🎥 Freecam Jarak Max: " .. tostring(S.freecamMaxDistance or 500) .. "m", 654)
fcDistBtn.MouseButton1Click:Connect(function()
  local presets = { 100, 250, 500, 1000, 0 }
  local cur = tonumber(S.freecamMaxDistance) or 500
  local nextVal = presets[1]
  for i, v in ipairs(presets) do
    if v == cur then nextVal = presets[(i % #presets) + 1]; break end
  end
  S.freecamMaxDistance = nextVal
  if fcDistBtn and fcDistBtn.Parent then
    fcDistBtn.Text = "🎥 Freecam Jarak Max: " .. (nextVal == 0 and "Unlimited" or (tostring(nextVal) .. "m"))
  end
end)

return true
