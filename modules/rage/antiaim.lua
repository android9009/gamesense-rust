-- Анти-аим.
--   * Yaw крутит САМО ТЕЛО (root.CFrame) - как и положено yaw.
--   * Pitch крутит только голову (Neck.C0) тем же способом, что PlayerScripts.HeadLook.
--   * На момент выстрела анти-аим снимается (AntiAim.Suspend/Resume из хука shoot),
--     поэтому попадания считаются ровно как без анти-аима, а не "под себя".
--
-- Позицию root НЕ пиним и скорость НЕ обнуляем: раньше тело каждый кадр
-- телепортировалось в застывшую точку, из-за этого сервер видел нас не там, где
-- мы есть, и выстрелы уходили в никуда.

function AntiAim.GetHeadLook()
    local ps = LocalPlayer:FindFirstChild("PlayerScripts")
    local headLook = ps and ps:FindFirstChild("HeadLook")
    if headLook and headLook:IsA("LocalScript") then
        return headLook
    end
    return nil
end

-- LookRemote лежит в ReplicatedStorage, но на всякий случай ищем рекурсивно:
-- без него другие игроки не увидят поворот головы.
function AntiAim.GetLookRemote()
    if AntiAim.LookRemote and AntiAim.LookRemote.Parent then
        return AntiAim.LookRemote
    end
    local replicated = game:GetService("ReplicatedStorage")
    local remote = replicated:FindFirstChild("LookRemote")
    if not (remote and remote:IsA("RemoteEvent")) then
        remote = replicated:FindFirstChild("LookRemote", true)
    end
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

function AntiAim.CameraYaw()
    local cam = Workspace.CurrentCamera
    if cam then
        local look = cam.CFrame.LookVector
        return math.atan2(-look.X, -look.Z)
    end
    return 0
end

-- Нейтральная ось R6 для головы (та же, что даёт HeadLook без поворота).
function AntiAim.HeadBase()
    return CFrame.Angles(-math.pi * 0.5, 0, math.pi)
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

-- «Незаметное» снятие анти-аима на время выстрела:
--   1) Suspend и Resume вызываются внутри ОДНОГО вызова shoot, то есть в одном
--      кадре - ни репликация, ни рендер не успевают увидеть "честное" тело.
--   2) Resume сразу возвращает анти-аимный разворот (по сохранённому yaw), а не
--      ждёт следующего кадра, поэтому подёргивания тела не видно даже локально.
--   3) Позиция берётся живая (root.Position), поэтому физика/движение не ломаются.
function AntiAim.Suspend()
    AntiAim.SuspendDepth = (AntiAim.SuspendDepth or 0) + 1
    if AntiAim.SuspendDepth > 1 then return end
    local char = LocalPlayer.Character
    local root = char and findRootPart(char)
    if not root then return end
    AntiAim.Suspended = true
    AntiAim.SuspendAt = os.clock()
    local honestYaw = AntiAim.CameraYaw()
    pcall(function()
        root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, honestYaw, 0)
    end)
end

function AntiAim.Resume()
    AntiAim.SuspendDepth = math.max(0, (AntiAim.SuspendDepth or 1) - 1)
    if AntiAim.SuspendDepth > 0 then return end
    AntiAim.Suspended = false
    local char = LocalPlayer.Character
    local root = char and findRootPart(char)
    local yaw = AntiAim.LastBodyYaw
    if not (root and yaw) then return end
    -- Возвращаем анти-аимный разворот в том же кадре.
    pcall(function()
        root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
    end)
end

-- Второй (независимый от filtergc) способ поймать момент выстрела: оборачиваем
-- __namecall и на FireServer "стрелковых" ремоутов снимаем анти-аим ровно на
-- время отправки пакета. Это тот же кадр, поэтому снаружи ничего не видно.
function AntiAim.IsShotRemote(remote)
    if not remote then return false end
    local ok, name = pcall(function() return remote.Name end)
    if not ok or type(name) ~= "string" then return false end
    local lower = string.lower(name)
    for _, word in ipairs({"shoot", "fire", "shot", "hit", "bullet", "damage"}) do
        if lower:find(word, 1, true) then return true end
    end
    return false
end

function AntiAim.InstallShotHook()
    if AntiAim.ShotHookInstalled then return true end
    if type(getrawmetatable) ~= "function" or type(setreadonly) ~= "function" then return false end
    local ok = pcall(function()
        local mt = getrawmetatable(game)
        if type(mt) ~= "table" then error("no metatable") end
        local original = mt.__namecall
        if type(original) ~= "function" then error("no __namecall") end
        AntiAim.OldNamecall = original
        local wrapper = function(self, ...)
            if getnamecallmethod and getnamecallmethod() == "FireServer" and AntiAim.IsShotRemote(self) then
                AntiAim.Suspend()
                local results = table.pack(pcall(original, self, ...))
                AntiAim.Resume()
                if not results[1] then return nil end
                return table.unpack(results, 2, results.n)
            end
            return original(self, ...)
        end
        if type(newcclosure) == "function" then wrapper = newcclosure(wrapper) end
        setreadonly(mt, false)
        mt.__namecall = wrapper
        setreadonly(mt, true)
        AntiAim.ShotHookInstalled = true
    end)
    return ok and AntiAim.ShotHookInstalled == true
end

function AntiAim.RemoveShotHook()
    if not AntiAim.ShotHookInstalled or not AntiAim.OldNamecall then return end
    pcall(function()
        local mt = getrawmetatable(game)
        setreadonly(mt, false)
        mt.__namecall = AntiAim.OldNamecall
        setreadonly(mt, true)
    end)
    AntiAim.OldNamecall = nil
    AntiAim.ShotHookInstalled = false
end

function AntiAim.SyncHeadLook(pitchAngle)
    local headLook = AntiAim.GetHeadLook()
    if headLook then
        if AntiAim.SavedHeadLookDisabled == nil then
            AntiAim.SavedHeadLookDisabled = headLook.Disabled
        end
        if not headLook.Disabled then
            headLook.Disabled = true
        end
    end
    -- Репликация поворота головы: без этих пакетов другие игроки голову не видят,
    -- а сама игра сбрасывает "look" если апдейтов нет. Поэтому шлём постоянно.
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
            -- Тело уже повёрнуто анти-аимом, поэтому голова относительно тела
            -- смотрит прямо (yaw = 0), а на сервер уходит только pitch.
            pcall(function()
                remote:FireServer(math.round(pitchAngle * 100) / 100, 0)
            end)
        end
    end
end

function AntiAim.Update()
    local enabled = flag("AAEnabled", false) == true
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = findRootPart(char)

    -- Suspend ставится только на время вызова shoot; если что-то пошло не так
    -- и Resume не вызвался - через 0.2с снимаем его сами, чтобы анти-аим не залипал.
    if AntiAim.Suspended then
        if AntiAim.SuspendAt and (os.clock() - AntiAim.SuspendAt) < 0.2 then return end
        AntiAim.Suspended = false
        AntiAim.SuspendDepth = 0
    end

    if not enabled or not hum or hum.Health <= 0 or not root then
        AntiAim.ResetHead()
        if AntiAim.OriginalHumanoid and AntiAim.OriginalHumanoid.Parent then
            AntiAim.OriginalHumanoid.AutoRotate = AntiAim.OriginalAutoRotate
        end
        AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = nil, nil
        AntiAim.PinnedCharacter = nil
        return
    end

    if AntiAim.OriginalHumanoid and AntiAim.OriginalHumanoid ~= hum then
        if AntiAim.OriginalHumanoid.Parent then
            AntiAim.OriginalHumanoid.AutoRotate = AntiAim.OriginalAutoRotate
        end
        AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = nil, nil
    end
    if not AntiAim.OriginalHumanoid then
        AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = hum, hum.AutoRotate
    end
    if hum.AutoRotate then
        hum.AutoRotate = false
    end
    AntiAim.PinnedCharacter = char

    -- База для yaw: направление на цель ("At targets") или туда же, куда смотрит
    -- камера ("Local view").
    local baseYaw = AntiAim.CameraYaw()
    if flag("AAYaw", "At targets") == "At targets" then
        local cam = Workspace.CurrentCamera
        local camPos = cam and cam.CFrame.Position or root.Position
        local camLook = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
        local viewCenter = cam and (cam.ViewportSize * 0.5) or nil
        local bestScore, bestRoot = math.huge, nil
        local function consider(model)
            local tRoot = model and findRootPart(model)
            if not tRoot then return end
            local toTarget = tRoot.Position - camPos
            local dist = toTarget.Magnitude
            if dist < 1e-4 then return end
            local angle = math.acos(math.clamp(camLook:Dot(toTarget / dist), -1, 1))
            local score = angle
            if cam and viewCenter then
                local screen, onScreen = cam:WorldToViewportPoint(tRoot.Position)
                score = (onScreen and screen.Z > 0) and (Vector2.new(screen.X, screen.Y) - viewCenter).Magnitude / math.max(viewCenter.Magnitude, 1) or (2 + angle)
            end
            if score < bestScore then
                bestScore, bestRoot = score, tRoot
            end
        end
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and Entity.IsAlive(player) and Entity.IsEnemy(player) then
                consider(player.Character)
            end
        end
        if not bestRoot and #cachedNPCs > 0 then
            for _, bot in ipairs(cachedNPCs) do consider(bot) end
        end
        if bestRoot then
            local dir = bestRoot.Position - root.Position
            baseYaw = math.atan2(-dir.X, -dir.Z)
        end
    end

    local yawAngle = AntiAim.ComputeYaw()
    local pitchAngle = AntiAim.ComputePitch()

    -- Хук shoot недоступен (нет filtergc/hookfunction) - тогда на время
    -- стрельбы тело тоже оставляем в честном развороте, иначе будут промахи.
    local firingNow = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        or flag("AimbotAutoFire", false) == true
    local hookHandlesShots = (RageBot and RageBot.GameShootHooked) or AntiAim.ShotHookInstalled

    -- Yaw -> тело. Позиция живая (root.Position), ничего не пиним.
    if math.abs(yawAngle) > 1e-4 then
        AntiAim.LastBodyYaw = baseYaw + yawAngle
        if not (firingNow and not hookHandlesShots) then
            pcall(function()
                root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, AntiAim.LastBodyYaw, 0)
            end)
        end
    end

    -- Pitch -> только голова.
    if math.abs(pitchAngle) > 1e-4 then
        local myModel = Workspace:FindFirstChild(LocalPlayer.Name) or char
        local head = myModel and myModel:FindFirstChild("Head")
        local torso = myModel and myModel:FindFirstChild("Torso")
        local neck = (torso and torso:FindFirstChild("Neck"))
            or (head and head:FindFirstChild("Neck"))
            or (myModel and myModel:FindFirstChild("UpperTorso") and myModel.UpperTorso:FindFirstChild("Neck"))
        if neck and neck:IsA("Motor6D") then
            if AntiAim.OriginalNeck ~= neck then
                if AntiAim.OriginalNeck and AntiAim.OriginalNeck.Parent and AntiAim.OriginalNeckC0 then
                    AntiAim.OriginalNeck.C0 = AntiAim.OriginalNeckC0
                end
                AntiAim.OriginalNeck = neck
                AntiAim.OriginalNeckC0 = neck.C0
            end
            local n0 = AntiAim.OriginalNeckC0
            -- Формула как в PlayerScripts.HeadLook:
            --   CFrame.new(n0.Position) * (Angles(0, yaw, 0) * Angles(pitch, 0, 0)) * n0.Rotation
            local rot = CFrame.Angles(0, 0, 0) * CFrame.Angles(pitchAngle, 0, 0)
            neck.C0 = CFrame.new(n0.Position) * rot * AntiAim.HeadBase()
        end
    elseif AntiAim.OriginalNeck then
        if AntiAim.OriginalNeck.Parent and AntiAim.OriginalNeckC0 then
            AntiAim.OriginalNeck.C0 = AntiAim.OriginalNeckC0
        end
        AntiAim.OriginalNeck, AntiAim.OriginalNeckC0 = nil, nil
    end

    AntiAim.SyncHeadLook(pitchAngle)
end

function AntiAim.Start()
    if AntiAim.Started then return end
    AntiAim.Started = true
    pcall(function() RunService:UnbindFromRenderStep("GS_AntiAim") end)
    RunService:BindToRenderStep("GS_AntiAim", Enum.RenderPriority.Last.Value, AntiAim.Update)
    AntiAim.InstallShotHook()
    if Library then
        Library.UnloadHooks = Library.UnloadHooks or {}
        table.insert(Library.UnloadHooks, AntiAim.Shutdown)
    end
end

function AntiAim.Shutdown()
    pcall(function() RunService:UnbindFromRenderStep("GS_AntiAim") end)
    TaskManager.RemoveConnection("AntiAimApply")
    AntiAim.RemoveShotHook()
    AntiAim.ResetHead()
    if AntiAim.OriginalHumanoid and AntiAim.OriginalHumanoid.Parent then
        AntiAim.OriginalHumanoid.AutoRotate = AntiAim.OriginalAutoRotate
    end
    AntiAim.OriginalHumanoid, AntiAim.OriginalAutoRotate = nil, nil
    AntiAim.Started = false
    AntiAim.Suspended = false
    AntiAim.SuspendDepth = 0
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
