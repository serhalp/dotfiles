-- tmux-style prefix, carried over from tmux.conf.
rex.bind("ctrl+b>s", "pane.split", { direction = "down" })
rex.bind("ctrl+b>v", "pane.split", { direction = "right" })
rex.bind("ctrl+b>c", "client.tab.new")

rex.bind("ctrl+b>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+b>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+b>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+b>l", "pane.focus", { direction = "right" })

-- Programs that use ctrl+b themselves (nvim, nested tmux) still get it.
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- Rex has no `bind -r`: ctrl+b r enters a resize mode, enter or esc leaves it.
rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+b>r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")

rex.bind("ctrl+b>shift+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("repeat/shift+h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("ctrl+b>shift+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("repeat/shift+j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("ctrl+b>shift+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("repeat/shift+k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("ctrl+b>shift+l", "pane.resize", { amount = 5, direction = "right" })
rex.bind("repeat/shift+l", "pane.resize", { amount = 5, direction = "right" })

-- Plugins, in folders beside this file. Actions run on the Mac, whatever session is showing.
require("remote-worktree").setup{
  host     = "devbox",
  projects = "/home/exedev/Projects",
  layout   = os.getenv("HOME") .. "/.config/rwt/layout.lua",
}
require("remote-pr").setup{ host = "devbox", projects = "/home/exedev/Projects" }
require("last-session")
require("worktree-status")
rex.bind("ctrl+b>n", "open_worktree")
rex.bind("ctrl+b>p", "push_pr")
rex.bind("ctrl+b>tab", "last_session")

rex.bind("ctrl+b>b", "client.sidebar.toggle")

-- `rex.set` doesn't cover app settings yet (as of 1.0.2), so run this from the palette after changing it.
rex.action{
  name  = "apply_settings",
  title = "Apply My Settings",
  run   = function()
    local function set(name, args)
      if type(args) ~= "table" then args = { value = args } end
      rex.client.queue("client.setting." .. name, args)
    end

    set("interface.toolbar.layout", "left")
    set("interface.appearance.scheme", "dark")
    set("themes.dark.palette", "merino-dark")
    set("themes.light.palette", "merino-light")

    set("terminal.typography.font", "Inconsolata Nerd Font Mono")
    set("terminal.typography.size", 18)
    set("terminal.cursor.style", "bar")
    set("terminal.colors.bold_bright", "off")
    set("terminal.selection.copy_on_select", true)

    set("notifications.activity.status_working", { notifications = false, dock_badge = false, sound = false })
    set("notifications.activity.status_blocked", { notifications = true, dock_badge = true, sound = true })
    set("notifications.activity.status_done", { notifications = true, dock_badge = true, sound = true })

    rex.client.queue("client.sidebar.activity.by_priority")
  end,
}
