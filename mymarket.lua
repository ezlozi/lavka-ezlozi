script_name('MyMarket')
script_author('itsez')
script_version('1.0')

local BUILD = 1 -- увеличивайте при каждом релизе (и в update.json тоже)
local UPDATE_URL = 'https://raw.githubusercontent.com/ВАШ_НИК/РЕПО/main/update.json'
local CHECK_INTERVAL = 3 * 60 * 60 * 1000 -- проверка раз в 3 часа

local imgui = require 'mimgui'
local encoding = require 'encoding'
local effil = require 'effil'
local cjson = require 'cjson'
encoding.default = 'CP1251'
local u8 = encoding.UTF8

------------------------------------------------------------
-- Утилиты
------------------------------------------------------------
local function chat(text)
    sampAddChatMessage('{00FF88}[MyMarket]{FFFFFF} ' .. text, -1)
end

-- HTTP GET в отдельном потоке, чтобы игра не зависала
local function httpGet(url, callback)
    local thread = effil.thread(function(url)
        local requests = require 'requests'
        local ok, response = pcall(requests.get, url)
        if ok and response.status_code == 200 then
            return response.text
        end
        return nil
    end)(url)

    lua_thread.create(function()
        while true do
            local status = thread:status()
            if status == 'completed' then
                callback(thread:get())
                return
            elseif status == 'failed' or status == 'canceled' then
                callback(nil)
                return
            end
            wait(100)
        end
    end)
end

------------------------------------------------------------
-- Авто-обновление
------------------------------------------------------------

local pendingUpdate = nil

local function checkUpdate(silent)
    httpGet(UPDATE_URL, function(body)
        if not body then
            if not silent then chat('Не удалось проверить обновления.') end
            return
        end
        local ok, data = pcall(cjson.decode, body)
        if not ok or type(data) ~= 'table' or not data.build then
            if not silent then chat('Файл обновления повреждён.') end
            return
        end

        if tonumber(data.build) > BUILD then
            pendingUpdate = data
            chat('Доступна новая версия: {FFD700}' .. tostring(data.version)
                .. '{FFFFFF} (у вас ' .. thisScript().version .. ')')
            if data.changelog then
                chat('Что нового: ' .. u8:decode(data.changelog))
            end
            chat('Введите {FFD700}/mmupdate{FFFFFF}, чтобы установить.')
        elseif not silent then
            chat('У вас последняя версия.')
        end
    end)
end

local function installUpdate()
    if not pendingUpdate then
        return chat('Обновлений нет. Проверить: {FFD700}/mmcheck')
    end
    chat('Скачиваю обновление...')
    httpGet(pendingUpdate.url, function(code)
        if not code or #code < 100 then
            return chat('Не удалось скачать обновление.')
        end
        local f = io.open(thisScript().path, 'wb')
        if not f then return chat('Не удалось записать файл скрипта.') end
        f:write(code)
        f:close()
        chat('Обновление установлено, перезагружаю скрипт...')
        thisScript():reload()
    end)
end

------------------------------------------------------------
-- Интерфейс
------------------------------------------------------------
local show = imgui.new.bool(false)
local search = imgui.new.char[64]()
local page = 'market'

local lavki = {
    { id = 1, owner = 'Незнакомец' },
    { id = 2, owner = 'Незнакомец' },
    { id = 4, owner = 'Незнакомец' },
}

imgui.OnFrame(function() return show[0] end, function()
    imgui.SetNextWindowSize(imgui.ImVec2(900, 600), imgui.Cond.FirstUseEver)
    imgui.Begin('MYMARKET v' .. thisScript().version, show)

    imgui.BeginChild('menu', imgui.ImVec2(180, 0), true)
    if imgui.Button(u8'Маркет-Плейс', imgui.ImVec2(-1, 30)) then page = 'market' end
    if imgui.Button(u8'Настройки', imgui.ImVec2(-1, 30)) then page = 'settings' end
    imgui.EndChild()

    imgui.SameLine()

    imgui.BeginChild('content', imgui.ImVec2(0, 0), true)
    if page == 'market' then
        imgui.InputTextWithHint('##search', u8'Поиск предметов', search, 64)
        for _, l in ipairs(lavki) do
            imgui.BeginChild('lavka' .. l.id, imgui.ImVec2(0, 110), true)
            imgui.Text(u8('Лавка номер: ' .. l.id))
            imgui.Text(u8('Владелец лавки: ' .. l.owner))
            if imgui.Button(u8'Просмотреть лавку игрока.##' .. l.id) then
                -- TODO: запрос данных лавки с сервера
            end
            imgui.EndChild()
        end
    elseif page == 'settings' then
        imgui.Text(u8('Версия: ' .. thisScript().version .. ' (build ' .. BUILD .. ')'))
        if imgui.Button(u8'Проверить обновления') then checkUpdate(false) end
        if pendingUpdate and imgui.Button(u8'Установить обновление') then installUpdate() end
    end
    imgui.EndChild()

    imgui.End()
end)

------------------------------------------------------------
-- main
------------------------------------------------------------
function main()
    while not isSampAvailable() do wait(0) end

    sampRegisterChatCommand('mm', function() show[0] = not show[0] end)
    sampRegisterChatCommand('mmcheck', function() checkUpdate(false) end)
    sampRegisterChatCommand('mmupdate', installUpdate)

    chat('Загружен. Меню: {FFD700}/mm')
    wait(3000)
    checkUpdate(true)

    while true do
        wait(CHECK_INTERVAL)
        checkUpdate(true)
    end
end
