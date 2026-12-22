-- Убирает покачивание камеры от оружия (sway) и ходьбы (bob).
--
-- Реализация не привязана к конкретным именам функций: ищем модули игры
-- (ReplicatedStorage.Blaster.Scripts.* и PlayerModule.CameraModule) и, если в
-- них есть функции с "sway"/"bob" в названии, оборачиваем их. Обёртка вызывает
-- оригинал как обычно (значит все возвращаемые значения остаются валидными и
-- ничего не отваливается), но сразу возвращает камеру в то положение, которое
-- было до вызова - покачивания просто не видно.
local Viewmodel = {}
do
    local Patched = setmetatable({}, {__mode = "k"})
    local scanTimer = 0
    local warned = false

    local function wanted(name)
        local lower = string.lower(name)
        if flag("VisRemoveSway", false) == true and lower:find("sway", 1, true) then
            return true
        end
        if flag("VisRemoveBob", false) == true and lower:find("bob", 1, true) then
            return true
        end
        return false
    end

    local function moduleNameLooksRelevant(name)
        local lower = string.lower(name)
        for _, word in ipairs({"camera", "recoil", "sway", "bob", "view", "weapon", "gun", "blaster"}) do
            if lower:find(word, 1, true) then return true end
        end
        return false
    end

    local function collectModules()
        local list, seen = {}, {}
        local function consider(instance)
            if not (instance and instance:IsA("ModuleScript") and instance.Parent) then return end
            if seen[instance] or not moduleNameLooksRelevant(instance.Name) then return end
            seen[instance] = true
            local ok, mod = pcall(require, instance)
            if ok and type(mod) == "table" then
                list[#list + 1] = mod
            end
        end
        local replicated = game:GetService("ReplicatedStorage")
        local blaster = replicated and replicated:FindFirstChild("Blaster")
        local scripts = blaster and blaster:FindFirstChild("Scripts")
        if scripts then
            for _, child in ipairs(scripts:GetChildren()) do consider(child) end
        end
        local playerScripts = LocalPlayer:FindFirstChild("PlayerScripts")
        local playerModule = playerScripts and playerScripts:FindFirstChild("PlayerModule")
        local cameraModule = playerModule and playerModule:FindFirstChild("CameraModule")
        if cameraModule then consider(cameraModule) end
        return list
    end

    local function patchModule(mod)
        local patched = Patched[mod]
        if not patched then
            patched = {}
            Patched[mod] = patched
        end
        local found = false
        for name, value in pairs(mod) do
            if type(name) == "string" and type(value) == "function" and wanted(name) and patched[name] == nil then
                patched[name] = value
                local original = value
                mod[name] = function(...)
                    local camera = Workspace.CurrentCamera
                    local before = camera and camera.CFrame
                    local results = table.pack(pcall(original, ...))
                    if before and camera then
                        pcall(function() camera.CFrame = before end)
                    end
                    if results[1] then
                        return table.unpack(results, 2, results.n)
                    end
                    return nil
                end
                found = true
            end
        end
        return found
    end

    function Viewmodel.Restore()
        for mod, patched in pairs(Patched) do
            for name, original in pairs(patched) do
                pcall(function() mod[name] = original end)
            end
        end
        table.clear(Patched)
    end

    function Viewmodel.Update(deltaTime)
        local sway = flag("VisRemoveSway", false) == true
        local bob = flag("VisRemoveBob", false) == true
        if not sway and not bob then
            if next(Patched) then Viewmodel.Restore() end
            return
        end
        scanTimer -= deltaTime or (1 / 60)
        if scanTimer > 0 then return end
        scanTimer = 1
        local found = false
        for _, mod in ipairs(collectModules()) do
            if patchModule(mod) then found = true end
        end
        if not found and not warned then
            warned = true
            warn("[gamesense] sway/bob: подходящих функций не найдено (поведение игры не тронуто)")
        end
    end

    function Viewmodel.Status()
        local list = {}
        for mod, patched in pairs(Patched) do
            for name in pairs(patched) do
                list[#list + 1] = name
            end
        end
        return list
    end

    function Viewmodel.Shutdown()
        TaskManager.RemoveConnection("ViewmodelApply")
        Viewmodel.Restore()
        scanTimer, warned = 0, false
    end

    function Viewmodel.Start()
        if Viewmodel.Started then return end
        Viewmodel.Started = true
        TaskManager.AddConnection("ViewmodelApply", RunService.Heartbeat, Viewmodel.Update)
        if Library then
            Library.UnloadHooks = Library.UnloadHooks or {}
            table.insert(Library.UnloadHooks, Viewmodel.Shutdown)
        end
    end
end

Viewmodel.Start()
