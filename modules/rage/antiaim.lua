-- Зажата ли клавиша движения (WASD/прыжок). Раньше этой функции не существовало,
-- и AntiAim.Update падал на её вызове каждый кадр - анти-аим был полностью мёртв.
local function aaInputHeld()
    return UserInputService:IsKeyDown(Enum.KeyCode.W)
        or UserInputService:IsKeyDown(Enum.KeyCode.A)
        or UserInputService:IsKeyDown(Enum.KeyCode.S)
        or UserInputService:IsKeyDown(Enum.KeyCode.D)
        or UserInputService:IsKeyDown(Enum.KeyCode.Space)
end

function AntiAim.Update(deltaTime)
    local enabled = flag("AAEnabled", false) == true
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = findRootPart(char)

    if AntiAim.OriginalHumanoid and AntiAim.OriginalHumanoid ~= hum then
        if AntiAim.OriginalHumanoid.Parent then AntiAim.OriginalHumanoid.AutoRotate = AntiAim.OriginalAutoRotate end
        AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = nil, nil
    end
    if not enabled or not hum or hum.Health <= 0 or not root then
        if AntiAim.OriginalHumanoid then
            if AntiAim.OriginalHumanoid.Parent then AntiAim.OriginalHumanoid.AutoRotate = AntiAim.OriginalAutoRotate end
            AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = nil, nil
        end
    if AntiAim.OriginalNeck and AntiAim.OriginalNeck.Parent and AntiAim.OriginalNeckC0 then
        AntiAim.OriginalNeck.C0 = AntiAim.OriginalNeckC0
    end
    if AntiAim.SavedHeadLookDisabled ~= nil then
        local ps = LocalPlayer:FindFirstChild("PlayerScripts")
        local headLook = ps and ps:FindFirstChild("HeadLook")
        if headLook and headLook:IsA("LocalScript") then
            headLook.Disabled = AntiAim.SavedHeadLookDisabled
        end
        AntiAim.SavedHeadLookDisabled = nil
    end
    AntiAim.OriginalNeck, AntiAim.OriginalNeckC0 = nil, nil
        AntiAim.PinnedPosition, AntiAim.PinnedCharacter = nil, nil
        return
    end
    if not AntiAim.OriginalHumanoid then
        AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = hum, hum.AutoRotate
    end
    hum.AutoRotate = false

     
     
     
    if AntiAim.PinnedCharacter ~= char then
        AntiAim.PinnedCharacter = char
        AntiAim.PinnedPosition = root.Position
    end
    local aaState = hum:GetState()
    local pinMoving = aaInputHeld()
        or aaState == Enum.HumanoidStateType.Jumping
        or aaState == Enum.HumanoidStateType.Freefall
        or hum.MoveDirection.Magnitude > 0.01
    if pinMoving then
        AntiAim.PinnedPosition = root.Position
    else
         
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end

    local cam = Workspace.CurrentCamera
    local baseYaw = 0
    local yawMode = flag("AAYaw", "At targets")

    if yawMode == "At targets" then
        local closestTarget = nil
        local bestScore = math.huge
        local viewCenter = cam and (cam.ViewportSize * 0.5) or nil
        local camPos = cam and cam.CFrame.Position or root.Position
        local camLook = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)

        local function consider(tRoot)
            if not tRoot then return end
            local toTarget = tRoot.Position - camPos
            local dist = toTarget.Magnitude
            if dist < 1e-4 then return end
            local dirUnit = toTarget / dist
            local angle = math.acos(math.clamp(camLook:Dot(dirUnit), -1, 1))
            local score = angle
            if cam and viewCenter then
                local screen, onScreen = cam:WorldToViewportPoint(tRoot.Position)
                if onScreen and screen.Z > 0 then
                    score = (Vector2.new(screen.X, screen.Y) - viewCenter).Magnitude / math.max(viewCenter.Magnitude, 1)
                else
                    score = 2 + angle
                end
            end
            if score < bestScore then
                bestScore = score
                closestTarget = tRoot
            end
        end

        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and Entity.IsAlive(p) and Entity.IsEnemy(p) then
                consider(Entity.GetRootPart(p))
            end
        end
        if not closestTarget and #cachedNPCs > 0 then
            for _, bot in ipairs(cachedNPCs) do
                consider(findRootPart(bot))
            end
        end
        if closestTarget then
            local dir = closestTarget.Position - root.Position
            baseYaw = math.atan2(-dir.X, -dir.Z)
        else
            local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
            baseYaw = math.atan2(-look.X, -look.Z)
        end
    else
        local look = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
        baseYaw = math.atan2(-look.X, -look.Z)
    end

    local yawValue = flag("AAYawValue", "180")
    local yawOffset = 0

    if yawValue == "180" then
        local off = tonumber(flag("AAYawOffset", 0)) or 0
        yawOffset = math.rad(180 + off)
    elseif yawValue == "Spin" then
         
         
        local spinOff = tonumber(flag("AASpinOffset", 0)) or 0
        yawOffset = 0
        if spinOff ~= 0 then
            local rate = spinOff * 18  
            yawOffset = math.rad((os.clock() * rate) % 360)
        end
    elseif yawValue == "Jitter" then
         
         
         
        local j1 = tonumber(flag("AAJitOff1", 0)) or 0
        local j2 = tonumber(flag("AAJitOff2", 0)) or 0
        local ticks = math.max(1, math.floor((tonumber(flag("AAJitSpeed", 5)) or 5) + 0.5))
        aaJitterTicks = aaJitterTicks + 1
        if aaJitterTicks >= ticks then
            aaJitterTicks = 0
            aaJitterFlip = not aaJitterFlip
        end
        local chosen = aaJitterFlip and j2 or j1
        yawOffset = math.rad(chosen)
    end

    local pitchMode = flag("AAPitch", "Off")
    local staticHead = flag("AAStaticHead", false) == true
    local pitchAngle = 0
    if pitchMode == "Down" then
        pitchAngle = math.rad(-89)
    elseif pitchMode == "Up" then
        pitchAngle = math.rad(89)
    elseif pitchMode == "Zero" then
        pitchAngle = math.rad(180)
    elseif pitchMode == "Jitter" then
        pitchAngle = math.rad((os.clock() * 30 % 2 < 1) and -89 or 89)
    elseif pitchMode == "Custom" then
        pitchAngle = math.rad(math.clamp(tonumber(flag("AAPitchValue", 0)) or 0, -89, 89))
    end

    local finalYaw = baseYaw + yawOffset
     
    local pinned = AntiAim.PinnedPosition or root.Position
    root.CFrame = CFrame.new(pinned) * CFrame.Angles(0, finalYaw, 0)

    local myModel = Workspace:FindFirstChild(LocalPlayer.Name) or char
    local torso = myModel and myModel:FindFirstChild("Torso")
    local head = myModel and myModel:FindFirstChild("Head")
    local neck = (torso and torso:FindFirstChild("Neck"))
        or (head and head:FindFirstChild("Neck"))
        or (myModel and myModel:FindFirstChild("UpperTorso") and myModel.UpperTorso:FindFirstChild("Neck"))

    local pitchActive = (pitchMode ~= "Off" or staticHead)
    local ps = LocalPlayer:FindFirstChild("PlayerScripts")
    local headLook = ps and ps:FindFirstChild("HeadLook")
    if headLook and headLook:IsA("LocalScript") then
        if pitchActive then
            if AntiAim.SavedHeadLookDisabled == nil then
                AntiAim.SavedHeadLookDisabled = headLook.Disabled
            end
            headLook.Disabled = true
        elseif AntiAim.SavedHeadLookDisabled ~= nil then
            headLook.Disabled = AntiAim.SavedHeadLookDisabled
            AntiAim.SavedHeadLookDisabled = nil
        end
    end

    if neck and neck:IsA("Motor6D") then
        if AntiAim.OriginalNeck ~= neck then
            if AntiAim.OriginalNeck and AntiAim.OriginalNeck.Parent and AntiAim.OriginalNeckC0 then
                AntiAim.OriginalNeck.C0 = AntiAim.OriginalNeckC0
            end
            AntiAim.OriginalNeck = neck
            AntiAim.OriginalNeckC0 = neck.C0
        end
        local n0 = AntiAim.OriginalNeckC0
        if pitchActive then
            local baseRot = staticHead and CFrame.Angles(-math.pi * 0.5, 0, math.pi) or n0.Rotation
            local rot = CFrame.Angles(pitchAngle, 0, 0)
            neck.C0 = CFrame.new(n0.Position) * rot * baseRot
        else
            neck.C0 = n0
        end
    end

    if pitchActive then
        local now = os.clock()
        if not AntiAim.LastLookSent or (now - AntiAim.LastLookSent) >= 0.05 then
            AntiAim.LastLookSent = now
            local lookRemote = game:GetService("ReplicatedStorage"):FindFirstChild("LookRemote")
            if lookRemote and lookRemote:IsA("RemoteEvent") then
                pcall(function()
                    lookRemote:FireServer(math.round(pitchAngle * 100) / 100, 0)
                end)
            end
        end
    end
end

function AntiAim.Start()
    if AntiAim.Started then return end
    AntiAim.Started = true
    pcall(function() RunService:UnbindFromRenderStep("GS_AntiAim") end)
    RunService:BindToRenderStep("GS_AntiAim", Enum.RenderPriority.Last.Value, AntiAim.Update)
    if Library then
        Library.UnloadHooks = Library.UnloadHooks or {}
        table.insert(Library.UnloadHooks, AntiAim.Shutdown)
    end
end

function AntiAim.Shutdown()
    pcall(function() RunService:UnbindFromRenderStep("GS_AntiAim") end)
    TaskManager.RemoveConnection("AntiAimApply")
    if AntiAim.OriginalHumanoid and AntiAim.OriginalHumanoid.Parent then
        AntiAim.OriginalHumanoid.AutoRotate = AntiAim.OriginalAutoRotate
    end
    AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = nil, nil
    AntiAim.Started = false
    aaJitterTicks = 0
    aaJitterFlip = false
    AntiAim.PinnedPosition = nil
    AntiAim.PinnedCharacter = nil
end

-- Стартуем модули бронебойно: nil или ошибка одного не должны ронять весь чит.
local function safeStart(name, module)
    if module and module.Start then
        local ok, err = pcall(module.Start)
        if not ok then
            warn("[gamesense] " .. name .. " start failed: " .. tostring(err))
        end
    else
        warn("[gamesense] module not loaded: " .. name)
    end
end
safeStart("RageBot", RageBot)
safeStart("RecoilKiller", RecoilKiller)
safeStart("NoSpread", NoSpread)
safeStart("AirShot", AirShot)
safeStart("RapidFire", RapidFire)
safeStart("AntiAim", AntiAim)

