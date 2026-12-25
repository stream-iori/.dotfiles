-- Rex for macOS. Press Ctrl+X, release it, then press the second key.
local function bind(key, action, args)
  if args then
    rex.bind("ctrl+x>" .. key, action, args)
  else
    rex.bind("ctrl+x>" .. key, action)
  end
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
for i = 1, 9 do
  bind(tostring(i), "client.tab.goto", { index = i })
end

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

-- Ctrl+X g: navigate until Enter or Escape. Use / to search tabs and panes.
rex.mode("navigate", { exclusive = true })
bind("g", "client.mode.enter", { name = "navigate", once = false })
rex.bind("navigate/up", "session.previous")
rex.bind("navigate/down", "session.next")
rex.bind("navigate/tab", "client.tab.next")
rex.bind("navigate/shift+tab", "client.tab.previous")
for i = 1, 9 do
  rex.bind("navigate/" .. i, "client.tab.goto", { index = i })
end
rex.bind("navigate/escape", "client.mode.exit")
rex.bind("navigate/enter", "client.mode.exit")

-- The sidebar filter only narrows the list. Give each picker row a stable pane ID.
local function paneTitle(session, window, block)
  local parts = {}
  if window.label and not window.label:match("^Window %x+$") then
    parts[1] = window.label
  end
  if block.label ~= "shell" then
    parts[#parts + 1] = block.label
  end
  if block.creator_name == "com.superlogical.terminal" then
    local info = rex.call("block.method", { session_id = session, block_id = block.block_id, method = "process" })
    local proc = info and (info.foreground or info.child)
    if proc then
      parts[#parts + 1] = proc.name
      parts[#parts + 1] = proc.cwd
    end
  end
  return table.concat(parts, "  ")
end

rex.action({
  name = "navigate_filter",
  title = "Filter Tabs and Panes",
  run = function()
    rex.client.queue("client.mode.exit")
    local rows, targets = {}, {}
    for _, session in ipairs(rex.call("session.list").sessions) do
      local sid = session.session_id
      local view = rex.session.view({ session_id = sid })
      if not view then
        local attached = rex.call("session.attach", { session_id = sid })
        view = attached and attached.view
      end
      for tab, window in ipairs(view and view.windows or {}) do
        local pane = 0
        for _, layer in ipairs(window.layers) do
          for _, block in ipairs(layer.blocks or {}) do
            pane = pane + 1
            local id = block.block_id
            targets[id] = { session_id = sid, window_id = window.window_id }
            rows[#rows + 1] = {
              id = id,
              title = string.format("Tab %d · Pane %d  %s", tab, pane, paneTitle(sid, window, block)),
              subtitle = session.label,
            }
          end
        end
      end
    end
    if #rows == 0 then
      return
    end
    local id = rex.ui.pick({ title = "Filter Tabs and Panes", items = rows })
    local target = targets[id]
    if not target then
      return
    end
    local _, err = rex.session.focus_block({ session_id = target.session_id, block_id = id })
    if err then
      error(err)
    end
    -- Server focus alone does not change the tab displayed by the Mac client.
    rex.client.queue("session.select", target)
  end,
})
rex.bind("navigate//", "navigate_filter")

bind("r", "client.mode.enter", { name = "resize", once = false })
for key, dir in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  bind(key, "pane.focus." .. dir)
  rex.bind("navigate/" .. key, "pane.focus." .. dir)
  rex.bind("resize/" .. key, "pane.resize", { direction = dir })
  rex.bind("resize/" .. dir, "pane.resize", { direction = dir })
end
rex.bind("resize/escape", "client.mode.exit")
rex.bind("resize/enter", "client.mode.exit")
-- Double Ctrl+X passes a literal Ctrl+X to the terminal.
bind("ctrl+x", "pane.send_key", { key = "ctrl+x" })
