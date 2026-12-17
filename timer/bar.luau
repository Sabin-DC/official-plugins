--!nonstrict
-- Timer bar widget - the [[widget]] entry for the status bar.
--
-- The bar widget displays the timer's current state: an hourglass
-- icon when idle, or the formatted countdown when running. Click
-- the widget to open the panel for duration input and controls.
--
--   barWidget.render(tree)             declarative UI tree
--   barWidget.isVertical()             branch on bar orientation
--   noctalia.getConfig(key)            per-placement widget settings
--   noctalia.togglePanel(id)           open/close the timer panel

local STATE = "IDLE"
local formattedTime = "00:00"
local isVertical = false

local Tooltip = {
  hasTooltip = false,
}

function Tooltip.show()
  barWidget.setTooltip(formattedTime)
  Tooltip.hasTooltip = true
end

function Tooltip.hide()
  -- trying to clear a tooltip when there is none is crashing the plugin
  if Tooltip.hasTooltip then
    barWidget.clearTooltip()
    Tooltip.hasTooltip = false
  end
end

local HOURGLASS_COLORS = {
  NOTIFY = "error",
}

local function getHourglassColor()
  return HOURGLASS_COLORS[STATE]
end

-- Preset durations from the "presets" widget setting. Each entry is one of:
--   "25"        minutes (same unit as the IPC `start` command)
--   "1:30"      minutes:seconds
--   "1:00:00"   hours:minutes:seconds
--   "1h30m", "45s", "2h"   unit suffixes, combinable
-- Entries that don't parse, or parse to zero, are skipped.
local function parsePreset(text)
  text = string.lower((tostring(text):gsub("%s", "")))
  if text == "" then
    return nil
  end

  if text:match("^%d+$") then
    return tonumber(text) * 60
  end

  local a, b, c = text:match("^(%d+):(%d+):?(%d*)$")
  if a then
    if c ~= "" then
      return tonumber(a) * 3600 + tonumber(b) * 60 + tonumber(c)
    end
    return tonumber(a) * 60 + tonumber(b)
  end

  local units = { h = 3600, m = 60, s = 1 }
  local total = 0
  local rest = text:gsub("(%d+)([hms])", function(n, u)
    total = total + tonumber(n) * units[u]
    return ""
  end)
  if rest == "" and total > 0 then
    return total
  end
  return nil
end

-- Publish this placement's presets for the panel, which cannot read widget
-- settings itself. Sent as comma-separated seconds ("300,1500"). update() may
-- tick often, so it only publishes when this placement's list changed;
-- onClick forces it so the clicked widget's presets win.
local lastPresets = nil

local function publishPresets(force)
  local list = noctalia.getConfig("presets")
  local out = {}
  if type(list) == "table" then
    for _, entry in ipairs(list) do
      local seconds = parsePreset(entry)
      if seconds and seconds > 0 then
        table.insert(out, tostring(seconds))
      end
    end
  end
  local value = table.concat(out, ",")
  if force or value ~= lastPresets then
    lastPresets = value
    noctalia.state.set("timer.presets", value)
  end
end

local function render()
  local showCounterWhenIdle = noctalia.getConfig("show_idle_on_horizontal")
  local hourGlassColor = getHourglassColor()

  if isVertical then
      barWidget.render(ui.column({ align = "center" }, {
        ui.glyph({ name = "hourglass", color = hourGlassColor }),
      }))

      if STATE == "RUNNING" then
        Tooltip.show()
      end
  else
    -- Idle state: timer at zero, just show hourglass icon when showCounterWhenIdle in widget settings was set false
    if STATE == "IDLE" and showCounterWhenIdle == false then
      barWidget.render(ui.row({ align = "center" }, {
        ui.glyph({ name = "hourglass", color = hourGlassColor }),
      }))
      return
    end

    -- Running or paused with time remaining
    barWidget.render(ui.row({ gap = 6, align = "center" }, {
      ui.glyph({ name = "hourglass", color = hourGlassColor }),
      ui.label({ text = formattedTime, fontWeight = "bold", color = hourGlassColor }),
    }))
  end
end

-- update needed for initial load
function update()
  isVertical = barWidget.isVertical()
  publishPresets()
  render()
end

noctalia.state.watch("timer.state", function(value)
  -- if state was RUNNING and is updated to something else,
  -- we disable the tooltip
  if isVertical and STATE == "RUNNING" and value ~= "RUNNING" then
    Tooltip.hide()
  end

  STATE = value
  render()
end)

noctalia.state.watch("timer.formattedTime", function(value)
  formattedTime = value
  if STATE == "RUNNING" then
    render()
  end
end)

function onClick()
  if STATE == "NOTIFY" then
    -- click on the bar when timer is done should stop NOTIFY state and
    -- should not open the panel. the user most likely don't want to set another timer
    noctalia.state.set("timer.cmd", "RESET")
    return
  end
  -- re-publish so the panel shows the presets of the widget that was clicked
  publishPresets(true)
  noctalia.togglePanel("noctalia/timer:panel")
end
