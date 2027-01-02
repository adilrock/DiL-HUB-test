local env = (getgenv and getgenv()) or nil
local Hub = env and env.__ui_bridge
if not Hub then return end

local Svc, S, UI, F = Hub.Services, Hub.State, Hub.UI, Hub.Funcs
local player = S.player
local randomString = F.randomString

Hub.THEME = {
    BG = Color3.fromRGB(22, 25, 32),
    CARD = Color3.fromRGB(34, 39, 50),
    CARD_ROW = Color3.fromRGB(50, 57, 72),
    PRIMARY = Color3.fromRGB(0, 125, 255),
    CYAN_TEXT = Color3.fromRGB(56, 189, 248),
    SECONDARY = Color3.fromRGB(16, 195, 105),
    WARNING = Color3.fromRGB(240, 150, 20),
    DANGER = Color3.fromRGB(220, 50, 60),
    PURPLE = Color3.fromRGB(148, 88, 245),
    TEXT = Color3.fromRGB(245, 247, 250),
    SUBTEXT = Color3.fromRGB(204, 213, 225),
    PLACEHOLDER = Color3.fromRGB(160, 172, 190),
    LIGHT = Color3.fromRGB(28, 33, 44),
    DARK_LIGHT = Color3.fromRGB(64, 74, 92)
}
local THEME = Hub.THEME

local function getMinimizedLogo()
    if getcustomasset and isfile then
        if isfile(S.LOCAL_ICON_FILENAME) then
            local ok, res = pcall(getcustomasset, S.LOCAL_ICON_FILENAME)
            if ok and res and res ~= "" then return res, true end
        elseif isfile(S.SAVE_FOLDER .. "/" .. S.LOCAL_ICON_FILENAME) then
            local ok, res = pcall(getcustomasset, S.SAVE_FOLDER .. "/" .. S.LOCAL_ICON_FILENAME)
            if ok and res and res ~= "" then return res, true end
        end
    end
    return S.CUSTOM_ICON_ASSET_ID, false
end

local gui = Instance.new("ScreenGui")
gui.Name = randomString(math.random(11, 16))
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
pcall(function() gui.ScreenInsets = Enum.ScreenInsets.None end)
gui.DisplayOrder = math.random(12500, 48000)
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function mountGuiSafely(targetGui)
    local mounted = false
    if type(gethui) == "function" then
        pcall(function()
            local hui = gethui()
            if hui then
                targetGui.Parent = hui
                mounted = (targetGui.Parent ~= nil)
            end
        end)
    end
    if not mounted then
        pcall(function()
            targetGui.Parent = Svc.CoreGui
            mounted = (targetGui.Parent ~= nil)
        end)
    end
    if not mounted then
        targetGui.Name = "TouchGui"
        targetGui.DisplayOrder = 15
        targetGui.Parent = player:WaitForChild("PlayerGui")
    end
end
mountGuiSafely(gui)

F.TrackConn(gui:GetPropertyChangedSignal("Enabled"):Connect(function()
    if Hub.Alive and not gui.Enabled then
        gui.Enabled = true
    end
end))

local espContainer = Instance.new("Folder", gui)
espContainer.Name = randomString(10)

UI.gui = gui
UI.espContainer = espContainer
UI.__headerUpgraded = true

local activeNotifs = {}

local function restackNotifications()
    for i = #activeNotifs, 1, -1 do
        local item = activeNotifs[i]
        if not item.frame or not item.frame.Parent then
            table.remove(activeNotifs, i)
        end
    end
    local count = #activeNotifs
    for idx, item in ipairs(activeNotifs) do
        if not item.closing and item.frame and item.frame.Parent then
            local slotOffset = (count - idx) * 66
            local targetPos = UDim2.new(1, -220, 0.82, -slotOffset)
            if item.tween then
                pcall(function() item.tween:Cancel() end)
            end
            local okTw, tw = pcall(function()
                return Svc.TweenService:Create(
                    item.frame,
                    TweenInfo.new(0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
                    { Position = targetPos }
                )
            end)
            if okTw and tw then
                item.tween = tw
                tw:Play()
            else
                item.frame.Position = targetPos
            end
        end
    end
end

F.Notify = function(title, text, duration)
    if not Hub.Alive or not gui or not gui.Parent then return end
    task.spawn(function()
        local notifFrame = Instance.new("Frame", gui)
        notifFrame.Name = randomString(8)
        notifFrame.Size = UDim2.new(0, 215, 0, 60)
        notifFrame.Position = UDim2.new(1, 16, 0.82, 0)
        notifFrame.BackgroundColor3 = THEME.BG
        notifFrame.BorderSizePixel = 0
        notifFrame.ZIndex = 50
        Instance.new("UICorner", notifFrame).CornerRadius = UDim.new(0, 10)

        local stroke = Instance.new("UIStroke", notifFrame)
        stroke.Color = THEME.PRIMARY; stroke.Thickness = 1.4

        local tLabel = Instance.new("TextLabel", notifFrame)
        tLabel.Size = UDim2.new(1, -12, 0.4, 0); tLabel.Position = UDim2.new(0, 6, 0, 3)
        tLabel.Text = tostring(title or ""); tLabel.TextColor3 = THEME.CYAN_TEXT
        tLabel.Font = Enum.Font.GothamBold; tLabel.TextSize = 12; tLabel.BackgroundTransparency = 1
        tLabel.TextTruncate = Enum.TextTruncate.AtEnd; tLabel.ZIndex = 51

        local dLabel = Instance.new("TextLabel", notifFrame)
        dLabel.Size = UDim2.new(1, -12, 0.55, 0); dLabel.Position = UDim2.new(0, 6, 0.42, 0)
        dLabel.Text = tostring(text or ""); dLabel.TextColor3 = THEME.TEXT; dLabel.TextWrapped = true
        dLabel.Font = Enum.Font.Gotham; dLabel.TextSize = 10; dLabel.BackgroundTransparency = 1
        dLabel.ZIndex = 51

        if #activeNotifs >= 4 then
            local oldest = table.remove(activeNotifs, 1)
            if oldest then
                oldest.closing = true
                if oldest.tween then pcall(function() oldest.tween:Cancel() end) end
                if oldest.frame then pcall(function() oldest.frame:Destroy() end) end
            end
        end

        local entry = { frame = notifFrame, tween = nil, closing = false }
        table.insert(activeNotifs, entry)
        restackNotifications()

        task.wait(duration or 3)

        if not entry.closing then
            entry.closing = true
            for i = #activeNotifs, 1, -1 do
                if activeNotifs[i] == entry then
                    table.remove(activeNotifs, i)
                    break
                end
            end
            restackNotifications()
        end

        if notifFrame and notifFrame.Parent then
            if entry.tween then
                pcall(function() entry.tween:Cancel() end)
            end
            local curYScale = notifFrame.Position.Y.Scale
            local curYOff = notifFrame.Position.Y.Offset
            local exitPos = UDim2.new(1, 16, curYScale, curYOff)
            local okOut, outTw = pcall(function()
                return Svc.TweenService:Create(
                    notifFrame,
                    TweenInfo.new(0.36, Enum.EasingStyle.Quart, Enum.EasingDirection.In),
                    { Position = exitPos }
                )
            end)
            if okOut and outTw then
                entry.tween = outTw
                outTw:Play()
                task.wait(0.38)
            end
            if notifFrame and notifFrame.Parent then
                pcall(function() notifFrame:Destroy() end)
            end
        end
    end)
end

local function getScreenBoundsForElement(guiObj)
    local cam = Svc.Workspace.CurrentCamera or S.camera
    local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)

    local screenOriginX, screenOriginY = 0, 0
    if gui and gui.Parent then
        screenOriginX = gui.AbsolutePosition.X
        screenOriginY = gui.AbsolutePosition.Y
    else
        local okIn, tlInset = pcall(function() return Svc.GuiService:GetGuiInset() end)
        if okIn and tlInset then
            screenOriginX = -tlInset.X
            screenOriginY = -tlInset.Y
        end
    end

    local absSize = guiObj.AbsoluteSize
    local isSmallIcon = (absSize.X <= 70 and absSize.Y <= 70)

    local minX = screenOriginX + (isSmallIcon and 4 or (-absSize.X + 75))
    local maxX = screenOriginX + (isSmallIcon and math.max(4, vp.X - absSize.X - 4) or (vp.X - 75))
    local minY = screenOriginY
    local maxY = screenOriginY + math.max(20, vp.Y - (isSmallIcon and (absSize.Y + 4) or 42))

    return minX, maxX, minY, maxY
end

F.clampGuiToViewport = function(guiObj)
    if not guiObj or not guiObj.Parent then return end
    local minX, maxX, minY, maxY = getScreenBoundsForElement(guiObj)

    local absPos = guiObj.AbsolutePosition
    local targetAbsX = math.clamp(absPos.X, minX, maxX)
    local targetAbsY = math.clamp(absPos.Y, minY, maxY)

    local deltaScreenX = targetAbsX - absPos.X
    local deltaScreenY = targetAbsY - absPos.Y

    if math.abs(deltaScreenX) > 0.5 or math.abs(deltaScreenY) > 0.5 then
        local curPos = guiObj.Position
        guiObj.Position = UDim2.new(
            curPos.X.Scale,
            curPos.X.Offset + deltaScreenX,
            curPos.Y.Scale,
            curPos.Y.Offset + deltaScreenY
        )
    end
end

F.makeDraggable = function(triggerObj, moveObj, onInteractCallback)
    moveObj = moveObj or triggerObj
    local activeDragInput = nil
    local dragStart, startPos, startAbsPos = nil, nil, nil

    triggerObj.InputBegan:Connect(function(input)
        if activeDragInput then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            activeDragInput = input
            dragStart = input.Position
            startPos = moveObj.Position
            startAbsPos = moveObj.AbsolutePosition
            if onInteractCallback then onInteractCallback() end

            local stateConn
            stateConn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
                if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
                    if activeDragInput == input then activeDragInput = nil end
                    if stateConn then stateConn:Disconnect() end
                end
            end)
        end
    end)

    F.TrackConn(Svc.UIS.InputChanged:Connect(function(input)
        if not activeDragInput then return end
        local isSameTouch = (input == activeDragInput)
        local isMouseMove = (activeDragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
        if not (isSameTouch or isMouseMove) then return end

        local minX, maxX, minY, maxY = getScreenBoundsForElement(moveObj)

        local rawDx = input.Position.X - dragStart.X
        local rawDy = input.Position.Y - dragStart.Y
        local clampedDx = math.clamp(startAbsPos.X + rawDx, minX, maxX) - startAbsPos.X
        local clampedDy = math.clamp(startAbsPos.Y + rawDy, minY, maxY) - startAbsPos.Y

        moveObj.Position = UDim2.new(
            startPos.X.Scale,
            startPos.X.Offset + clampedDx,
            startPos.Y.Scale,
            startPos.Y.Offset + clampedDy
        )
        if onInteractCallback then onInteractCallback() end
    end))

    F.TrackConn(Svc.UIS.InputEnded:Connect(function(input)
        if input == activeDragInput then
            activeDragInput = nil
        end
    end))
end

local MIN_MAIN_W, MIN_MAIN_H = 265, 240
local MAX_MAIN_W, MAX_MAIN_H = 540, 640

local isTouchDevice = Svc.UIS.TouchEnabled and not Svc.UIS.KeyboardEnabled
local currentMainW = isTouchDevice and 286 or 290
local currentMainH = isTouchDevice and 350 or 415
local userManuallyResizedMain = false

local main = Instance.new("Frame", gui)
main.Name = randomString(10)
main.Size = UDim2.new(0, currentMainW, 0, currentMainH)
main.AnchorPoint = Vector2.new(0, 0)
main.BackgroundColor3 = THEME.BG
main.BackgroundTransparency = 0.04
main.BorderSizePixel = 0
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local mainStroke = Instance.new("UIStroke", main)
mainStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
mainStroke.Color = THEME.DARK_LIGHT; mainStroke.Thickness = 1.5
local mainStrokeGrad = Instance.new("UIGradient", mainStroke)
mainStrokeGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, THEME.PRIMARY),
    ColorSequenceKeypoint.new(0.5, THEME.CYAN_TEXT),
    ColorSequenceKeypoint.new(1, THEME.PURPLE)
})
mainStrokeGrad.Rotation = 35
UI.mainStroke = mainStroke
UI.mainStrokeGrad = mainStrokeGrad

-- Subtle glass sheen across the top of the panel
local glassSheen = Instance.new("Frame", main)
glassSheen.Name = randomString(8)
glassSheen.Size = UDim2.new(1, -2, 0, 96)
glassSheen.Position = UDim2.new(0, 1, 0, 1)
glassSheen.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
glassSheen.BackgroundTransparency = 0.93
glassSheen.BorderSizePixel = 0
glassSheen.ZIndex = 1
glassSheen.Active = false
Instance.new("UICorner", glassSheen).CornerRadius = UDim.new(0, 11)
local glassGrad = Instance.new("UIGradient", glassSheen)
glassGrad.Rotation = 90
glassGrad.Transparency = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0.05),
    NumberSequenceKeypoint.new(1, 1)
})

-- Top accent bar with gradient (header upgrade)
local topAccent = Instance.new("Frame", main)
topAccent.Name = randomString(7)
topAccent.Size = UDim2.new(1, -24, 0, 3)
topAccent.Position = UDim2.new(0, 12, 0, 3)
topAccent.BackgroundColor3 = Color3.new(1, 1, 1)
topAccent.BorderSizePixel = 0
topAccent.ZIndex = 6
Instance.new("UICorner", topAccent).CornerRadius = UDim.new(1, 0)
local accentGrad = Instance.new("UIGradient", topAccent)
accentGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, THEME.PRIMARY),
    ColorSequenceKeypoint.new(0.5, THEME.CYAN_TEXT),
    ColorSequenceKeypoint.new(1, THEME.PURPLE)
})

local uiScale = Instance.new("UIScale", main)
UI.main = main
UI.uiScale = uiScale

local function centerMainWindow()
    local sc = uiScale.Scale
    main.Position = UDim2.new(0.5, -math.floor((currentMainW * sc) * 0.5), 0.5, -math.floor((currentMainH * sc) * 0.5))
end

local logoAssetUrl, isLocalLogo = getMinimizedLogo()

local icon = Instance.new("TextButton", gui)
icon.Name = randomString(8)
icon.Size = UDim2.new(0, 48, 0, 48)
icon.Position = UDim2.new(0, 20, 0.5, -24)
icon.BackgroundColor3 = THEME.BG
icon.BackgroundTransparency = 1
icon.BorderSizePixel = 0
icon.Text = ""
icon.AutoButtonColor = false
icon.Visible = false
Instance.new("UICorner", icon).CornerRadius = UDim.new(0, 12)
UI.icon = icon

local iconFallbackTxt = Instance.new("TextLabel", icon)
iconFallbackTxt.Size = UDim2.new(1, 0, 1, 0)
iconFallbackTxt.BackgroundTransparency = 1
iconFallbackTxt.Text = "DiL"
iconFallbackTxt.TextColor3 = THEME.CYAN_TEXT
iconFallbackTxt.Font = Enum.Font.GothamBold
iconFallbackTxt.TextSize = 13
iconFallbackTxt.Visible = false

local iconImg = Instance.new("ImageLabel", icon)
iconImg.Size = UDim2.new(1, 0, 1, 0)
iconImg.Position = UDim2.new(0, 0, 0, 0)
iconImg.BackgroundTransparency = 1
iconImg.Image = logoAssetUrl
iconImg.ScaleType = Enum.ScaleType.Fit
iconImg.ZIndex = 2

local iconFallbackToken = 0
local logoEverReady = isLocalLogo

local function isLogoTextureReady()
    if logoEverReady then return true end
    if iconImg.IsLoaded then
        logoEverReady = true
        return true
    end
    local ok, sz = pcall(function() return iconImg.ContentImageSize end)
    if ok and typeof(sz) == "Vector2" and sz.X > 0 and sz.Y > 0 then
        logoEverReady = true
        return true
    end
    return false
end

local function hideIconFallback()
    iconFallbackTxt.Visible = false
    icon.BackgroundTransparency = 1
end

local function cancelIconFallbackTimer()
    iconFallbackToken = iconFallbackToken + 1
end

local function showMinimizedIcon()
    cancelIconFallbackTimer()
    hideIconFallback()
    icon.Visible = true
    F.clampGuiToViewport(icon)
    if isLogoTextureReady() then return end
    local myToken = iconFallbackToken
    task.delay(1.5, function()
        if not Hub.Alive or myToken ~= iconFallbackToken then return end
        if not icon or not icon.Visible then return end
        if isLogoTextureReady() then return end
        iconFallbackTxt.Visible = true
        icon.BackgroundTransparency = 1
    end)
end

if not isLocalLogo then
    local function checkLogoReady()
        if isLogoTextureReady() then hideIconFallback() end
    end
    iconImg:GetPropertyChangedSignal("IsLoaded"):Connect(checkLogoReady)
    iconImg:GetPropertyChangedSignal("ContentImageSize"):Connect(checkLogoReady)
end

local baseResponsiveScale = 1.0

F.getFloatingScale = function()
    return math.min(baseResponsiveScale, 1.0)
end

local function getDynamicMaxMainDimensions()
    local cam = Svc.Workspace.CurrentCamera or S.camera
    local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
    local sc = math.max(uiScale.Scale, 0.5)
    local maxW = math.clamp(math.floor((vp.X - 16) / sc), MIN_MAIN_W, MAX_MAIN_W)
    local maxH = math.clamp(math.floor((vp.Y - 10) / sc), MIN_MAIN_H, MAX_MAIN_H)
    return maxW, maxH
end

local isFirstScaleInit = true
local function updateResponsiveScale()
    local cam = Svc.Workspace.CurrentCamera or S.camera
    S.camera = cam
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local minAxis = math.min(vp.X, vp.Y)

    if vp.Y < 520 or isTouchDevice then
        -- Fit the window inside narrow or short screens.
        local fitScale = math.min((vp.X - 12) / 300, (vp.Y - 12) / 430)
        baseResponsiveScale = math.clamp(fitScale, 0.68, 0.92)
        if not userManuallyResizedMain then
            currentMainW = 286
            currentMainH = math.clamp(math.floor((vp.Y - 16) / baseResponsiveScale), MIN_MAIN_H, 380)
        end
    elseif minAxis < 800 then
        baseResponsiveScale = 0.95
        if not userManuallyResizedMain then
            currentMainW = 288
            currentMainH = 395
        end
    else
        baseResponsiveScale = 1.02
        if not userManuallyResizedMain then
            currentMainW = 290
            currentMainH = 415
        end
    end

    uiScale.Scale = baseResponsiveScale
    local maxW, maxH = getDynamicMaxMainDimensions()
    currentMainW = math.clamp(currentMainW, MIN_MAIN_W, maxW)
    currentMainH = math.clamp(currentMainH, MIN_MAIN_H, maxH)
    main.Size = UDim2.new(0, currentMainW, 0, currentMainH)

    if isFirstScaleInit then
        isFirstScaleInit = false
        centerMainWindow()
    end

    if UI.chatScale then UI.chatScale.Scale = math.min(baseResponsiveScale, 1.0) end
    if UI.inspectScale then UI.inspectScale.Scale = math.min(baseResponsiveScale, 1.0) end

    task.defer(function()
        F.clampGuiToViewport(main)
        F.clampGuiToViewport(icon)
        if UI.chatWindow then F.clampGuiToViewport(UI.chatWindow) end
        if UI.inspectWindow then F.clampGuiToViewport(UI.inspectWindow) end
    end)
end
updateResponsiveScale()

local camViewportConn = nil
local function bindCameraViewport(cam)
    if camViewportConn then pcall(function() camViewportConn:Disconnect() end); camViewportConn = nil end
    if cam then
        camViewportConn = F.TrackConn(cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale))
    end
end
bindCameraViewport(S.camera)

F.TrackConn(Svc.Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if Svc.Workspace.CurrentCamera then
        S.camera = Svc.Workspace.CurrentCamera
        updateResponsiveScale()
        bindCameraViewport(S.camera)
    end
end))

local mainResizeHandle = Instance.new("TextButton", main)
mainResizeHandle.Size = UDim2.new(0, 24, 0, 24)
mainResizeHandle.AnchorPoint = Vector2.new(1, 1)
mainResizeHandle.Position = UDim2.new(1, -2, 1, -2)
mainResizeHandle.BackgroundTransparency = 1
mainResizeHandle.Text = "◢"
mainResizeHandle.TextColor3 = THEME.CYAN_TEXT
mainResizeHandle.Font = Enum.Font.GothamBold
mainResizeHandle.TextSize = 14
mainResizeHandle.ZIndex = 25

local activeResizeInput, mainResizeStartPos, startMainSize = nil, nil, nil
mainResizeHandle.InputBegan:Connect(function(input)
    if activeResizeInput then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        activeResizeInput = input
        mainResizeStartPos = input.Position
        startMainSize = Vector2.new(currentMainW, currentMainH)
        userManuallyResizedMain = true

        local stateConn
        stateConn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
            if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
                if activeResizeInput == input then activeResizeInput = nil end
                if stateConn then stateConn:Disconnect() end
            end
        end)
    end
end)

F.TrackConn(Svc.UIS.InputChanged:Connect(function(input)
    if not activeResizeInput then return end
    local isSame = (input == activeResizeInput) or (activeResizeInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
    if not isSame then return end

    local delta = input.Position - mainResizeStartPos
    local sc = math.max(uiScale.Scale, 0.5)
    local maxW, maxH = getDynamicMaxMainDimensions()

    currentMainW = math.clamp(math.floor(startMainSize.X + (delta.X / sc)), MIN_MAIN_W, maxW)
    currentMainH = math.clamp(math.floor(startMainSize.Y + (delta.Y / sc)), MIN_MAIN_H, maxH)
    main.Size = UDim2.new(0, currentMainW, 0, currentMainH)
    F.clampGuiToViewport(main)
end))

F.TrackConn(Svc.UIS.InputEnded:Connect(function(input)
    if input == activeResizeInput then activeResizeInput = nil end
end))

local headerFrame = Instance.new("Frame", main)
headerFrame.Size = UDim2.new(1, -40, 0, 62)
headerFrame.BackgroundTransparency = 1
headerFrame.Active = true
F.makeDraggable(headerFrame, main)

local title = Instance.new("TextLabel", main)
title.Size = UDim2.new(1, -80, 0, 24)
title.Position = UDim2.new(0, 40, 0, 6)
title.Text = "DiL HUB v1.0"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.BackgroundTransparency = 1
title.TextXAlignment = Enum.TextXAlignment.Center
title.TextYAlignment = Enum.TextYAlignment.Center
title.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
title.TextStrokeTransparency = 0.42
title.ZIndex = 5
local titleGrad = Instance.new("UIGradient", title)
titleGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(125, 211, 252)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255))
})
UI.titleLabel = title

local min = Instance.new("TextButton", main)
min.AnchorPoint = Vector2.new(1, 0)
min.Size = UDim2.new(0, 24, 0, 24)
min.Position = UDim2.new(1, -8, 0, 6)
min.Text = "-"
min.BackgroundColor3 = THEME.PRIMARY
min.TextColor3 = Color3.new(1, 1, 1)
min.Font = Enum.Font.GothamBold
min.TextSize = 14
min.ZIndex = 6
Instance.new("UICorner", min).CornerRadius = UDim.new(0, 7)

local headerBadge = Instance.new("Frame", main)
headerBadge.Name = randomString(9)
headerBadge.Size = UDim2.new(1, -16, 0, 22)
headerBadge.Position = UDim2.new(0, 8, 0, 34)
headerBadge.BackgroundColor3 = Color3.new(1, 1, 1)
headerBadge.BackgroundTransparency = 0.04
headerBadge.BorderSizePixel = 0
headerBadge.Active = false
headerBadge.ZIndex = 4
Instance.new("UICorner", headerBadge).CornerRadius = UDim.new(0, 6)
local badgeGrad = Instance.new("UIGradient", headerBadge)
badgeGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 16, 26)),
    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(16, 34, 60)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 24, 62))
})
local badgeStroke = Instance.new("UIStroke", headerBadge)
badgeStroke.Color = Color3.fromRGB(72, 202, 255)
badgeStroke.Thickness = 1.15
badgeStroke.Transparency = 0.28

local function makeBadgeSep(xScale)
    local sep = Instance.new("Frame", headerBadge)
    sep.AnchorPoint = Vector2.new(0.5, 0.5)
    sep.Size = UDim2.new(0, 1, 0, 12)
    sep.Position = UDim2.new(xScale, 0, 0.5, 0)
    sep.BackgroundColor3 = Color3.fromRGB(72, 202, 255)
    sep.BackgroundTransparency = 0.55
    sep.BorderSizePixel = 0
    sep.ZIndex = 5
    return sep
end
makeBadgeSep(0.40)
makeBadgeSep(0.66)

local function escapeRichText(raw)
    return tostring(raw or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
end

local gameLabel = Instance.new("TextLabel", headerBadge)
gameLabel.Name = "GameName"
gameLabel.Size = UDim2.new(0.40, -14, 1, 0)
gameLabel.Position = UDim2.new(0, 8, 0, 0)
gameLabel.BackgroundTransparency = 1
gameLabel.RichText = true
gameLabel.Font = Enum.Font.GothamBold
gameLabel.TextSize = 10
gameLabel.TextColor3 = Color3.fromRGB(245, 250, 255)
gameLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
gameLabel.TextStrokeTransparency = 0.18
gameLabel.TextXAlignment = Enum.TextXAlignment.Left
gameLabel.TextYAlignment = Enum.TextYAlignment.Center
gameLabel.TextWrapped = false
gameLabel.TextTruncate = Enum.TextTruncate.AtEnd
gameLabel.ZIndex = 5
UI.gameLabel = gameLabel

local pingLabel = Instance.new("TextLabel", headerBadge)
pingLabel.Name = "Ping"
pingLabel.Size = UDim2.new(0.26, -8, 1, 0)
pingLabel.Position = UDim2.new(0.40, 4, 0, 0)
pingLabel.BackgroundTransparency = 1
pingLabel.RichText = true
pingLabel.Font = Enum.Font.GothamBold
pingLabel.TextSize = 10
pingLabel.TextColor3 = Color3.fromRGB(245, 250, 255)
pingLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
pingLabel.TextStrokeTransparency = 0.18
pingLabel.TextXAlignment = Enum.TextXAlignment.Center
pingLabel.TextYAlignment = Enum.TextYAlignment.Center
pingLabel.TextWrapped = false
pingLabel.ZIndex = 5
UI.pingLabel = pingLabel

local playersLabel = Instance.new("TextLabel", headerBadge)
playersLabel.AnchorPoint = Vector2.new(1, 0)
playersLabel.Size = UDim2.new(0.34, -16, 1, 0)
playersLabel.Position = UDim2.new(1, -8, 0, 0)
playersLabel.BackgroundTransparency = 1
playersLabel.RichText = true
playersLabel.Font = Enum.Font.GothamBold
playersLabel.TextSize = 10
playersLabel.TextColor3 = Color3.fromRGB(245, 250, 255)
playersLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
playersLabel.TextStrokeTransparency = 0.18
playersLabel.TextXAlignment = Enum.TextXAlignment.Right
playersLabel.TextYAlignment = Enum.TextYAlignment.Center
playersLabel.TextWrapped = false
playersLabel.ZIndex = 5
UI.playersLabel = playersLabel

local StatsSvc = nil
pcall(function() StatsSvc = game:GetService("Stats") end)

local badgeScale = Instance.new("UIScale", headerBadge)
badgeScale.Scale = 1
local badgePulseTween = nil
local function pulseBadge()
    if not badgeScale or not badgeScale.Parent then return end
    if badgePulseTween then pcall(function() badgePulseTween:Cancel() end) end
    badgeScale.Scale = 1.035
    local okTw, tw = pcall(function()
        return Svc.TweenService:Create(badgeScale, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
    end)
    if okTw and tw then
        badgePulseTween = tw
        tw:Play()
    else
        badgeScale.Scale = 1
    end
end

-- Live FPS chip in header
local fpsChip = Instance.new("Frame", main)
fpsChip.Name = randomString(7)
fpsChip.Size = UDim2.new(0, 48, 0, 22)
fpsChip.Position = UDim2.new(0, 8, 0, 6)
fpsChip.BackgroundColor3 = THEME.CARD
fpsChip.BorderSizePixel = 0
fpsChip.ZIndex = 5
Instance.new("UICorner", fpsChip).CornerRadius = UDim.new(0, 6)
local fpsStroke = Instance.new("UIStroke", fpsChip)
fpsStroke.Color = THEME.DARK_LIGHT
fpsStroke.Thickness = 1
fpsStroke.Transparency = 0.4

local fpsLabel = Instance.new("TextLabel", fpsChip)
fpsLabel.Size = UDim2.new(1, 0, 1, 0)
fpsLabel.BackgroundTransparency = 1
fpsLabel.Font = Enum.Font.GothamBold
fpsLabel.TextSize = 10
fpsLabel.TextColor3 = THEME.CYAN_TEXT
fpsLabel.Text = "FPS --"
fpsLabel.ZIndex = 6
UI.fpsChip = fpsChip
UI.fpsLabel = fpsLabel

local function setGameNameLabel(rawName)
    if not gameLabel or not gameLabel.Parent then return end
    local nm = tostring(rawName or "Roblox")
    if #nm > 28 then nm = nm:sub(1, 27) .. "…" end
    gameLabel.Text = '<font color="#FFFFFF">🎮 ' .. escapeRichText(nm) .. '</font>'
end

gameLabel.TextTransparency = 1
setGameNameLabel((game and game.Name) or "Roblox")
local okFade, fadeTw = pcall(function()
    return Svc.TweenService:Create(gameLabel, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 })
end)
if okFade and fadeTw then fadeTw:Play() else gameLabel.TextTransparency = 0 end

task.spawn(function()
    local okInfo, info = pcall(function()
        return Svc.MarketplaceService:GetProductInfo(game.PlaceId)
    end)
    if Hub.Alive == false then return end
    if okInfo and info and type(info.Name) == "string" and info.Name ~= "" then
        setGameNameLabel(info.Name)
    end
end)

F.updatePing = function(ms)
    if not pingLabel or not pingLabel.Parent then return end
    local v = math.floor(tonumber(ms) or -1)
    local colHex = (v >= 0 and v <= 80) and "#4DFF88" or ((v > 80 and v <= 180) and "#FFD84D" or "#FF6B6B")
    local shown = (v >= 0) and (tostring(v) .. "ms") or "--"
    pingLabel.Text = string.format('<font color="#7DD3FC">PING</font> <font color="%s">%s</font>', colHex, shown)
end

task.spawn(function()
    local lastShown = nil
    while Hub.Alive ~= false and pingLabel and pingLabel.Parent do
        local okPing, pingVal = pcall(function()
            if StatsSvc then
                local item = StatsSvc.Network.ServerStatsItem["Data Ping"]
                if item then return item:GetValue() end
            end
            return -1
        end)
        local newVal = (okPing and tonumber(pingVal)) or -1
        if newVal ~= lastShown then
            lastShown = newVal
            F.updatePing(newVal)
        end
        task.wait(1)
    end
end)

F.updateServerHeaderInfo = function()
    if not playersLabel or not playersLabel.Parent then return end
    local curP = #Svc.Players:GetPlayers()
    local maxP = tonumber(Svc.Players.MaxPlayers) or 0
    local countHex = (maxP > 0 and (curP / maxP) >= 0.85) and "#FFD84D" or "#4DFF88"
    local fontSz = (headerBadge.AbsoluteSize.X > 0 and headerBadge.AbsoluteSize.X < 280) and 10 or 11
    gameLabel.TextSize = fontSz
    pingLabel.TextSize = fontSz
    playersLabel.TextSize = fontSz
    playersLabel.Text = string.format('<font color="#7DD3FC">PLAYERS</font> <font color="%s">%d/%d</font>', countHex, curP, maxP)
end
F.updateServerHeaderInfo()
task.defer(F.updateServerHeaderInfo)

F.TrackConn(headerBadge:GetPropertyChangedSignal("AbsoluteSize"):Connect(F.updateServerHeaderInfo))
F.TrackConn(Svc.Players.PlayerAdded:Connect(function() task.defer(function() F.updateServerHeaderInfo(); pulseBadge() end) end))
F.TrackConn(Svc.Players.PlayerRemoving:Connect(function() task.defer(function() F.updateServerHeaderInfo(); pulseBadge() end) end))

local fpsFrames, fpsElapsed, fpsLastShown = 0, 0, -1
F.updateFpsChip = function(fps)
    if not fpsLabel or not fpsLabel.Parent then return end
    local v = math.floor(tonumber(fps) or 0)
    if v == fpsLastShown then return end
    fpsLastShown = v
    local col = (v >= 50 and THEME.SECONDARY) or (v >= 28 and THEME.WARNING) or THEME.DANGER
    fpsLabel.Text = "FPS " .. tostring(v)
    fpsLabel.TextColor3 = col
    fpsStroke.Color = col
    fpsStroke.Transparency = 0.35
end
task.spawn(function()
    while Hub.Alive ~= false and fpsLabel and fpsLabel.Parent do
        local dt = Svc.RunService.RenderStepped:Wait()
        fpsFrames = fpsFrames + 1
        fpsElapsed = fpsElapsed + dt
        if fpsElapsed >= 0.5 then
            F.updateFpsChip(fpsFrames / fpsElapsed)
            fpsFrames, fpsElapsed = 0, 0
        end
    end
end)

-- Slow pulsing border glow and soft accent shimmer
local glowPhase = 0
task.spawn(function()
    while Hub.Alive ~= false and main and main.Parent do
        local dt = task.wait(0.05) or 0.05
        if main.Visible then
            glowPhase = glowPhase + dt
            local pulse = (math.sin(glowPhase * 2.2) + 1) * 0.5
            if mainStroke and mainStroke.Parent then
                mainStroke.Transparency = 0.16 + (pulse * 0.36)
                mainStroke.Thickness = 1.3 + (pulse * 0.6)
            end
            if accentGrad and accentGrad.Parent then
                accentGrad.Offset = Vector2.new(math.sin(glowPhase * 0.9) * 0.25, 0)
            end
        end
    end
end)

local iconPressPos = nil
local iconWasDragged = false

icon.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        iconPressPos = input.Position
        iconWasDragged = false
    end
end)
F.TrackConn(Svc.UIS.InputChanged:Connect(function(input)
    if iconPressPos and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        if (input.Position - iconPressPos).Magnitude > 10 then
            iconWasDragged = true
        end
    end
end))
F.TrackConn(Svc.UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        task.defer(function() iconPressPos = nil end)
    end
end))
F.makeDraggable(icon, icon)

-- Smooth slide animation for open / close
local mainAnimToken = 0
local mainAnimTween = nil

local function cancelMainAnim()
    mainAnimToken = mainAnimToken + 1
    if mainAnimTween then
        pcall(function() mainAnimTween:Cancel() end)
        mainAnimTween = nil
    end
    return mainAnimToken
end

local function openMainAnimated(doCenter)
    local token = cancelMainAnim()
    if doCenter then centerMainWindow() end
    cancelIconFallbackTimer()
    hideIconFallback()
    F.clampGuiToViewport(main)
    local finalPos = main.Position
    local startPos = UDim2.new(finalPos.X.Scale, finalPos.X.Offset, finalPos.Y.Scale, finalPos.Y.Offset + 16)
    main.Position = startPos
    main.Visible = true
    icon.Visible = false
    local okTw, tw = pcall(function()
        return Svc.TweenService:Create(
            main,
            TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
            { Position = finalPos }
        )
    end)
    if okTw and tw then
        mainAnimTween = tw
        tw:Play()
        F.TrackConn(tw.Completed:Connect(function(state)
            if token ~= mainAnimToken or Hub.Alive == false then return end
            if state == Enum.PlaybackState.Completed then
                main.Position = finalPos
            end
        end))
    else
        main.Position = finalPos
    end
end

local function closeMainAnimated()
    if not main.Visible then return end
    local token = cancelMainAnim()
    local finalPos = main.Position
    local outPos = UDim2.new(finalPos.X.Scale, finalPos.X.Offset, finalPos.Y.Scale, finalPos.Y.Offset + 14)
    local okTw, tw = pcall(function()
        return Svc.TweenService:Create(
            main,
            TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
            { Position = outPos }
        )
    end)
    local function finishHide()
        if token ~= mainAnimToken or Hub.Alive == false then return end
        main.Position = finalPos
        main.Visible = false
        showMinimizedIcon()
    end
    if okTw and tw then
        mainAnimTween = tw
        tw:Play()
        task.delay(0.14, finishHide)
    else
        finishHide()
    end
end

min.MouseButton1Click:Connect(function()
    closeMainAnimated()
end)

icon.MouseButton1Click:Connect(function()
    if iconWasDragged then
        iconWasDragged = false
        return
    end
    openMainAnimated(false)
end)

F.TrackConn(Svc.UIS.InputBegan:Connect(function(input, gpe)
    if not gpe and not Svc.UIS:GetFocusedTextBox() and F.isHotkey(input, "toggleUI") then
        if main.Visible then
            closeMainAnimated()
        else
            openMainAnimated(true)
        end
    end
end))

local TAB_ICONS = {
    PLAYER = "👤",
    TELEPORT = "🌀",
    SUMMIT = "⛰️",
    MISC = "🛠️"
}

local tabs = Instance.new("Frame", main)
tabs.Size = UDim2.new(1, 0, 0, 30)
tabs.Position = UDim2.new(0, 0, 0, 62)
tabs.BackgroundColor3 = THEME.LIGHT
tabs.BorderSizePixel = 0
tabs.ClipsDescendants = true
UI.tabs = tabs

local tabBottomLine = Instance.new("Frame", tabs)
tabBottomLine.Size = UDim2.new(1, 0, 0, 1)
tabBottomLine.Position = UDim2.new(0, 0, 1, -1)
tabBottomLine.BackgroundColor3 = THEME.DARK_LIGHT
tabBottomLine.BorderSizePixel = 0
tabBottomLine.ZIndex = 2

local tabIndicator = Instance.new("Frame", tabs)
tabIndicator.Name = randomString(7)
tabIndicator.AnchorPoint = Vector2.new(0, 1)
tabIndicator.Size = UDim2.new(0, 0, 0, 3)
tabIndicator.Position = UDim2.new(0, 0, 1, 0)
tabIndicator.BackgroundColor3 = Color3.new(1, 1, 1)
tabIndicator.BorderSizePixel = 0
tabIndicator.ZIndex = 3
Instance.new("UICorner", tabIndicator).CornerRadius = UDim.new(1, 0)
local tabIndicatorGrad = Instance.new("UIGradient", tabIndicator)
tabIndicatorGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, THEME.PRIMARY),
    ColorSequenceKeypoint.new(1, THEME.CYAN_TEXT)
})
local tabIndicatorTween = nil

local pages = Instance.new("Frame", main)
pages.Size = UDim2.new(1, 0, 1, -118)
pages.Position = UDim2.new(0, 0, 0, 94)
pages.BackgroundTransparency = 1
UI.pages = pages

local TAB_HINTS = {
    PLAYER = "Press buttons to toggle ON/OFF. Drag sliders to change values.",
    TELEPORT = "Search a player name in the search box, then press an action button.",
    SUMMIT = "Save positions with CP, then load them again anytime.",
    MISC = "The Utility Menu holds extra tools. Press a button to toggle ON/OFF.",
    POOL = "Press Billiard Aim ON, then open the pool table. Bot aims and shoots."
}

local tabHint = Instance.new("TextLabel", main)
tabHint.Name = "TabHint"
tabHint.Size = UDim2.new(1, -34, 0, 18)
tabHint.Position = UDim2.new(0, 10, 1, -22)
tabHint.BackgroundTransparency = 1
tabHint.Font = Enum.Font.GothamMedium
tabHint.TextSize = 10
tabHint.TextColor3 = THEME.SUBTEXT
tabHint.TextXAlignment = Enum.TextXAlignment.Left
tabHint.TextYAlignment = Enum.TextYAlignment.Center
tabHint.TextTruncate = Enum.TextTruncate.AtEnd
tabHint.Text = ""
tabHint.ZIndex = 5
UI.tabHint = tabHint

local tabEntries = {}
local activeTabEntry = nil

local function moveTabIndicator(entry, instant)
    if not entry or not tabIndicator then return end
    local targetPos = UDim2.new(entry.btn.Position.X.Scale, 0, 1, 0)
    local targetSize = UDim2.new(entry.btn.Size.X.Scale, 0, 0, 3)
    if tabIndicatorTween then
        pcall(function() tabIndicatorTween:Cancel() end)
        tabIndicatorTween = nil
    end
    if instant then
        tabIndicator.Position = targetPos
        tabIndicator.Size = targetSize
        return
    end
    local okTw, tw = pcall(function()
        return Svc.TweenService:Create(
            tabIndicator,
            TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
            { Position = targetPos, Size = targetSize }
        )
    end)
    if okTw and tw then
        tabIndicatorTween = tw
        tw:Play()
    else
        tabIndicator.Position = targetPos
        tabIndicator.Size = targetSize
    end
end

local function refreshTabLayout()
    local total = #tabEntries
    if total == 0 then return end
    local wScale = 1 / total
    local fontSz = 10
    for idx, item in ipairs(tabEntries) do
        item.btn.Size = UDim2.new(wScale, 0, 1, 0)
        item.btn.Position = UDim2.new((idx - 1) * wScale, 0, 0, 0)
        item.btn.TextSize = fontSz
    end
    if activeTabEntry then
        moveTabIndicator(activeTabEntry, true)
    end
end

local function updateTabHint(name)
    if not tabHint then return end
    tabHint.Text = TAB_HINTS[name] or ""
end

F.switchTab = function(targetKey, instant)
    local matched = nil
    for idx, item in ipairs(tabEntries) do
        local isMatch = (item.name == targetKey) or (idx == targetKey) or (item.page == targetKey)
        item.page.Visible = isMatch
        item.btn.TextColor3 = isMatch and THEME.CYAN_TEXT or THEME.SUBTEXT
        if isMatch then matched = item end
    end
    if matched then
        activeTabEntry = matched
        moveTabIndicator(matched, instant == true)
        updateTabHint(matched.name)
    end
end

F.registerTab = function(tabName, exactCanvasY)
    local key = tostring(tabName)
    if Hub.Tabs[key] then
        if exactCanvasY then
            Hub.Tabs[key].CanvasSize = UDim2.new(0, 0, 0, exactCanvasY)
        end
        return Hub.Tabs[key]
    end

    local b = Instance.new("TextButton", tabs)
    local iconPrefix = TAB_ICONS[key]
    b.Text = iconPrefix and (iconPrefix .. " " .. key) or key
    b.BackgroundColor3 = THEME.LIGHT
    b.TextColor3 = THEME.SUBTEXT
    b.Font = Enum.Font.GothamBold
    b.TextSize = 10
    b.BorderSizePixel = 0

    local sf = Instance.new("ScrollingFrame", pages)
    sf.Size = UDim2.new(1, 0, 1, 0)
    sf.BackgroundTransparency = 1
    sf.BorderSizePixel = 0
    sf.CanvasSize = UDim2.new(0, 0, 0, exactCanvasY or 400)
    sf.ScrollBarThickness = 3
    sf.ScrollBarImageColor3 = THEME.PRIMARY
    sf.Visible = false

    local entry = { name = key, btn = b, page = sf }
    table.insert(tabEntries, entry)
    Hub.Tabs[key] = sf

    b.MouseButton1Click:Connect(function()
        F.switchTab(sf)
    end)

    refreshTabLayout()
    if #tabEntries == 1 then
        F.switchTab(sf, true)
    end

    return sf
end

UI.playerPage = F.registerTab("PLAYER", 424)
UI.tpPage = F.registerTab("TELEPORT", 504)
UI.teleportPage = UI.tpPage
UI.summitPage = F.registerTab("SUMMIT", 315)
UI.miscPage = F.registerTab("MISC", 350)

return true
