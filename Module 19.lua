local env = (getgenv and getgenv()) or nil
local Hub = env and env.__ui_bridge
if not Hub then return end

local Svc, S, THEME, UI, F = Hub.Services, Hub.State, Hub.THEME, Hub.UI, Hub.Funcs
local track = F.TrackConn or function(c) return c end
local miscPage = UI.miscPage

-- ============================================================================
-- WINDOW LAYOUT MANAGER (dipisah dari Module 18 supaya tiap modul lebih ringkas)
-- Menyimpan posisi/ukuran window per PlaceId dan menangani resize grip.
-- ============================================================================
-- ============================================================================
-- AUTO-CONFIG UI LAYOUT PER PLACE ID (Zero-Freeze Deferred Binding)
-- ============================================================================
local LAYOUT_FOLDER = tostring(S.SAVE_FOLDER or "DiLHub_CP")
local LAYOUT_FILE = LAYOUT_FOLDER .. "/UILayouts.json"
local PLACE_KEY = tostring(game.PlaceId or 0)

local layoutReady = false
local layoutDirty = false
local saveToken = 0
local activeResizeLocks = 0
local managedGripSet = setmetatable({}, { __mode = "k" })

local allLayoutsCache = {}
local placeLayout = {}

local function loadLayoutsOnce()
  if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
  local ok, raw = pcall(function()
    if isfile(LAYOUT_FILE) then return readfile(LAYOUT_FILE) end
    return nil
  end)
  if not ok or type(raw) ~= "string" or raw == "" then return end
  local okDec, data = pcall(function() return Svc.HttpService:JSONDecode(raw) end)
  if okDec and type(data) == "table" then
    allLayoutsCache = data
    if type(data[PLACE_KEY]) == "table" then
      placeLayout = data[PLACE_KEY]
    end
  end
end

local function flushPlaceLayoutNow()
  if not layoutDirty or type(writefile) ~= "function" then return end
  layoutDirty = false
  pcall(function()
    if type(makefolder) == "function" and type(isfolder) == "function" and not isfolder(LAYOUT_FOLDER) then
      makefolder(LAYOUT_FOLDER)
    end
    allLayoutsCache[PLACE_KEY] = placeLayout
    writefile(LAYOUT_FILE, Svc.HttpService:JSONEncode(allLayoutsCache))
  end)
end

local function scheduleLayoutSave()
  if not layoutReady or Hub.Alive == false then return end
  layoutDirty = true
  saveToken = saveToken + 1
  local myToken = saveToken
  task.delay(0.55, function()
    if Hub.Alive == false or myToken ~= saveToken then return end
    while Hub.Alive ~= false and myToken == saveToken
      and (activeResizeLocks > 0 or Svc.UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)) do
      task.wait(0.18)
    end
    if Hub.Alive == false or myToken ~= saveToken then return end
    flushPlaceLayoutNow()
  end)
end

local function encodePosition(ud)
  return {
    xs = math.floor((ud.X.Scale * 10000) + 0.5) / 10000,
    xo = math.floor(ud.X.Offset + 0.5),
    ys = math.floor((ud.Y.Scale * 10000) + 0.5) / 10000,
    yo = math.floor(ud.Y.Offset + 0.5)
  }
end

local function decodePosition(tbl)
  if type(tbl) ~= "table" then return nil end
  local xs, xo = tonumber(tbl.xs), tonumber(tbl.xo)
  local ys, yo = tonumber(tbl.ys), tonumber(tbl.yo)
  if xs == nil or xo == nil or ys == nil or yo == nil then return nil end
  return UDim2.new(xs, xo, ys, yo)
end

local function getWindowScaleFactor(win)
  local sc = win and win:FindFirstChildOfClass("UIScale")
  return math.max((sc and tonumber(sc.Scale)) or 1, 0.5)
end

local function clampSizeToViewport(w, h, sf, minW, maxW, minH, maxH)
  local cam = Svc.Workspace.CurrentCamera or S.camera
  local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
  local limW, limH = maxW, maxH
  if vp.X > 120 and vp.Y > 120 then
    limW = math.max(minW, math.min(maxW, math.floor((vp.X - 12) / sf)))
    limH = math.max(minH, math.min(maxH, math.floor((vp.Y - 12) / sf)))
  end
  return math.clamp(math.floor(w + 0.5), minW, limW), math.clamp(math.floor(h + 0.5), minH, limH)
end

local function promoteToDirectGuiChild(inst)
  local cur = inst
  while cur and cur.Parent and cur.Parent ~= UI.gui and cur.Parent:IsA("GuiObject") do
    cur = cur.Parent
  end
  return (cur and cur:IsA("GuiObject")) and cur or nil
end

local function resolveMainWindow()
  if typeof(UI.main) == "Instance" and UI.main:IsA("GuiObject") then
    return promoteToDirectGuiChild(UI.main)
  end
  if typeof(UI.mainFrame) == "Instance" and UI.mainFrame:IsA("GuiObject") then
    return promoteToDirectGuiChild(UI.mainFrame)
  end
  return promoteToDirectGuiChild(miscPage)
end

local function resolveMinimizeIcon(mainWin)
  for _, k in ipairs({ "icon", "minIcon", "floatingIcon", "logoBtn", "openBtn" }) do
    local cand = UI[k]
    if typeof(cand) == "Instance" and cand:IsA("GuiObject") then
      local root = promoteToDirectGuiChild(cand)
      if root and root ~= mainWin then return root end
    end
  end
  if not UI.gui then return nil end
  for _, ch in ipairs(UI.gui:GetChildren()) do
    if ch:IsA("GuiObject")
      and ch ~= mainWin
      and ch ~= UI.chatWindow
      and ch ~= UI.inspectWindow
      and not ch:FindFirstChildOfClass("UIListLayout") then
      local ox, oy = ch.Size.X.Offset, ch.Size.Y.Offset
      if ch:IsA("GuiButton") or (ch.Size.X.Scale == 0 and ch.Size.Y.Scale == 0 and ox >= 22 and ox <= 100 and oy >= 22 and oy <= 100) then
        return ch
      end
    end
  end
  return nil
end

local function bindPositionOnlyElement(slotKey, frame)
  if not frame or not frame.Parent then return end
  placeLayout[slotKey] = type(placeLayout[slotKey]) == "table" and placeLayout[slotKey] or {}
  local entry = placeLayout[slotKey]
  local applying = false

  local savedPos = decodePosition(entry)
  if savedPos then
    applying = true
    frame.Position = savedPos
    if frame.Visible and F.clampGuiToViewport then
      pcall(F.clampGuiToViewport, frame)
    end
    local enc = encodePosition(frame.Position)
    entry.xs, entry.xo, entry.ys, entry.yo = enc.xs, enc.xo, enc.ys, enc.yo
    applying = false
  else
    local enc = encodePosition(frame.Position)
    entry.xs, entry.xo, entry.ys, entry.yo = enc.xs, enc.xo, enc.ys, enc.yo
  end

  track(frame:GetPropertyChangedSignal("Visible"):Connect(function()
    if frame.Visible and F.clampGuiToViewport then
      task.defer(function()
        if Hub.Alive ~= false and frame.Parent and frame.Visible then
          applying = true
          pcall(F.clampGuiToViewport, frame)
          local enc = encodePosition(frame.Position)
          entry.xs, entry.xo, entry.ys, entry.yo = enc.xs, enc.xo, enc.ys, enc.yo
          applying = false
        end
      end)
    end
  end))

  track(frame:GetPropertyChangedSignal("Position"):Connect(function()
    if applying or not layoutReady or Hub.Alive == false then return end
    local enc = encodePosition(frame.Position)
    if entry.xs ~= enc.xs or entry.xo ~= enc.xo or entry.ys ~= enc.ys or entry.yo ~= enc.yo then
      entry.xs, entry.xo, entry.ys, entry.yo = enc.xs, enc.xo, enc.ys, enc.yo
      scheduleLayoutSave()
    end
  end))
end

local function bindResizableWindow(slotKey, win, cfg)
  if not win or not win.Parent then return end
  placeLayout[slotKey] = type(placeLayout[slotKey]) == "table" and placeLayout[slotKey] or {}
  local entry = placeLayout[slotKey]

  local initW = (win.Size.X.Offset > 60) and win.Size.X.Offset or cfg.defaultW
  local initH = (win.Size.Y.Offset > 60) and win.Size.Y.Offset or cfg.defaultH
  local minW = math.min(cfg.minW, initW)
  local minH = math.min(cfg.minH, initH)
  local maxW, maxH = cfg.maxW, cfg.maxH
  local isMinimized = cfg.isMinimized or function() return false end

  local sfInit = getWindowScaleFactor(win)
  local targetW, targetH = initW, initH
  if tonumber(entry.w) and tonumber(entry.h) then
    targetW, targetH = clampSizeToViewport(tonumber(entry.w), tonumber(entry.h), sfInit, minW, maxW, minH, maxH)
  end
  entry.w, entry.h = targetW, targetH

  local st = {
    w = targetW,
    h = targetH,
    applying = true,
    resizing = false,
    expanding = false,
    transitionLock = false,
    expandTw = nil
  }

  local function notifyResize()
    if type(cfg.onResize) == "function" then
      pcall(cfg.onResize, st.w, st.h)
    end
  end
  notifyResize()

  local savedPos = decodePosition(entry)
  if savedPos then
    win.Position = savedPos
  end
  if not isMinimized() then
    win.Size = UDim2.new(0, st.w, 0, st.h)
  end
  if win.Visible and F.clampGuiToViewport then
    pcall(F.clampGuiToViewport, win)
  end
  local initEnc = encodePosition(win.Position)
  entry.xs, entry.xo, entry.ys, entry.yo = initEnc.xs, initEnc.xo, initEnc.ys, initEnc.yo
  st.applying = false

  task.defer(function()
    if Hub.Alive == false or not win.Parent then return end
    local oldGrip = nil
    for _, desc in ipairs(win:GetDescendants()) do
      if desc:IsA("TextButton") and not managedGripSet[desc] and tostring(desc.Text):find("◢", 1, true) then
        oldGrip = desc
        break
      end
    end

    if oldGrip then
      local gripParent = oldGrip.Parent
      local gFont, gTextSize, gColor, gZ = oldGrip.Font, oldGrip.TextSize, oldGrip.TextColor3, oldGrip.ZIndex
      local gAnchor, gPos, gTrans = oldGrip.AnchorPoint, oldGrip.Position, oldGrip.TextTransparency
      local gSize = (oldGrip.Size.X.Offset >= 14) and oldGrip.Size or UDim2.new(0, 22, 0, 22)

      oldGrip.Text = ""
      oldGrip.Size = UDim2.new(0, 0, 0, 0)
      oldGrip.Active = false
      oldGrip.Selectable = false

      local managedGrip = Instance.new("TextButton", gripParent)
      managedGripSet[managedGrip] = true
      managedGrip.Name = F.randomString(8)
      managedGrip.AnchorPoint = gAnchor
      managedGrip.Position = gPos
      managedGrip.Size = gSize
      managedGrip.BackgroundTransparency = 1
      managedGrip.Text = "◢"
      managedGrip.Font = gFont
      managedGrip.TextSize = gTextSize
      managedGrip.TextColor3 = gColor
      managedGrip.TextTransparency = gTrans
      managedGrip.ZIndex = gZ + 1
      managedGrip.Visible = oldGrip.Visible and not isMinimized()

      track(oldGrip:GetPropertyChangedSignal("Visible"):Connect(function()
        managedGrip.Visible = oldGrip.Visible and not isMinimized()
      end))
      track(oldGrip:GetPropertyChangedSignal("TextTransparency"):Connect(function()
        managedGrip.TextTransparency = oldGrip.TextTransparency
      end))

      local activeInput, startPointer, startSize, startWinPos = nil, nil, nil, nil

      local function finishResizeDrag()
        if not activeInput then return end
        activeInput = nil
        if st.resizing then
          st.resizing = false
          activeResizeLocks = math.max(0, activeResizeLocks - 1)
        end
        entry.w, entry.h = st.w, st.h
        notifyResize()
        local enc = encodePosition(win.Position)
        entry.xs, entry.xo, entry.ys, entry.yo = enc.xs, enc.xo, enc.ys, enc.yo
        if slotKey == "chat" and F.rebuildChatDisplay then
          pcall(F.rebuildChatDisplay)
        end
        scheduleLayoutSave()
      end

      managedGrip.InputBegan:Connect(function(input)
        if isMinimized() or activeInput then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
          if st.expandTw then
            pcall(function() st.expandTw:Cancel() end)
            st.expandTw = nil
          end
          st.expanding = false
          st.transitionLock = false
          activeInput = input
          st.resizing = true
          activeResizeLocks = activeResizeLocks + 1
          startPointer = input.Position
          startSize = Vector2.new(st.w, st.h)
          startWinPos = win.Position

          local stateConn
          stateConn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
            if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
              if stateConn then stateConn:Disconnect() end
              if activeInput == input then finishResizeDrag() end
            end
          end)
        end
      end)

      track(Svc.UIS.InputChanged:Connect(function(input)
        if not activeInput then return end
        local isSame = (input == activeInput)
          or (activeInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
        if not isSame then return end

        local sf = getWindowScaleFactor(win)
        local delta = input.Position - startPointer
        local nextW, nextH = clampSizeToViewport(
          startSize.X + (delta.X / sf),
          startSize.Y + (delta.Y / sf),
          sf, minW, maxW, minH, maxH
        )
        st.w, st.h = nextW, nextH
        st.applying = true
        local ap = win.AnchorPoint
        if (ap.X ~= 0 or ap.Y ~= 0) and startWinPos then
          local dx = (nextW - startSize.X) * ap.X * sf
          local dy = (nextH - startSize.Y) * ap.Y * sf
          win.Position = UDim2.new(
            startWinPos.X.Scale,
            math.floor(startWinPos.X.Offset + dx + 0.5),
            startWinPos.Y.Scale,
            math.floor(startWinPos.Y.Offset + dy + 0.5)
          )
        end
        win.Size = UDim2.new(0, nextW, 0, nextH)
        if F.clampGuiToViewport then pcall(F.clampGuiToViewport, win) end
        st.applying = false
      end))

      track(Svc.UIS.InputEnded:Connect(function(input)
        if input == activeInput then finishResizeDrag() end
      end))
    end

    if cfg.hasBarMinimize then
      local origClips = win.ClipsDescendants
      for _, desc in ipairs(win:GetDescendants()) do
        if desc:IsA("TextButton") and (desc.Text == "-" or desc.Text == "+") then
          desc.MouseButton1Click:Connect(function()
            st.transitionLock = true
            if st.expandTw then
              pcall(function() st.expandTw:Cancel() end)
              st.expandTw = nil
            end
            task.defer(function()
              st.transitionLock = false
              if Hub.Alive == false or not win.Parent then return end
              if isMinimized() then
                st.expanding = false
                win.ClipsDescendants = origClips
                return
              end
              st.expanding = true
              win.ClipsDescendants = true
              local okTw, tw = pcall(function()
                return Svc.TweenService:Create(
                  win,
                  TweenInfo.new(cfg.expandDur or 0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
                  { Size = UDim2.new(0, st.w, 0, st.h) }
                )
              end)
              if okTw and tw then
                st.expandTw = tw
                tw.Completed:Connect(function()
                  if st.expandTw == tw then
                    st.expandTw = nil
                    st.expanding = false
                    win.ClipsDescendants = origClips
                    if not isMinimized() and win.Parent then
                      st.applying = true
                      win.Size = UDim2.new(0, st.w, 0, st.h)
                      if F.clampGuiToViewport then pcall(F.clampGuiToViewport, win) end
                      st.applying = false
                    end
                  end
                end)
                tw:Play()
              else
                st.expanding = false
                win.ClipsDescendants = origClips
                st.applying = true
                win.Size = UDim2.new(0, st.w, 0, st.h)
                if F.clampGuiToViewport then pcall(F.clampGuiToViewport, win) end
                st.applying = false
              end
            end)
          end)
          break
        end
      end
    end
  end)

  track(win:GetPropertyChangedSignal("Visible"):Connect(function()
    if win.Visible and Hub.Alive ~= false then
      task.defer(function()
        if Hub.Alive == false or not win.Parent or not win.Visible then return end
        st.applying = true
        if not isMinimized() and not st.resizing and not st.expanding and not st.transitionLock then
          win.Size = UDim2.new(0, st.w, 0, st.h)
        end
        if F.clampGuiToViewport then pcall(F.clampGuiToViewport, win) end
        local enc = encodePosition(win.Position)
        entry.xs, entry.xo, entry.ys, entry.yo = enc.xs, enc.xo, enc.ys, enc.yo
        st.applying = false
      end)
    end
  end))

  track(win:GetPropertyChangedSignal("Size"):Connect(function()
    if st.applying or st.resizing or st.expanding or st.transitionLock or isMinimized() or Hub.Alive == false then
      return
    end
    local curW, curH = win.Size.X.Offset, win.Size.Y.Offset
    if curH <= 42 then return end
    if curW ~= st.w or curH ~= st.h then
      st.applying = true
      win.Size = UDim2.new(0, st.w, 0, st.h)
      if win.Visible and F.clampGuiToViewport then pcall(F.clampGuiToViewport, win) end
      st.applying = false
    end
  end))

  track(win:GetPropertyChangedSignal("Position"):Connect(function()
    if st.applying or not layoutReady or Hub.Alive == false then return end
    local enc = encodePosition(win.Position)
    if entry.xs ~= enc.xs or entry.xo ~= enc.xo or entry.ys ~= enc.ys or entry.yo ~= enc.yo then
      entry.xs, entry.xo, entry.ys, entry.yo = enc.xs, enc.xo, enc.ys, enc.yo
      scheduleLayoutSave()
    end
  end))
end

do
  loadLayoutsOnce()
  local mainWin = resolveMainWindow()
  local minIcon = resolveMinimizeIcon(mainWin)
  if mainWin then UI.mainFrame = UI.mainFrame or mainWin end
  if minIcon then UI.minIcon = UI.minIcon or minIcon end

  local mainTouch = Svc.UIS.TouchEnabled and not Svc.UIS.KeyboardEnabled
  local mainDefaultW = mainTouch and 290 or 320
  local mainMinW = mainTouch and 240 or 265
  local mainMaxW = mainTouch and 560 or 720
  if mainWin then
    bindResizableWindow("main", mainWin, {
      defaultW = mainDefaultW, defaultH = 395,
      minW = mainMinW, maxW = mainMaxW,
      minH = 220, maxH = 680,
      hasBarMinimize = false,
      isMinimized = function() return false end
    })
  end
  if minIcon then
    bindPositionOnlyElement("icon", minIcon)
  end

  task.defer(function()
    if Hub.Alive == false then return end
    local chatTouch = Svc.UIS.TouchEnabled and not Svc.UIS.KeyboardEnabled
    local chatDefaultW = chatTouch and 260 or 300
    local chatMinW = chatTouch and 210 or 235
    local chatMaxW = chatTouch and 520 or 650
    if UI.chatWindow then
      bindResizableWindow("chat", UI.chatWindow, {
        defaultW = chatDefaultW, defaultH = 230,
        minW = chatMinW, maxW = chatMaxW,
        minH = 170, maxH = 520,
        hasBarMinimize = true,
        expandDur = 0.22,
        onResize = function(w, h)
          if F.setChatWindowSize then pcall(F.setChatWindowSize, w, h) end
        end,
        isMinimized = function() return S.chatMinimized == true end
      })
    end
    local inspectTouch = Svc.UIS.TouchEnabled and not Svc.UIS.KeyboardEnabled
    local inspectDefaultW = inspectTouch and 290 or 340
    local inspectMinW = inspectTouch and 290 or 340
    local inspectMaxW = inspectTouch and 560 or 650
    if UI.inspectWindow then
      bindResizableWindow("inspect", UI.inspectWindow, {
        defaultW = inspectDefaultW, defaultH = 275,
        minW = inspectMinW, maxW = inspectMaxW,
        minH = 275, maxH = 520,
        hasBarMinimize = true,
        expandDur = 0.24,
        onResize = function(w, h)
          if F.setInspectWindowSize then pcall(F.setInspectWindowSize, w, h) end
        end,
        isMinimized = function() return S.inspectMinimized == true end
      })
    end
  end)

  task.delay(0.2, function()
    if Hub.Alive ~= false then
      layoutReady = true
    end
  end)
end

F.stopLayout = function()
  if layoutReady and layoutDirty then
    saveToken = saveToken + 1
    flushPlaceLayoutNow()
  end
  layoutReady = false
  saveToken = saveToken + 1
  activeResizeLocks = 0
end

track({
  Disconnect = function()
    if F.stopLayout then pcall(F.stopLayout) end
  end
})

if F.Notify then
  local commitTag = (env and env.__dil_loaded_commit) and tostring(env.__dil_loaded_commit):sub(1, 7) or ""
  local msg = "Fully Loaded!"
  if commitTag ~= "" then msg = msg .. " (" .. commitTag .. ")" end
  F.Notify("DiL HUB", msg, 2.5)
end

return true
