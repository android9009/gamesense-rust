 
local BASE = "https://raw.githubusercontent.com/android9009/gamesense-rust/arena/1d125a41-gamesense-rust/"
assert(type(loadstring) == "function", "Gamesense requires loadstring support")

local function httpGet(url)
    local ok, body = pcall(function() return game:HttpGet(url, true) end)
    if ok and type(body) == "string" and body ~= ""
        and not body:match("^%s*404:") and not body:match("^%s*<") then
        return true, body
    end
    return false, ok and ("empty/invalid response: " .. tostring(body):sub(1, 160)) or tostring(body)
end

local function sleep(seconds)
    if task and task.wait then
        task.wait(seconds)
    elseif wait then
        wait(seconds)
    end
end

-- required = true -> ошибка (для UI), иначе просто nil и предупреждение.
-- Плюс обход кэша GitHub raw: первая попытка по чистому URL, дальше с ?nocache=,
-- иначе после удаления/переименования модуля CDN ещё какое-то время отдаёт
-- старый loader.lua и модуль, которого уже нет в репозитории, падает с 404.
local function fetch(path, required)
    local lastError = "unknown error"
    for attempt = 1, 6 do
        local url = BASE .. path
        if attempt > 1 then
            url = url .. "?nocache=" .. tostring(os.time()) .. "_" .. tostring(attempt)
        end
        local ok, body = httpGet(url)
        if ok then
            return body
        end
        lastError = body
        if attempt < 6 then
            sleep(0.6 * attempt)
        end
    end
    if required then
        error("[Gamesense] Download failed after 6 attempts: " .. path .. "\n" .. lastError, 0)
    end
    warn("[Gamesense] module skipped (download failed): " .. path .. " -> " .. tostring(lastError))
    return nil
end

 
local manifest = {
    ui = "gamesense.lua",
    sources = {
        "modules/core/core.lua",
        "modules/visual/chams.lua",
        "modules/visual/visuals.lua",

        "modules/rage/rage.lua",
        "modules/rage/backtrack.lua",
        "modules/visual/esp.lua",
        "modules/visual/viewmodel.lua",
        "modules/misc/players.lua",
        "modules/misc/movement.lua",
        "modules/misc/misc.lua",
        "modules/legit/legit.lua",
        "modules/core/exports.lua",
    },
}
local uiSource = fetch(manifest.ui, true)
local chunks = {"local __GS_UI = ...\n"}
local sourceMap, currentLine = {}, 2
for _, path in ipairs(manifest.sources) do
    local source = fetch(path, false)
    if not source then
        -- Модуль не скачался (404/сеть) - пропускаем, чит всё равно грузится.
        source = "\n-- MISSING MODULE: " .. path .. "\n"
    end
    local chunk = "\n-- SOURCE: " .. path .. "\n" .. source .. "\n"
    local _, newlines = chunk:gsub("\n", "")
    sourceMap[#sourceMap + 1] = {Path = path, First = currentLine + 2, Last = currentLine + newlines - 1}
    currentLine += newlines
    chunks[#chunks + 1] = chunk
end
local function describeError(err)
    local text = tostring(err)
    local line = tonumber(text:match("gamesense%-runtime:(%d+)"))
        or tonumber(text:match('gamesense%-runtime"%]:(%d+)'))
    if line then
        for _, source in ipairs(sourceMap) do
            if line >= source.First and line <= source.Last then
                return text .. "\nSource: " .. source.Path .. ":" .. (line - source.First + 1)
            end
        end
    end
    return text
end
 
local uiChunk, uiError = loadstring(uiSource, "@gamesense-ui")
assert(uiChunk, "[Gamesense] UI compilation failed: " .. tostring(uiError))
local runtimeChunk, runtimeError = loadstring(table.concat(chunks), "@gamesense-runtime")
assert(runtimeChunk, "[Gamesense] Runtime compilation failed: " .. describeError(runtimeError))

local Library
local ok, result = xpcall(function()
    Library = uiChunk()
    if not Library and getgenv then Library = getgenv().Library end
    assert(Library, "[Gamesense] UI did not return Library")
    return runtimeChunk(Library)
end, function(err)
    return debug.traceback(describeError(err), 2)
end)
if not ok then
    if Library and Library.Unload then pcall(function() Library:Unload() end) end
    error("[Gamesense] Startup failed:\n" .. tostring(result), 0)
end
if getgenv then
    getgenv().GamesenseRuntime = result
    table.insert(Library.UnloadHooks, function()
        if getgenv().GamesenseRuntime == result then getgenv().GamesenseRuntime = nil end
    end)
end
return result
