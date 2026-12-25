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

-- Ctrl+X g: navigate until Enter or Escape.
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
