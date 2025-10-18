-- GrandMA2 Template-Mode Preset Generator
-- Ticket: Implement template-mode preset generation for MA2 pools
--
-- This plugin iterates configured preset definitions per pool (Dimmer/Position/Color/Gobo/Beam/Focus),
-- applies template attribute values into the programmer and stores /Universal presets accordingly.
-- It handles RGB/CMY differences by writing both RGB and CMY attributes when setting color values, and
-- applies sensible defaults for Zoom/Focus/Gobo attributes when generating non-color presets.
-- Each stored preset is logged, and command errors are surfaced.
--
-- Usage (within MA2):
--   Plugin "Template Preset Generator"
--
-- Notes:
-- - The configuration table below can be adapted to your show needs.
-- - Pool mapping follows the common MA2 pool indices:
--     1 Dimmer, 2 Position, 3 Gobo, 4 Color, 5 Beam, 6 Focus

local PLUGIN_NAME = "Template Preset Generator"

-- Pool name -> MA2 preset pool index
local POOL_INDEX = {
  Dimmer = 1,
  Position = 2,
  Gobo = 3,
  Color = 4,
  Beam = 5,
  Focus = 6,
}

-- Example configuration. Adjust as needed.
-- For each pool, define a list of presets to generate.
-- Each preset definition supports:
--   - name: label for the preset
--   - index: optional explicit preset index (if omitted, will use sequential from 1)
--   - attrs: table of attribute values (numbers 0..100) to apply into programmer
--   - color: table for color values, either { rgb = {r=100,g=0,b=0} } or { cmy = {c=0,m=100,y=100} }
--   - options: table of flags; supports { universal = true } (default true)
local config = {
  pools = {
    Dimmer = {
      { name = "Full",  index = 1, attrs = { Dimmer = 100 } },
      { name = "50%",   index = 2, attrs = { Dimmer = 50 } },
      { name = "Off",   index = 3, attrs = { Dimmer = 0 } },
    },
    Position = {
      { name = "Center", index = 1, attrs = { Pan = 50, Tilt = 50 } },
    },
    Color = {
      { name = "Red",    index = 1, color = { rgb = { r = 100, g = 0,   b = 0   } } },
      { name = "Green",  index = 2, color = { rgb = { r = 0,   g = 100, b = 0   } } },
      { name = "Blue",   index = 3, color = { rgb = { r = 0,   g = 0,   b = 100 } } },
      { name = "White",  index = 4, color = { rgb = { r = 100, g = 100, b = 100 } } },
      { name = "Cyan",   index = 5, color = { cmy = { c = 100, m = 0,   y = 0   } } },
      { name = "Magenta",index = 6, color = { cmy = { c = 0,   m = 100, y = 0   } } },
      { name = "Yellow", index = 7, color = { cmy = { c = 0,   m = 0,   y = 100 } } },
    },
    Gobo = {
      { name = "Open", index = 1, attrs = { Gobo1 = 0 } },
    },
    Beam = {
      { name = "Narrow", index = 1, attrs = { Zoom = 0 } },
      { name = "Wide",   index = 2, attrs = { Zoom = 100 } },
    },
    Focus = {
      { name = "Near",  index = 1, attrs = { Focus = 0 } },
      { name = "Far",   index = 2, attrs = { Focus = 100 } },
    },
  }
}

-- Utilities
local function echo(msg)
  if gma and gma.echo then gma.echo(PLUGIN_NAME .. ": " .. tostring(msg)) end
end

local function feedback(msg)
  if gma and gma.feedback then gma.feedback(PLUGIN_NAME .. ": " .. tostring(msg)) end
  echo(msg)
end

local function warn(msg)
  feedback("WARNING: " .. tostring(msg))
end

local function err(msg)
  if gma and gma.gui and gma.gui.msgbox then
    gma.gui.msgbox(PLUGIN_NAME .. " Error", tostring(msg))
  end
  feedback("ERROR: " .. tostring(msg))
end

local function safe_cmd(cmd)
  if not cmd or cmd == "" then return true end
  local ok, res = pcall(function() return gma and gma.cmd and gma.cmd(cmd) end)
  if not ok then
    err("Command failed: " .. tostring(cmd) .. "\n" .. tostring(res))
    return false
  end
  return true
end

-- Execute a list of commands in batches for efficiency
local function safe_cmd_batch(cmds, batch_size)
  if not cmds or #cmds == 0 then return true end
  batch_size = batch_size or 6
  local buf = {}
  local function flush()
    if #buf > 0 then
      safe_cmd(table.concat(buf, ' ; '))
      buf = {}
    end
  end
  for i = 1, #cmds do
    buf[#buf + 1] = cmds[i]
    if #buf >= batch_size then flush() end
  end
  flush()
  return true
end

local function quote_label(label)
  if not label then return "" end
  label = tostring(label)
  -- Escape quotes by doubling them
  label = label:gsub('"', '\\"')
  return '"' .. label .. '"'
end

-- Convert and apply color values to programmer using both RGB and CMY attributes
local function apply_color(color)
  if not color then return end
  local rgb, cmy
  if color.rgb then
    rgb = {
      r = tonumber(color.rgb.r) or 0,
      g = tonumber(color.rgb.g) or 0,
      b = tonumber(color.rgb.b) or 0,
    }
    -- Derive CMY (subtractive) as 100 - RGB
    cmy = {
      c = math.max(0, math.min(100, 100 - rgb.r)),
      m = math.max(0, math.min(100, 100 - rgb.g)),
      y = math.max(0, math.min(100, 100 - rgb.b)),
    }
  elseif color.cmy then
    cmy = {
      c = tonumber(color.cmy.c) or 0,
      m = tonumber(color.cmy.m) or 0,
      y = tonumber(color.cmy.y) or 0,
    }
    -- Derive RGB (additive) as 100 - CMY
    rgb = {
      r = math.max(0, math.min(100, 100 - cmy.c)),
      g = math.max(0, math.min(100, 100 - cmy.m)),
      b = math.max(0, math.min(100, 100 - cmy.y)),
    }
  end

  local cmds = {}
  if rgb then
    cmds[#cmds+1] = 'Attribute "Red" At ' .. rgb.r
    cmds[#cmds+1] = 'Attribute "Green" At ' .. rgb.g
    cmds[#cmds+1] = 'Attribute "Blue" At ' .. rgb.b
  end
  if cmy then
    cmds[#cmds+1] = 'Attribute "Cyan" At ' .. cmy.c
    cmds[#cmds+1] = 'Attribute "Magenta" At ' .. cmy.m
    cmds[#cmds+1] = 'Attribute "Yellow" At ' .. cmy.y
  end
  safe_cmd_batch(cmds)
end

-- Apply arbitrary attributes into programmer
local function apply_attrs(attrs)
  if not attrs then return end
  local cmds = {}
  for name, value in pairs(attrs) do
    cmds[#cmds+1] = 'Attribute ' .. quote_label(name) .. ' At ' .. tostring(value)
  end
  safe_cmd_batch(cmds)
end

-- Apply defaults for pools where needed
local function apply_pool_defaults(poolName, def)
  -- Defaults provide a baseline so universal presets contain meaningful single-attribute changes
  local cmds = {}
  if poolName == 'Gobo' then
    -- Open gobo if not specified
    if not (def.attrs and (def.attrs.Gobo1 or def.attrs.Gobo)) then
      cmds[#cmds+1] = 'Attribute "Gobo1" At 0'
    end
    -- Stop rotation by default
    cmds[#cmds+1] = 'Attribute "Gobo1Rot" At 0'
  elseif poolName == 'Beam' then
    -- Ensure Zoom exists
    if not (def.attrs and def.attrs.Zoom) then
      cmds[#cmds+1] = 'Attribute "Zoom" At 0'
    end
    -- Ensure Iris and Prism default off
    cmds[#cmds+1] = 'Attribute "Iris" At 0'
    cmds[#cmds+1] = 'Attribute "Prism1" At 0'
    cmds[#cmds+1] = 'Attribute "Frost" At 0'
  elseif poolName == 'Focus' then
    if not (def.attrs and def.attrs.Focus) then
      cmds[#cmds+1] = 'Attribute "Focus" At 0'
    end
  end
  if #cmds > 0 then safe_cmd_batch(cmds) end
end

-- Store a preset in the specified pool and index, labeling it
local function store_preset(poolName, index, label, universal)
  universal = (universal ~= false) -- default true
  local poolIdx = POOL_INDEX[poolName]
  if not poolIdx then
    err('Unknown pool: ' .. tostring(poolName))
    return false
  end

  -- Clear programmer to avoid contaminated presets
  safe_cmd('ClearAll')
  -- Apply an empty selection; /Universal ignores selection, but we keep programmer clean.

  -- Apply attributes for this preset will be done by caller before store
  local presetPath = string.format('Preset %d.%d', poolIdx, index)

  local cmds = {}
  cmds[#cmds+1] = 'Store ' .. presetPath .. (universal and ' /Universal' or '')
  cmds[#cmds+1] = 'Label ' .. presetPath .. ' ' .. quote_label(label or (poolName .. ' ' .. tostring(index)))
  safe_cmd_batch(cmds)

  feedback(string.format('Stored %s (%s) %s', presetPath, poolName, label or ''))
  return true
end

local function ensure_programmer_clear()
  -- Clear multiple times to ensure programmer is empty
  safe_cmd_batch({'ClearAll','ClearAll','ClearAll'})
end

local function generate_pool(poolName, defs)
  if not defs or #defs == 0 then return 0, 0 end
  local okCount, failCount = 0, 0

  -- Track next index if not specified
  local nextIndex = 1
  for _, def in ipairs(defs) do
    local idx = tonumber(def.index) or nextIndex
    nextIndex = math.max(nextIndex, idx + 1)

    ensure_programmer_clear()

    -- Apply values to programmer
    if def.color then
      apply_color(def.color)
    end
    if def.attrs then
      apply_attrs(def.attrs)
    end

    -- Apply pool defaults where relevant
    apply_pool_defaults(poolName, def)

    -- Store preset
    local ok = store_preset(poolName, idx, def.name, not(def.options and def.options.universal == false))
    if ok then okCount = okCount + 1 else failCount = failCount + 1 end

    -- Clean programmer again between presets
    ensure_programmer_clear()
  end

  return okCount, failCount
end

local function generate_all()
  local totalOk, totalFail = 0, 0
  for poolName, defs in pairs(config.pools or {}) do
    feedback(string.format('Generating presets for pool: %s', poolName))
    local okc, failc = generate_pool(poolName, defs)
    feedback(string.format('Pool %s: %d stored, %d failed', poolName, okc, failc))
    totalOk = totalOk + okc
    totalFail = totalFail + failc
  end
  feedback(string.format('Generation completed: %d stored, %d failed', totalOk, totalFail))
  return totalOk, totalFail
end

local function main()
  feedback('Starting generation...')
  local ok, res = pcall(generate_all)
  if not ok then
    err('Unhandled error: ' .. tostring(res))
  end
  feedback('Done.')
end

local function cleanup()
  feedback('Cleanup complete.')
end

-- Return plugin entrypoints for MA2
return main, cleanup, PLUGIN_NAME
