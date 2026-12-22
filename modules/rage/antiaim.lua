-- Анти-аим живёт ТОЛЬКО на голове (Neck.C0) и в репликации через
-- ReplicatedStorage.LookRemote. Раньше AntiAim каждый кадр переписывал
-- root.CFrame (поворот на 180 градусов), обнулял скорость и выключал
-- AutoRotate - персонаж физически смотрел назад, и сервер не засчитывал наши
-- попадания (пуля летела "под себя"). Теперь тело не трогаем вообще, поэтому
-- стрельба работает ровно так же, как с выключенным анти-аимом.
function AntiAim.GetHeadLook()
    local ps = LocalPlayer:FindFirstChild("PlayerScripts")
    local headLook = ps and ps:FindFirstChild("HeadLook")
    if headLook and headLook:IsA("LocalScript") then
        return headLook
    end
    return nil
end

function AntiAim.GetLookRemote()
    if AntiAim.LookRemote and AntiAim.LookRemote.Parent then
        return AntiAim.LookRemote
    end
    local remote = game:GetService("ReplicatedStorage"):FindFirstChild("LookRemote")
    if remote and remote:IsA("RemoteEvent") then
        AntiAim.LookRemote = remote
        return remote
    end
    return nil
end

function AntiAim.ComputeYaw()
    local yawValue = flag("AAYawValue", "180")
    if yawValue == "180" then
        local off = tonumber(flag("AAYawOffset", 0)) or 0
        return math.rad(180 + off)
    elseif yawValue == "Spin" then
        local spinOff = tonumber(flag("AASpinOffset", 0)) or 0
        if spinOff == 0 then return 0 end
        return math.rad((os.clock() * spinOff * 18) % 360)
    elseif yawValue == "Jitter" then
        local j1 = tonumber(flag("AAJitOff1", 0)) or 0
        local j2 = tonumber(flag("AAJitOff2", 0)) or 0
        local ticks = math.max(1, math.floor((tonumber(flag("AAJitSpeed", 5)) or 5) + 0.5))
        aaJitterTicks = aaJitterTicks + 1
        if aaJitterTicks >= ticks then
            aaJitterTicks = 0
            aaJitterFlip = not aaJitterFlip
        end
        return math.rad(aaJitterFlip and j2 or j1)
    end
    return 0
end

function AntiAim.ComputePitch()
    local pitchMode = flag("AAPitch", "Off")
    if pitchMode == "Down" then return math.rad(-89) end
    if pitchMode == "Up" then return math.rad(89) end
    if pitchMode == "Zero" then return math.rad(180) end
    if pitchMode == "Jitter" then return math.rad((os.clock() * 30 % 2 < 1) and -89 or 89) end
    if pitchMode == "Custom" then
        return math.rad(math.clamp(tonumber(flag("AAPitchValue", 0)) or 0, -89, 89))
    end
    return 0
end

function AntiAim.ResetHead()
    if AntiAim.OriginalNeck and AntiAim.OriginalNeck.Parent and AntiAim.OriginalNeckC0 then
        AntiAim.OriginalNeck.C0 = AntiAim.OriginalNeckC0
    end
    AntiAim.OriginalNeck, AntiAim.OriginalNeckC0 = nil, nil
    local headLook = AntiAim.GetHeadLook()
    if AntiAim.SavedHeadLookDisabled ~= nil and headLook then
        headLook.Disabled = AntiAim.SavedHeadLookDisabled
    end
    AntiAim.SavedHeadLookDisabled = nil
    if AntiAim.LastLookSent then
        AntiAim.LastLookSent = nil
        local remote = AntiAim.GetLookRemote()
        if remote then
            pcall(function() remote:FireServer(0, 0) end)
        end
    end
end

function AntiAim.Update()
    local enabled = flag("AAEnabled", false) == true
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not enabled or not hum or hum.Health <= 0 then
        AntiAim.ResetHead()
        return
    end

    local yawAngle = AntiAim.ComputeYaw()
    local pitchAngle = AntiAim.ComputePitch()
    local aaActive = math.abs(yawAngle) > 1e-4 or math.abs(pitchAngle) > 1e-4
    if not aaActive then
        AntiAim.ResetHead()
        return
    end

    local myModel = Workspace:FindFirstChild(LocalPlayer.Name) or char
    local head = myModel and myModel:FindFirstChild("Head")
    local torso = myModel and myModel:FindFirstChild("Torso")
    local neck = (torso and torso:FindFirstChild("Neck"))
        or (head and head:FindFirstChild("Neck"))
        or (myModel and myModel:FindFirstChild("UpperTorso") and myModel.UpperTorso:FindFirstChild("Neck"))
    if not (neck and neck:IsA("Motor6D")) then
        return
    end

    -- PlayerScripts.HeadLook каждый кадр перезаписывает Neck.C0 и шлёт свои
    -- углы в LookRemote - отключаем его, пока активен анти-аим.
    local headLook = AntiAim.GetHeadLook()
    if headLook then
        if AntiAim.SavedHeadLookDisabled == nil then
            AntiAim.SavedHeadLookDisabled = headLook.Disabled
        end
        if not headLook.Disabled then
            headLook.Disabled = true
        end
    end

    if AntiAim.OriginalNeck ~= neck then
        if AntiAim.OriginalNeck and AntiAim.OriginalNeck.Parent and AntiAim.OriginalNeckC0 then
            AntiAim.OriginalNeck.C0 = AntiAim.OriginalNeckC0
        end
        AntiAim.OriginalNeck = neck
        AntiAim.OriginalNeckC0 = neck.C0
    end
    local n0 = AntiAim.OriginalNeckC0
    -- Формула ровно как в PlayerScripts.HeadLook:
    --   CFrame.new(n0.Position) * (Angles(0, yaw, 0) * Angles(pitch, 0, 0)) * n0.Rotation
    -- Только вместо n0.Rotation берём нейтральную ось R6, иначе голова уезжает вбок.
    local baseRot = CFrame.Angles(-math.pi * 0.5, 0, math.pi)
    local rot = CFrame.Angles(0, yawAngle, 0) * CFrame.Angles(pitchAngle, 0, 0)
    neck.C0 = CFrame.new(n0.Position) * rot * baseRot

    -- Репликация: остальные игроки (и сервер) видят тот же поворот головы.
    -- Если в игре из-за этого не засчитываются попадания - тогл "Replicate head"
    -- выключается, и анти-аим остаётся только на нашем клиенте.
    if flag("AAReplicateHead", true) ~= true then
        if AntiAim.LastLookSent then
            AntiAim.LastLookSent = nil
            local remote = AntiAim.GetLookRemote()
            if remote then pcall(function() remote:FireServer(0, 0) end) end
        end
        return
    end
    local now = os.clock()
    if not AntiAim.LastLookSent or (now - AntiAim.LastLookSent) >= 0.05 then
        AntiAim.LastLookSent = now
        local remote = AntiAim.GetLookRemote()
        if remote then
            pcall(function()
                remote:FireServer(math.round(pitchAngle * 100) / 100, math.round(yawAngle * 100) / 100)
            end)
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
    AntiAim.ResetHead()
    if AntiAim.OriginalHumanoid and AntiAim.OriginalHumanoid.Parent then
        AntiAim.OriginalHumanoid.AutoRotate = AntiAim.OriginalAutoRotate
    end
    AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = nil, nil
    AntiAim.Started = false
    aaJitterTicks = 0
    aaJitterFlip = false
    AntiAim.LookRemote = nil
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

