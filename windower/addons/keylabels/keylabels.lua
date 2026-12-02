_addon.name = 'keylabels'
_addon.author = 'Cheeseplate'
_addon.version = '3.0'
_addon.commands = {'keylabels', 'kl'}

-- Describes the in-game macro set while Ctrl or Alt is held. Those keys run the book.
-- Ctrl/Alt+Shift+number switches sets; Ctrl/Alt+Up/Down cycles them.
-- GearSwap still feeds F-key labels: `kl clear`, `kl set <mod> <button> <label>`, `kl title`.
-- LT/RT on the pad also show the current set (overlay only; no macro injection).

local config = require('config')
local texts = require('texts')
local socket = require('socket')

-- Mid-left, below Timers (recast/buffs/custom at y≈70). Keep clear of that top row.
local defaults = {
    pos = {x = 20, y = 400},
    positions = {
        heading = {x = 20, y = 400},
        actions = {x = 20, y = 428},
        descriptions = {x = 185, y = 428},
    },
    locked = true,
    layout_version = 0,
    macro_book = 1,
    macro_set = 1,
    bg = {alpha = 200, red = 0, green = 0, blue = 0, visible = true},
}
local settings = config.load(defaults)

-- Migrate the old grouped position once, with extra heading clearance.
if settings.layout_version < 2 then
    settings.positions.heading.x = settings.pos.x
    settings.positions.heading.y = settings.pos.y
    settings.positions.actions.x = settings.pos.x
    settings.positions.actions.y = settings.pos.y + 28
    settings.positions.descriptions.x = settings.pos.x + 165
    settings.positions.descriptions.y = settings.pos.y + 28
    settings.layout_version = 2
    settings.locked = true
    config.save(settings)
end

local function visual_settings(pos, size, red, green, blue, bold)
    local bg = settings.bg or {}
    return {
        pos = {x = pos.x, y = pos.y},
        text = {
            font = 'Consolas',
            size = size,
            red = red,
            green = green,
            blue = blue,
            stroke = {width = 1, alpha = 255, red = 0, green = 0, blue = 0},
        },
        bg = {
            alpha = bg.alpha or 200,
            red = bg.red or 0,
            green = bg.green or 0,
            blue = bg.blue or 0,
        },
        padding = 4,
        flags = {draggable = false, bold = bold},
    }
end

-- These must use independent tables; sharing one makes position/color updates collide.
local heading_box
local left_box
local description_box
local dragged_overlay = false
local panels = {}
local shown = false

local function destroy_box(box)
    if box and box.destroy then box:destroy() end
end

local function apply_positions()
    for name, box in pairs(panels) do
        local pos = settings.positions[name]
        box:pos(pos.x, pos.y)
    end
end

local function apply_lock()
    for _, box in pairs(panels) do
        box:draggable(not settings.locked)
    end
end

local function make_draggable(name, box)
    box:register_event('drag', function(_, x, y)
        dragged_overlay = true
        settings.positions[name].x = x
        settings.positions[name].y = y
    end)
end

-- Text objects created before logout do not draw again. Rebuild them on login.
local function rebuild_boxes()
    destroy_box(heading_box)
    destroy_box(left_box)
    destroy_box(description_box)
    heading_box = texts.new('', visual_settings(settings.positions.heading, 10, 255, 165, 40, true))
    left_box = texts.new('', visual_settings(settings.positions.actions, 10, 120, 200, 255, false))
    description_box = texts.new('', visual_settings(settings.positions.descriptions, 10, 255, 255, 255, false))
    panels.heading = heading_box
    panels.actions = left_box
    panels.descriptions = description_box
    make_draggable('heading', heading_box)
    make_draggable('actions', left_box)
    make_draggable('descriptions', description_box)
    apply_positions()
    apply_lock()
    shown = false
end

rebuild_boxes()

-- Number row first (mirrors in-game 1-0 bar); F-keys after 0.
local KEYS = {
    '1', '2', '3', '4', '5', '6', '7', '8', '9', '0',
    'f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7', 'f8', 'f9', 'f10', 'f11', 'f12',
}
local TITLES = {
    ['^'] = 'Ctrl',
    ['!'] = 'Alt',
    ['~^'] = 'Ctrl+Shift',
    ['~!'] = 'Alt+Shift',
    ['^!'] = 'Ctrl+Alt',
    ['~^!'] = 'Ctrl+Alt+Shift',
}
-- DirectInput scan codes: left and right of each modifier.
local MOD_KEYS = {
    [29] = 'ctrl', [157] = 'ctrl',
    [56] = 'alt', [184] = 'alt',
    [42] = 'shift', [54] = 'shift',
}

local labels = {}
local titles = {}
local down = {}
local forced
local pad_view
local pad_state_path
local pad_watcher_ok = false
local pad_layer
local TRIGGER = 80
-- Gamepad names for keys 1-0, and the same buttons again for F1-F11 while RB is held.
local PAD_BUTTON = {
    ['1'] = 'Up', ['3'] = 'Down',
    ['5'] = 'Window', ['6'] = 'L3', ['7'] = 'Cancel', ['8'] = 'Menu',
    ['9'] = 'Minus', ['0'] = 'Plus',
    f1 = 'Up', f3 = 'Down',
    f5 = 'Window', f6 = 'L3', f7 = 'Cancel', f8 = 'Menu',
    f9 = 'Minus', f10 = 'Plus', f11 = 'R3',
}

-- Must match KL_MOD names in GearSwap/data/binds.lua.
local MOD_FROM_NAME = {
    ctrl = '^', alt = '!', cshift = '~^', ashift = '~!', calt = '^!', cast = '~^!',
}

-- In-game book. Ctrl/Alt 1-0 run the current set; Shift+number selects a set.
local macro_book = tonumber(settings.macro_book) or 1
local macro_set = tonumber(settings.macro_set) or 1
local macro_title = ''
local book_labels = {}
local book_ready = false
local user_dir
local key_held = {}

local MACRO_LINE = 61
local MACRO_TITLE = 8
local BAR_KEYS = {'1', '2', '3', '4', '5', '6', '7', '8', '9', '0'}
-- Main number row. 1 is DIK 2 ... 0 is DIK 11. 0 selects set 10.
local SET_KEY = {
    [2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 5,
    [7] = 6, [8] = 7, [9] = 8, [10] = 9, [11] = 10,
}
local CONSOLE_DESC = {
    saopen = 'SA, Feint, then Evisceration',
    taopen = 'TA, Feint, then Evisceration',
    sata = 'SA, TA, Feint, then Evisceration',
    saevisc = 'SA, Feint, then Evisceration',
    taevisc = 'TA, Feint, then Evisceration',
    sataevisc = 'SA, TA, Feint, then Evisceration',
    saexen = 'SA, Feint, then Exenterator',
    taexen = 'TA, Feint, then Exenterator',
    sataexen = 'SA, TA, Feint, then Exenterator',
}

local function cstr(text)
    local cut = text:find('\0', 1, true)
    if cut then return text:sub(1, cut - 1) end
    return text
end

local function with_slash(path)
    if not path or path == '' then return nil end
    local last = path:sub(-1)
    if last ~= '\\' and last ~= '/' then return path .. '\\' end
    return path
end

local function read_file(path)
    local handle = io.open(path, 'rb')
    if not handle then return nil end
    local data = handle:read('*a')
    handle:close()
    return data
end

local function book_title_at(dir, book)
    local file, index
    if book <= 20 then
        file, index = 'mcr.ttl', book
    else
        file, index = 'mcr_2.ttl', book - 20
    end
    local data = read_file(dir .. file)
    if not data or #data < 24 + index * 16 then return '' end
    local off = 24 + (index - 1) * 16
    return cstr(data:sub(off + 1, off + 16))
end

local function find_user_dir()
    if settings.user_dir and windower.file_exists(settings.user_dir .. 'mcr.dat') then
        return settings.user_dir
    end
    local root = with_slash(windower.ffxi_path)
    if not root then return nil end
    local names = windower.get_dir(root .. 'USER\\')
    if not names then return nil end
    local fallback
    local named
    for _, name in pairs(names) do
        local dir = root .. 'USER\\' .. name .. '\\'
        if windower.file_exists(dir .. 'mcr.dat') then
            fallback = fallback or dir
            local title = book_title_at(dir, 1)
            if title ~= '' and not title:match('^Book%d+$') then
                named = named or dir
                if title == 'THF/DNC' then
                    named = dir
                    break
                end
            end
        end
    end
    local chosen = named or fallback
    if chosen then
        settings.user_dir = chosen
        config.save(settings)
    end
    return chosen
end

local function set_filename(book, set)
    local idx = (book - 1) * 10 + (set - 1)
    if idx == 0 then return 'mcr.dat' end
    return 'mcr' .. idx .. '.dat'
end

local function describe_line(line)
    local cmd = line:match('^/?/?console%s+gs%s+c%s+(%S+)') or line:match('^gs%s+c%s+(%S+)')
    if cmd then
        return CONSOLE_DESC[cmd:lower()] or ('gs ' .. cmd)
    end
    local equip = line:match('^/equipset%s+(%d+)')
    if equip then return 'Equip set ' .. equip end
    local quoted = line:match('^/ja%s+"([^"]+)"')
        or line:match('^/ws%s+"([^"]+)"')
        or line:match('^/ma%s+"([^"]+)"')
        or line:match('^/item%s+"([^"]+)"')
        or line:match('^/pet%s+"([^"]+)"')
    if quoted then return quoted end
    if line == '' then return '' end
    if #line > 42 then return line:sub(1, 42) end
    return line
end

local function remember_macro()
    settings.macro_book = macro_book
    settings.macro_set = macro_set
    config.save(settings)
end

local function refresh_book()
    book_labels = {}
    book_ready = false
    if not user_dir or not windower.file_exists(user_dir .. 'mcr.dat') then
        user_dir = find_user_dir()
    end
    if not user_dir then return end
    if macro_book < 1 or macro_book > 40 then macro_book = 1 end
    if macro_set < 1 or macro_set > 10 then macro_set = 1 end
    macro_title = book_title_at(user_dir, macro_book)
    local data = read_file(user_dir .. set_filename(macro_book, macro_set))
    -- Last macro is 4 bytes shorter than the others, so the file is 7624 bytes.
    if not data or #data < 7624 then return end
    for i = 0, 19 do
        local off = 28 + i * 380
        local line = cstr(data:sub(off + 1, off + MACRO_LINE))
        local name = cstr(data:sub(off + 6 * MACRO_LINE + 1, off + 6 * MACRO_LINE + MACRO_TITLE))
        if name ~= '' then
            local row = i < 10 and '^' or '!'
            local key = BAR_KEYS[(i % 10) + 1]
            local desc = describe_line(line)
            if desc ~= '' and desc ~= name then
                book_labels[row .. key] = name .. ' - ' .. desc
            else
                book_labels[row .. key] = name
            end
        end
    end
    book_ready = true
end

-- Assigned later. Callers run after the file has finished loading.
local update

local function select_macro_set(n)
    n = ((n - 1) % 10) + 1
    if n == macro_set and book_ready then return end
    macro_set = n
    remember_macro()
    refresh_book()
    shown = false
    update()
end

local function select_macro_book(n)
    n = tonumber(n)
    if not n or n < 1 or n > 40 or n == macro_book then return end
    macro_book = n
    remember_macro()
    refresh_book()
    shown = false
    update()
end

local function track_macro_text(_, modified)
    local text = modified or ''
    for chunk in (text .. ';'):gmatch('(.-);') do
        local lower = chunk:lower()
        local book = lower:match('/macro%s+book%s+(%d+)')
        local set = lower:match('/macro%s+set%s+(%d+)')
        if book then select_macro_book(tonumber(book)) end
        if set then select_macro_set(tonumber(set)) end
    end
    return modified
end

local function release_game_macro_keys()
    local cmds = {}
    for _, prefix in ipairs({'^', '!', '~^', '~!'}) do
        for _, key in ipairs(BAR_KEYS) do
            cmds[#cmds + 1] = 'unbind ' .. prefix .. key
        end
    end
    windower.send_command(table.concat(cmds, ';'))
end

local function bar_row(prefix)
    if prefix == '^' or prefix == '~^' then return '^' end
    if prefix == '!' or prefix == '~!' then return '!' end
end

local function label_for(prefix, key)
    if book_ready and not key:match('^f') then
        local row = bar_row(prefix)
        if row then return book_labels[row .. key] end
    end
    return labels[prefix .. key]
end

local function heading_text(prefix)
    local heading = TITLES[prefix] or ''
    if book_ready and bar_row(prefix) then
        if macro_title ~= '' then
            heading = heading .. ': ' .. macro_title .. ' set ' .. macro_set
        else
            heading = heading .. ': set ' .. macro_set
        end
    elseif titles[prefix] then
        heading = heading .. ': ' .. titles[prefix]
    end
    if pad_view == 'fpad' then heading = heading .. '  + RB' end
    return heading
end

local function held(mod)
    for code in pairs(down) do
        if MOD_KEYS[code] == mod then return true end
    end
    return false
end

local function current_prefix()
    local c, a, s = held('ctrl'), held('alt'), held('shift')
    if c and a and s then return '~^!' end
    if c and a then return '^!' end
    if c then return s and '~^' or '^' end
    if a then return s and '~!' or '!' end
end

local function read_pad()
    if not pad_state_path then return nil end
    local handle = io.open(pad_state_path, 'r')
    if not handle then return nil end
    local line = handle:read('*l')
    handle:close()
    if not line then return nil end
    local buttons, lt, rt, stamp = line:match('^(%d+)%s+(%d+)%s+(%d+)%s+(%d+)')
    if not buttons then return nil end
    stamp = tonumber(stamp)
    local age = socket.gettime() * 1000 - stamp
    if age > 500 or age < -2000 then return nil end
    return {lt = tonumber(lt), rt = tonumber(rt)}
end

-- LT = Ctrl (left), RT = Alt (right), both = Ctrl+Alt. Overlay only.
-- Matches keyboard layout and common Steam/FFXI trigger→mod mapping.
local function pad_layer_name(pad)
    local lt = pad.lt >= TRIGGER
    local rt = pad.rt >= TRIGGER
    if lt and rt then return 'calt' end
    if lt then return 'ctrl' end
    if rt then return 'alt' end
end

local function apply_pad_layer(name)
    if name == pad_layer then return end
    pad_layer = name
    if name then
        forced = MOD_FROM_NAME[name]
        pad_view = nil
    else
        forced = nil
        pad_view = nil
    end
    shown = false
    update()
end

local function start_pad_watcher()
    pad_state_path = windower.addon_path .. 'data\\pad.state'
    windower.create_dir(windower.addon_path .. 'data')
    local pythonw = 'C:\\Users\\jrmol\\AppData\\Local\\Programs\\Python\\Python313\\pythonw.exe'
    local script = windower.addon_path .. 'xinput_watch.py'
    local cmd = 'start "" /MIN "' .. pythonw .. '" "' .. script .. '" "' .. pad_state_path .. '"'
    pad_watcher_ok = os.execute(cmd) ~= nil
end

local function poll_pad()
    if not pad_watcher_ok then return end
    local pad = read_pad()
    if not pad then
        apply_pad_layer(nil)
        return
    end
    apply_pad_layer(pad_layer_name(pad))
end

local function button_for(k)
    if pad_view == 'pad' and k:sub(1, 1) ~= 'f' then return PAD_BUTTON[k] or k end
    if pad_view == 'fpad' and k:sub(1, 1) == 'f' then return PAD_BUTTON[k] or k:upper() end
end

update = function()
    -- Keyboard wins so the overlay matches the in-game Ctrl/Alt macro bar.
    -- Pad LT/RT only drive the overlay when no keyboard modifier is held.
    local prefix = current_prefix() or forced
    local sig = (prefix or '')..':'..(pad_view or '')..':'..macro_book..':'..macro_set
    if shown ~= false and sig == shown then return end
    shown = sig

    local left_lines = {}
    local description_lines = {}
    if prefix then
        for _, k in ipairs(KEYS) do
            local label = label_for(prefix, k)
            local button = button_for(k)
            if label and (not pad_view or button) then
                local display_key = button and string.format('%-8s', button) or (k:match('^f') and k:upper() or k)
                local action, description = label:match('^(.-) %- (.+)$')
                action = action or label
                left_lines[#left_lines + 1] = display_key..'  '..action
                description_lines[#description_lines + 1] = description or ''
            end
        end
    end
    if #left_lines == 0 then
        left_box:hide()
        description_box:hide()
        if prefix == '~^!' or (book_ready and bar_row(prefix)) then
            heading_box:text(heading_text(prefix))
            heading_box:show()
        else
            heading_box:hide()
        end
        return
    end
    heading_box:text(heading_text(prefix))
    left_box:text(table.concat(left_lines, '\n'))
    description_box:text(table.concat(description_lines, '\n'))
    heading_box:show()
    left_box:show()
    description_box:show()
end

-- GearSwap reloads the job file on its own about 2s after login, which is
-- before job level exists, so that pass errors and the overlay stays empty.
-- Wait until the character is actually in, then reload once.
local generation = 0
local gear_loaded = false

local function player_ready()
    local player = windower.ffxi.get_player()
    local level = player and tonumber(player.main_job_level)
    if not player or not player.main_job_id or not player.vitals or not level or level < 1 then
        return false
    end
    return windower.ffxi.get_mob_by_index(player.index) ~= nil
end

local function kick()
    generation = generation + 1
    windower.send_command('wait 1; kl recover '..generation..' 1')
end

local function recover(gen, attempt)
    gen = tonumber(gen) or 0
    attempt = tonumber(attempt) or 1
    if gen ~= generation or gear_loaded then return end
    if not player_ready() then
        if attempt < 20 then
            windower.send_command('wait 2; kl recover '..gen..' '..(attempt + 1))
        end
        return
    end
    gear_loaded = true
    windower.send_command('gs reload')
    windower.send_command('wait 1; gs c labels')
    windower.add_to_chat(207, '[keylabels] GearSwap reloaded')
end

windower.register_event('load', function()
    -- Drop any leftover kl show/pad state (e.g. after padmacros unload).
    forced = nil
    pad_view = nil
    pad_layer = nil
    shown = false
    start_pad_watcher()
    release_game_macro_keys()
    refresh_book()
    if player_ready() then
        gear_loaded = true
        windower.send_command('wait 1; gs c labels')
    end
    if pad_watcher_ok then
        windower.add_to_chat(207, '[keylabels] v3.0 - overlay describes the in-game macro set. Ctrl/Alt run it.')
    else
        windower.add_to_chat(207, '[keylabels] v3.0 loaded - pad watcher failed. Ctrl/Alt still run the macro book.')
    end
end)

windower.register_event('login', function()
    settings = config.load(defaults)
    macro_book = tonumber(settings.macro_book) or 1
    macro_set = tonumber(settings.macro_set) or 1
    user_dir = nil
    down = {}
    key_held = {}
    forced = nil
    pad_view = nil
    labels = {}
    titles = {}
    gear_loaded = false
    rebuild_boxes()
    release_game_macro_keys()
    refresh_book()
    kick()
end)

windower.register_event('logout', function()
    generation = generation + 1
    gear_loaded = false
    down = {}
    forced = nil
    pad_view = nil
    shown = false
    labels = {}
    titles = {}
    if heading_box then heading_box:hide() end
    if left_box then left_box:hide() end
    if description_box then description_box:hide() end
end)

windower.register_event('job change', function()
    windower.send_command('wait 3; gs c labels')
end)

-- Reload saves memory over the file. Read the file first so an edit to the
-- background alpha is not replaced by the value from when the addon loaded.
local function pull_bg()
    local fh = io.open(windower.addon_path .. 'data/settings.xml', 'r')
    if not fh then return end
    local text = fh:read('*a') or ''
    fh:close()
    local alpha, red, green, blue
    for body in text:gmatch('<bg>(.-)</bg>') do
        alpha = tonumber(body:match('<alpha>(%d+)</alpha>')) or alpha
        red = tonumber(body:match('<red>(%d+)</red>')) or red
        green = tonumber(body:match('<green>(%d+)</green>')) or green
        blue = tonumber(body:match('<blue>(%d+)</blue>')) or blue
    end
    settings.bg = settings.bg or {}
    if alpha then settings.bg.alpha = alpha end
    if red then settings.bg.red = red end
    if green then settings.bg.green = green end
    if blue then settings.bg.blue = blue end
end

local function save_settings()
    pull_bg()
    config.save(settings)
end

windower.register_event('mouse', function(event_type)
    if event_type == 2 and dragged_overlay then
        dragged_overlay = false
        save_settings()
    end
end)

windower.register_event('unload', function()
    apply_pad_layer(nil)
    save_settings()
end)

windower.register_event('prerender', poll_pad)

windower.register_event('keyboard', function(dik, pressed)
    if MOD_KEYS[dik] then
        local was = down[dik]
        down[dik] = pressed or nil
        if pressed and not was and (held('ctrl') or held('alt')) then
            refresh_book()
            shown = false
        end
        update()
        return
    end
    if not pressed then
        key_held[dik] = nil
        return
    end
    if key_held[dik] then return end
    key_held[dik] = true
    local info_ok, info = pcall(function() return windower.ffxi.get_info() end)
    if not info_ok or not info or info.chat_open then return end
    if not (held('ctrl') or held('alt')) then return end
    -- Shift+number jumps to that set (0 is set 10). Up/Down cycle.
    -- Down moves to the next set, Up to the previous.
    if held('shift') then
        local set = SET_KEY[dik]
        if set then select_macro_set(set) end
        return
    end
    if dik == 208 then
        select_macro_set(macro_set + 1)
    elseif dik == 200 then
        select_macro_set(macro_set - 1)
    end
end)

windower.register_event('outgoing text', track_macro_text)

windower.register_event('addon command', function(cmd, key, ...)
    cmd = cmd and cmd:lower()
    if cmd == 'clear' then
        labels = {}
        titles = {}
    elseif cmd == 'set' and key then
        local args = {...}
        local mod = MOD_FROM_NAME[key:lower()]
        if mod and args[1] then
            labels[mod..args[1]:lower()] = table.concat(args, ' ', 2)
        end
    elseif cmd == 'title' and key then
        local mod = MOD_FROM_NAME[key:lower()]
        if mod then titles[mod] = table.concat({...}, ' ') end
    elseif cmd == 'show' and key then
        forced = MOD_FROM_NAME[key:lower()]
        local view = ...
        if type(view) == 'string' then view = view:lower() end
        pad_view = (view == 'pad' or view == 'fpad') and view or nil
    elseif cmd == 'hide' then
        forced = nil
        pad_view = nil
    elseif cmd == 'unlock' then
        settings.locked = false
        apply_lock()
        windower.add_to_chat(207, '[keylabels] Unlocked: hold a modifier and drag each panel.')
        return
    elseif cmd == 'lock' then
        settings.locked = true
        apply_lock()
        save_settings()
        windower.add_to_chat(207, '[keylabels] Locked and saved.')
        return
    elseif cmd == 'pos' and tonumber(key) and tonumber((...)) then
        local x, y = tonumber(key), tonumber((...))
        local dx = x - settings.positions.heading.x
        local dy = y - settings.positions.heading.y
        for _, pos in pairs(settings.positions) do
            pos.x, pos.y = pos.x + dx, pos.y + dy
        end
        apply_positions()
        save_settings()
        return
    elseif cmd == 'page' and tonumber(key) then
        local n = tonumber(key)
        if n >= 1 and n <= 10 then
            windower.send_command('input /macro set ' .. n)
            select_macro_set(n)
        end
        return
    elseif cmd == 'refresh' then
        refresh_book()
        shown = false
        update()
        windower.send_command('gs c labels')
        return
    elseif cmd == 'recover' then
        recover(key, (...))
        return
    else
        windower.add_to_chat(207, 'keylabels: //kl unlock | lock | pos <x> <y> | refresh | page <1-10>')
        return
    end
    shown = false
    update()
end)
