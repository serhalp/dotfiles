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

-- Runs a command on the dev VM. Only pass it checked text: a shell there reads it.
local function devbox(command)
  local r, err = rex.exec(
    { "/usr/bin/ssh", "-o", "BatchMode=yes", "devbox", "bash -lc '" .. command .. "'" }, { timeout = 60 })
  if err ~= nil then error(err, 0) end
  if r.code ~= 0 then error(r.stderr ~= "" and r.stderr or "failed on devbox: " .. command, 0) end
  return r.stdout
end

-- The repos on the dev VM. Asking it takes half a second, so this returns last time's list and refreshes it for next time.
local function devbox_repos()
  local cache = os.getenv("HOME") .. "/.cache/rex-devbox-repos"
  -- A worktree's .git is a file, so ls lists only main checkouts.
  local refresh = { "/bin/sh", "-c", [[
    mkdir -p "${1%/*}" && ssh -o BatchMode=yes devbox "cd ~/Projects && ls -d */.git/" >"$1.$$" && mv "$1.$$" "$1" || { rm -f "$1.$$"; exit 1; }
  ]], "sh", cache }
  local file = io.open(cache)
  if file then
    rex.exec.start(refresh, { detach = true, stdout = false, stderr = false })
  else
    local r, err = rex.exec(refresh, { timeout = 20 })
    if err ~= nil then error(err, 0) end
    if r.code ~= 0 then error("couldn't list the repos on devbox: " .. r.stderr, 0) end
    file = assert(io.open(cache))
  end
  local repos = {}
  for line in file:lines() do repos[#repos + 1] = line:match("^(.-)/%.git/$") end
  file:close()
  return repos
end

-- The repo the focused pane is in, going by its folder: repo or repo__worktrees/branch.
local function current_repo(ctx, repos)
  local p = ctx.block_id and rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
  local dir = p and p.foreground and p.foreground.cwd or ""
  local name = (dir:match("/Projects/([^/]+)") or ""):gsub("__worktrees$", "")
  for _, repo in ipairs(repos) do
    if repo == name then return repo end
  end
end

local agents = { claude = true, opencode = true, codex = true, agy = true, shell = true }

-- ctrl+b n: open a worktree on the dev VM and switch to it. Actions run on the Mac, whatever session is showing.
rex.action{
  name  = "open_worktree",
  title = "Open Worktree on Dev VM…",
  args  = { target = "string?" },
  run   = function(ctx, args)
    local repos = devbox_repos()
    local current = current_repo(ctx, repos)
    local target = args.target
    if target == nil then
      local items = {}
      for _, repo in ipairs(repos) do
        local item = { id = repo, icon = "folder", detail = repo == current and "current" or nil }
        table.insert(items, repo == current and 1 or #items + 1, item)
      end
      local repo = rex.ui.pick{
        title       = "Open worktree",
        placeholder = "Pick a repo, or type: [repo] branch [agent]",
        items       = items,
        allow_other = true,
      }
      if repo == nil then return end
      if type(repo) == "table" then
        target = repo.text
      else
        local branch = rex.ui.input{
          title       = "Open worktree in " .. repo,
          placeholder = "branch [claude|opencode|codex|agy|shell], or nothing for the default branch",
          confirm     = "Open",
        }
        if branch == nil then return end
        -- Nothing, or only an agent, means the default branch.
        if branch:match("^%s*$") or agents[branch:match("^%s*(%S+)%s*$")] then branch = "^ " .. branch end
        target = repo .. " " .. branch
      end
    end
    if target:match("[^%w%s._/:@+^-]") then error("unsupported character in: " .. target, 0) end

    local words = {}
    for word in target:gmatch("%S+") do words[#words + 1] = word end
    if #words == 0 then return end
    if #words == 1 or (#words == 2 and agents[words[2]]) then
      if current == nil then error("not in a repo the VM has, so include its name: repo " .. target, 0) end
      table.insert(words, 1, current)
    end

    local id = devbox("rwt --json " .. table.concat(words, " ")):match('"session_id":"([^"]+)"')
    if id == nil then error("rwt didn't return a session", 0) end
    if ctx.origin == "api" then return { session_id = id } end
    -- session.select only looks on this Mac's server; a link finds the session on any host.
    rex.exec{ "/usr/bin/open", "rex://session/" .. id }
  end,
}
rex.bind("ctrl+b>n", "open_worktree")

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
