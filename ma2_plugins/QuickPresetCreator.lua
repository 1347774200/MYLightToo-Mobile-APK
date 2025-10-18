--[[
QuickPresetCreator.lua
Version: 1.0.0

A grandMA2 Lua plugin that analyses the currently selected fixtures and creates
preset pools for the supported attributes in bulk. The plugin provides a simple
UI allowing operators to pick which attribute categories should be generated and
configure the amount of presets together with custom naming rules.

Installation: copy the `ma2_plugins` directory (or the relevant files) to the
console's plugin folder and import the plugin through the Plug-in pool.

Author: cto.new virtual engineer
]]--

local SCRIPT_NAME = "QuickPresetCreator"

---Utility wrapper around `pcall` that reports errors to the grandMA2 log.
---@param fn function
---@return boolean ok
---@return any ...
local function safe_call(fn, ...)
    if type(fn) ~= "function" then
        return false, "Attempted to call a non-function"
    end
    local ok, r1, r2, r3, r4, r5 = pcall(fn, ...)
    if not ok then
        if gma and gma.echo then
            gma.echo(string.format("[%s] Lua 调用错误: %s", SCRIPT_NAME, tostring(r1)))
        end
        return false, r1
    end
    return true, r1, r2, r3, r4, r5
end

---Return the directory of the current script file.
---@return string
local function get_script_dir()
    local info = debug.getinfo(1, "S")
    local source = info and info.source or ""
    if source:sub(1, 1) == "@" then
        source = source:sub(2)
    end
    return source:match("^(.*[\\/])") or ""
end

---Normalise grandMA2 property return values to plain strings.
---@param value any
---@return string|nil
local function normalise_property_value(value)
    if value == nil then
        return nil
    end
    if type(value) == "table" then
        if value.value ~= nil then
            return tostring(value.value)
        end
        if value[1] ~= nil then
            return tostring(value[1])
        end
        if value[2] ~= nil then
            return tostring(value[2])
        end
    end
    return tostring(value)
end

local function trim(value)
    if value == nil then
        return ""
    end
    return (tostring(value):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function strtolower(value)
    if not value then
        return ""
    end
    return string.lower(tostring(value))
end

local function toboolean(value)
    local value_type = type(value)
    if value_type == "boolean" then
        return value
    end
    if value_type == "number" then
        return value ~= 0
    end
    if value_type == "string" then
        local lower = strtolower(value)
        return lower == "true" or lower == "1" or lower == "on" or lower == "yes" or lower == "checked"
    end
    if value_type == "table" then
        if value.value ~= nil then
            return toboolean(value.value)
        end
        return next(value) ~= nil
    end
    return value ~= nil
end

local function count_entries(tbl)
    local count = 0
    if tbl then
        for _ in pairs(tbl) do
            count = count + 1
        end
    end
    return count
end

---Load configuration from config.lua, falling back to sane defaults.
---@return table
local function load_config()
    local fallback_cfg = {
        attribute_catalogue = {
            Color = { pool = 4, default_count = 12, default_prefix = "Color", keywords = { "color", "rgb", "cmy", "ctc" } },
            Gobo = { pool = 3, default_count = 10, default_prefix = "Gobo", keywords = { "gobo", "pattern", "wheel" } },
            Beam = { pool = 5, default_count = 10, default_prefix = "Beam", keywords = { "beam", "iris", "zoom", "frost" } },
            Dimmer = { pool = 1, default_count = 12, default_prefix = "Dimmer", keywords = { "dimmer", "intensity", "master" } },
            Position = { pool = 2, default_count = 12, default_prefix = "Position", keywords = { "pan", "tilt", "position" } },
            Focus = { pool = 6, default_count = 8, default_prefix = "Focus", keywords = { "focus", "zoom", "shaper" } },
            Shutter = { pool = 7, default_count = 6, default_prefix = "Shutter", keywords = { "shutter", "strobe" } }
        },
        name_format = "%s_%02d",
        default_preset_count = 10,
        min_preset_count = 1,
        max_preset_count = 20,
        default_pool_start_index = 1,
        auto_fill_defaults = false,
        log_prefix = string.format("[%s] ", SCRIPT_NAME),
        allow_overwrite = false
    }

    local script_dir = get_script_dir()
    local cfg_path = script_dir .. "config.lua"
    local chunk, err = loadfile(cfg_path)
    if not chunk then
        if gma and gma.echo then
            gma.echo(string.format("[%s] Unable to load config.lua (%s). Using built-in defaults.", SCRIPT_NAME, tostring(err)))
        end
        return fallback_cfg
    end
    local ok, cfg = pcall(chunk)
    if not ok or type(cfg) ~= "table" then
        if gma and gma.echo then
            gma.echo(string.format("[%s] config.lua raised an error (%s). Using built-in defaults.", SCRIPT_NAME, tostring(cfg)))
        end
        return fallback_cfg
    end
    for k, v in pairs(fallback_cfg) do
        if cfg[k] == nil then
            cfg[k] = v
        end
    end
    return cfg
end

local CONFIG = load_config()
local LOG_PREFIX = CONFIG.log_prefix or string.format("[%s] ", SCRIPT_NAME)

local function log(message)
    if gma and gma.echo then
        gma.echo(LOG_PREFIX .. tostring(message))
    end
end

local function warn(message)
    if gma and gma.echo then
        gma.echo(LOG_PREFIX .. "WARNING: " .. tostring(message))
    end
end

local function errbox(message)
    if gma and gma.gui and gma.gui.msgbox then
        gma.gui.msgbox(SCRIPT_NAME, message)
    else
        warn(message)
    end
end

local ATTRIBUTE_ORDER = {
    "Dimmer", "Position", "Color", "Gobo", "Beam", "Focus", "Shutter"
}

local ATTRIBUTE_INFO = CONFIG.attribute_catalogue or {}

---Iterate over child objects of an object handle.
---@param handle any
---@param callback fun(child:any, index:number)
local function iterate_children(handle, callback)
    if not handle or type(callback) ~= "function" then
        return
    end
    local index = 1
    while true do
        local ok_child, child = safe_call(gma.show.getobj.child, handle, index)
        if not ok_child or not child then
            break
        end
        callback(child, index)
        index = index + 1
    end
end

---Attempt to resolve the fixture type handle for a fixture.
---@param fixture_handle any
---@return any|nil
local function get_fixture_type_handle(fixture_handle)
    if not fixture_handle then
        return nil
    end
    local _, ft_value = safe_call(gma.show.property.get, fixture_handle, "fixturetype")
    if not ft_value then
        _, ft_value = safe_call(gma.show.property.get, fixture_handle, "FixtureType")
    end
    local fixture_type_id = normalise_property_value(ft_value)
    if fixture_type_id and fixture_type_id ~= "" then
        local path = string.format("FixtureType %s", fixture_type_id)
        local ok_handle, handle = safe_call(gma.show.getobj.handle, path)
        if ok_handle and handle then
            return handle
        end
    end
    local ok_parent, parent = safe_call(gma.show.getobj.parent, fixture_handle)
    if ok_parent then
        return parent
    end
    return nil
end

---Collect attribute names from a handle recursively.
---@param handle any
---@param names table<string, boolean>
---@param visited table<string, boolean>
---@return table<string, boolean>
local function collect_attribute_names_from_handle(handle, names, visited)
    names = names or {}
    visited = visited or {}
    if not handle then
        return names
    end
    local key = tostring(handle)
    if visited[key] then
        return names
    end
    visited[key] = true

    iterate_children(handle, function(child)
        local ok_name, readable = safe_call(gma.show.getobj.name, child)
        if ok_name and readable and readable ~= "" then
            names[readable] = true
        else
            local _, prop_name = safe_call(gma.show.property.get, child, "Name")
            if prop_name and prop_name ~= "" then
                names[tostring(prop_name)] = true
            end
        end
        local ok_class, class_name = safe_call(gma.show.getobj.class, child)
        if ok_class and class_name and (class_name == "Attribute" or class_name == "Channel" or class_name == "Feature") then
            collect_attribute_names_from_handle(child, names, visited)
        end
    end)
    return names
end

---Fetch handles for currently selected fixtures.
---@return table<number, any>
local function gather_selected_fixture_handles()
    local ok_selection, selection = safe_call(gma.show.getobj.handle, "Selection")
    if not ok_selection or not selection then
        warn("未检测到当前选中的灯具。请先选择灯具后再运行插件。")
        return {}
    end
    local fixtures = {}
    iterate_children(selection, function(child)
        fixtures[#fixtures + 1] = child
    end)
    return fixtures
end

---Analyse fixtures and determine the supported attribute categories.
---@param fixture_handles table<number, any>
---@return table<number, string> ordered_categories
---@return table<string, table> detected_map
local function detect_attribute_categories(fixture_handles)
    local detected = {}
    local attribute_cache = {}

    local function add_attribute(attribute_name, fixture_label)
        local lower = strtolower(attribute_name)
        for category, meta in pairs(ATTRIBUTE_INFO) do
            if meta.keywords then
                for _, keyword in ipairs(meta.keywords) do
                    if lower:find(keyword, 1, true) then
                        detected[category] = detected[category] or { attributes = {}, fixtures = {} }
                        detected[category].attributes[attribute_name] = true
                        if fixture_label then
                            detected[category].fixtures[fixture_label] = true
                        end
                        return
                    end
                end
            end
        end
    end

    for _, fixture_handle in ipairs(fixture_handles) do
        local _, fixture_name = safe_call(gma.show.getobj.name, fixture_handle)
        fixture_name = fixture_name or "Fixture"
        local cache_key = tostring(fixture_handle)
        if not attribute_cache[cache_key] then
            attribute_cache[cache_key] = {}
            local attributes = collect_attribute_names_from_handle(fixture_handle, {})
            local ft_handle = get_fixture_type_handle(fixture_handle)
            collect_attribute_names_from_handle(ft_handle, attributes)
            local list = {}
            for attr_name in pairs(attributes) do
                add_attribute(attr_name, fixture_name)
                list[#list + 1] = attr_name
            end
            attribute_cache[cache_key] = list
        else
            for _, attr_name in ipairs(attribute_cache[cache_key]) do
                add_attribute(attr_name, fixture_name)
            end
        end
    end

    local ordered = {}
    local seen = {}
    for _, category in ipairs(ATTRIBUTE_ORDER) do
        if detected[category] then
            ordered[#ordered + 1] = category
            seen[category] = true
        end
    end
    for category in pairs(detected) do
        if not seen[category] then
            ordered[#ordered + 1] = category
        end
    end
    return ordered, detected
end

local function friendly_attribute_list(ordering)
    if #ordering == 0 then
        return "无"
    end
    return table.concat(ordering, ", ")
end

local function run_dialog(dialog)
    if not dialog then
        return nil
    end
    local candidates = { "Show", "show", "Run", "run", "Display", "display" }
    for _, method in ipairs(candidates) do
        if type(dialog[method]) == "function" then
            local ok, result = safe_call(dialog[method], dialog)
            if ok then
                return result
            end
        end
    end
    return nil
end

local function get_dialog_value(dialog, control_name)
    if not dialog then
        return nil
    end
    if type(dialog.Get) == "function" then
        local ok, value = safe_call(dialog.Get, dialog, control_name)
        if ok then
            if type(value) == "table" and value.value ~= nil then
                return value.value
            end
            return value
        end
    end
    if type(dialog.GetValue) == "function" then
        local ok, value = safe_call(dialog.GetValue, dialog, control_name)
        if ok then
            return value
        end
    end
    if type(dialog.Value) == "function" then
        local ok, value = safe_call(dialog.Value, dialog, control_name)
        if ok then
            return value
        end
    end
    local ctrl = dialog[control_name]
    if type(ctrl) == "table" and ctrl.value ~= nil then
        return ctrl.value
    end
    if ctrl ~= nil then
        return ctrl
    end
    return nil
end

---Display the configuration dialog and collect user preferences.
---@param detected_ordered table<number, string>
---@param detected_map table<string, table>
---@return table|nil
local function show_config_dialog(detected_ordered, detected_map)
    if #detected_ordered == 0 then
        errbox("未能为当前选择检测到可用属性。请确认灯库定义包含可控参数。")
        return nil
    end

    local definition = {
        title = "Quick Preset Creator",
        backColor = "darkslategrey",
        width = 620,
        height = 480,
        controls = {}
    }

    local controls = definition.controls
    controls[#controls + 1] = { type = "label", text = "检测到的属性类型:", align = "left", font = "bold" }
    controls[#controls + 1] = { type = "label", name = "lbl_detected", text = friendly_attribute_list(detected_ordered), wrap = true }
    controls[#controls + 1] = { type = "space", height = 6 }
    controls[#controls + 1] = { type = "label", text = "选择需要创建 Preset 的属性:", align = "left", font = "bold" }

    for _, category in ipairs(detected_ordered) do
        local meta = ATTRIBUTE_INFO[category] or {}
        local default_count = meta.default_count or CONFIG.default_preset_count
        local default_prefix = meta.default_prefix or category
        local detected = detected_map and detected_map[category] or nil
        local fixture_count = detected and count_entries(detected.fixtures) or 0
        local attribute_count = detected and count_entries(detected.attributes) or 0
        controls[#controls + 1] = {
            type = "checkbox",
            name = string.format("chk_%s", category),
            text = string.format("%s (灯具:%d, 属性:%d, 默认:%d, 前缀:%s)", category, fixture_count, attribute_count, default_count, default_prefix),
            state = true
        }
    end

    controls[#controls + 1] = { type = "space", height = 8 }
    controls[#controls + 1] = { type = "label", text = "全局设置:", font = "bold" }
    controls[#controls + 1] = {
        type = "spinner",
        name = "opt_count",
        text = "每种属性的 Preset 数量",
        min = CONFIG.min_preset_count,
        max = CONFIG.max_preset_count,
        value = CONFIG.default_preset_count
    }
    controls[#controls + 1] = {
        type = "edit",
        name = "opt_prefix",
        text = "命名前缀 (留空则使用属性名)",
        value = ""
    }
    controls[#controls + 1] = {
        type = "spinner",
        name = "opt_pool_start",
        text = "Pool 起始编号",
        min = 1,
        max = 999,
        value = CONFIG.default_pool_start_index
    }
    controls[#controls + 1] = {
        type = "checkbox",
        name = "opt_autofill",
        text = "自动填充默认值",
        state = CONFIG.auto_fill_defaults and true or false
    }
    controls[#controls + 1] = { type = "separator" }
    controls[#controls + 1] = {
        type = "buttons",
        buttons = {
            { name = "btn_ok", text = "执行", result = 1, default = true },
            { name = "btn_cancel", text = "取消", result = 0 }
        }
    }

    local ok_dialog, dialog = safe_call(gma.gui.create, definition)
    if ok_dialog and dialog then
        local result = run_dialog(dialog)
        if result == 1 or result == true then
            local selections = {}
            for _, category in ipairs(detected_ordered) do
                local value = get_dialog_value(dialog, string.format("chk_%s", category))
                selections[category] = toboolean(value)
            end
            local preset_count = tonumber(get_dialog_value(dialog, "opt_count")) or CONFIG.default_preset_count
            local name_prefix = trim(get_dialog_value(dialog, "opt_prefix"))
            local pool_start = tonumber(get_dialog_value(dialog, "opt_pool_start")) or CONFIG.default_pool_start_index
            local autofill = toboolean(get_dialog_value(dialog, "opt_autofill"))
            return {
                selected_categories = selections,
                preset_count = math.max(CONFIG.min_preset_count, math.min(CONFIG.max_preset_count, preset_count)),
                name_prefix = name_prefix,
                pool_start_index = math.max(1, pool_start),
                autofill = autofill
            }
        end
        -- user cancelled
        return nil
    end

    warn("高级对话框创建失败，使用简易输入方式。")
    local default_attr = friendly_attribute_list(detected_ordered)
    local attr_input = gma.textinput("输入需要创建的属性", default_attr)
    if not attr_input or attr_input == "" then
        return nil
    end
    local prefix = gma.textinput("命名前缀 (留空使用属性名)", "") or ""
    local count_str = gma.textinput("每种属性创建数量", tostring(CONFIG.default_preset_count)) or tostring(CONFIG.default_preset_count)
    local pool_start_str = gma.textinput("Pool 起始编号", tostring(CONFIG.default_pool_start_index)) or tostring(CONFIG.default_pool_start_index)
    local selections = {}
    for token in string.gmatch(attr_input, "[^,]+") do
        local cat = trim(token)
        if cat ~= "" then
            selections[cat] = true
        end
    end
    return {
        selected_categories = selections,
        preset_count = math.max(CONFIG.min_preset_count, math.min(CONFIG.max_preset_count, tonumber(count_str) or CONFIG.default_preset_count)),
        name_prefix = trim(prefix),
        pool_start_index = math.max(1, tonumber(pool_start_str) or CONFIG.default_pool_start_index),
        autofill = CONFIG.auto_fill_defaults
    }
end

local function preset_exists(pool, index)
    local path = string.format("Preset %d.%d", pool, index)
    local ok_handle, handle = safe_call(gma.show.getobj.handle, path)
    if not ok_handle then
        return false
    end
    return handle and true or false
end

local function generate_preset_name(category, name_format, prefix, counter)
    local base = prefix ~= "" and prefix or category
    return string.format(name_format or CONFIG.name_format or "%s_%02d", base, counter)
end

local function ensure_pool_visible(pool)
    safe_call(gma.cmd, string.format("Pool %d", pool))
end

local function store_preset(pool, index, name, autofill)
    local command = string.format('Store Preset %d.%d "%s"', pool, index, name)
    if autofill then
        command = command .. " /Values"
    end
    local ok, err = safe_call(gma.cmd, command)
    if not ok then
        return false, err
    end
    return true
end

local function process_category(category, options)
    local meta = ATTRIBUTE_INFO[category]
    if not meta then
        warn(string.format("未在配置中找到属性 %s，跳过。", category))
        return
    end

    local pool = meta.pool or CONFIG.default_pool
    local preset_count = options.preset_count or meta.default_count or CONFIG.default_preset_count
    local name_format = CONFIG.name_format or "%s_%02d"
    local prefix = options.name_prefix ~= "" and options.name_prefix or (meta.default_prefix or category)

    ensure_pool_visible(pool)

    local created = 0
    local skipped = 0
    local warning_flag = false

    for offset = 0, preset_count - 1 do
        local index = options.pool_start_index + offset
        if preset_exists(pool, index) and not CONFIG.allow_overwrite then
            skipped = skipped + 1
            warning_flag = true
        else
            local name = generate_preset_name(category, name_format, prefix, offset + 1)
            local ok, command_err = store_preset(pool, index, name, options.autofill)
            if ok then
                created = created + 1
            else
                warn(string.format("创建 Preset %s 失败: %s", name, tostring(command_err)))
            end
        end
    end

    local summary = string.format("%s: 创建 %d 个，跳过 %d 个。", category, created, skipped)
    if warning_flag then
        warn(summary .. "（Pool 中存在已占用的编号）")
    else
        log(summary)
    end
end

local function show_summary(selected_categories)
    local list = {}
    for category, enabled in pairs(selected_categories) do
        if enabled then
            list[#list + 1] = category
        end
    end
    table.sort(list)
    if #list == 0 then
        errbox("未选择任何属性，操作已取消。")
        return false
    end
    log("即将创建以下属性的 Preset: " .. table.concat(list, ", "))
    return true
end

local function quick_preset_creator()
    log("插件启动")
    local fixtures = gather_selected_fixture_handles()
    if #fixtures == 0 then
        errbox("未检测到选中的灯具。请选择至少一个灯具后重试。")
        return
    end

    local detected_ordered, detected_map = detect_attribute_categories(fixtures)
    local options = show_config_dialog(detected_ordered, detected_map)
    if not options then
        log("用户取消操作。")
        return
    end

    if not show_summary(options.selected_categories) then
        return
    end

    for _, category in ipairs(detected_ordered) do
        if options.selected_categories[category] then
            process_category(category, options)
        end
    end

    log("Preset 创建完成。")
end

return quick_preset_creator
