-- Ctrl+X shortcuts
local prefix = "ctrl+x"
local function bind(key, ...)
  rex.bind(prefix .. ">" .. key, ...)
end

bind("shift+/", "client.key_hints.show")
bind("shift+s", "client.settings")
bind("shift+r", "client.config.reload")
bind("w", "session.switch")
bind("shift+g", "pane.go_to")
bind("shift+n", "session.new")
bind("shift+w", "session.rename")
-- No session.close: closing a Rex session may end running jobs.

bind("c", "client.tab.new")
bind("shift+t", "client.tab.rename")
bind("p", "client.tab.previous")
bind("n", "client.tab.next")

bind("o", "pane.focus_next")
bind("tab", "pane.focus_next")
bind("shift+tab", "pane.focus_previous")
bind("-", "pane.split.down")
bind("\\", "pane.split.right")
bind("z", "pane.zoom")
bind("q", "client.close")
bind("shift+p", "pane.rename")
bind("v", "pane.copy_mode.enter")
bind("b", "client.sidebar.toggle")

-- Press the prefix twice to send it to the terminal.
bind(prefix, "pane.send_key", { key = prefix })

-- Persistent modes share exit keys. Only navigation blocks unbound keys.
local function bindMode(key, name)
  bind(key, "client.mode.enter", { name = name, once = false })
  rex.bind(name .. "/escape", "client.mode.exit")
  rex.bind(name .. "/enter", "client.mode.exit")
end

rex.mode("navigate", { exclusive = true })
bindMode("g", "navigate")
bindMode("r", "resize")
rex.bind("navigate/up", "session.previous")
rex.bind("navigate/down", "session.next")
rex.bind("navigate/tab", "client.tab.next")
rex.bind("navigate/shift+tab", "client.tab.previous")

for index = 1, 9 do
  bind(index, "client.tab.goto", { index = index })
  rex.bind("navigate/" .. index, "client.tab.goto", { index = index })
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  local focus = "pane.focus." .. direction
  bind(key, focus)
  rex.bind("navigate/" .. key, focus)
  rex.bind("resize/" .. key, "pane.resize", { direction = direction })
  rex.bind("resize/" .. direction, "pane.resize", { direction = direction })
end

-- Ctrl+X g / opens a searchable list with one row per pane.
local pickerTitle = "Filter Tabs and Panes"

local function sessionWindows(sessionId)
  local args = { session_id = sessionId }
  local view = rex.session.view(args)
  if not view then
    -- Rex needs an attachment before it can read another session's layout.
    local attached = rex.call("session.attach", args)
    view = attached and attached.view
  end
  return view and view.windows or {}
end

local function paneTitle(sessionId, window, block)
  local parts = {}
  if window.label and not window.label:match("^Window %x+$") then
    parts[1] = window.label
  end
  if block.label ~= "shell" then
    parts[#parts + 1] = block.label
  end
  if block.creator_name == "com.superlogical.terminal" then
    local info = rex.call("block.method", { session_id = sessionId, block_id = block.block_id, method = "process" })
    local proc = info and (info.foreground or info.child)
    if proc then
      parts[#parts + 1] = proc.name
      parts[#parts + 1] = proc.cwd
    end
  end
  return table.concat(parts, "  ")
end

local function addWindow(picker, session, tab, window)
  local target = { session_id = session.session_id, window_id = window.window_id }
  local pane = 0
  for _, layer in ipairs(window.layers) do
    for _, block in ipairs(layer.blocks or {}) do
      pane = pane + 1
      local title = paneTitle(session.session_id, window, block)
      picker.targets[block.block_id] = target
      picker.items[#picker.items + 1] = {
        id = block.block_id,
        title = string.format("Tab %d · Pane %d  %s", tab, pane, title),
        subtitle = session.label,
      }
    end
  end
end

local function buildPicker()
  local picker = { items = {}, targets = {} }
  local list, err = rex.call("session.list")
  if not list then
    error(err)
  end
  for _, session in ipairs(list.sessions) do
    for tab, window in ipairs(sessionWindows(session.session_id)) do
      addWindow(picker, session, tab, window)
    end
  end
  return picker
end

local function focusPane(id, target)
  local _, err = rex.session.focus_block({ session_id = target.session_id, block_id = id })
  if err then
    error(err)
  end
  -- Server focus alone does not change the tab displayed by the Mac client.
  rex.client.queue("session.select", target)
end

local function filterPanes()
  rex.client.queue("client.mode.exit")
  local picker = buildPicker()
  if #picker.items == 0 then
    return
  end
  local id = rex.ui.pick({ title = pickerTitle, items = picker.items })
  if id and picker.targets[id] then
    focusPane(id, picker.targets[id])
  end
end

rex.action({ name = "navigate_filter", title = pickerTitle, run = filterPanes })
rex.bind("navigate//", "navigate_filter")
