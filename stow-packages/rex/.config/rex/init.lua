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

-- ctrl+b tab: toggle between the last two sessions, like tmux's last-window. client.navigate.back counts every pane
-- and keeps going back. Each host has its own history, so others are only asked when the current one has none.
rex.action{
  name  = "last_session",
  title = "Last Session",
  run   = function(ctx)
    -- rex.call goes to the host of the session showing.
    local calls = { rex.call }
    for _, label in ipairs(rex.servers()) do calls[#calls + 1] = rex.server(label).call end
    for _, call in ipairs(calls) do
      -- Renamed to server.focus_history.reverse in 1.0.2, but the VM may have an older Rex.
      local last = call("focus_history.reverse", { not_session_id = ctx.session_id })
      if last and last.reversed and last.session_id then
        rex.exec{ "/usr/bin/open", "rex://session/" .. last.session_id }
        return
      end
    end
  end,
}
rex.bind("ctrl+b>tab", "last_session")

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

-- The repos on the dev VM, as of the last time a worktree was opened. Each connection can ask for Touch ID, so the list
-- is only refreshed along with rwt (or here, the first time). A worktree's .git is a file, so ls skips those.
local repos_cache = os.getenv("HOME") .. "/.cache/rex-devbox-repos"
local list_repos = "cd ~/Projects && ls -d */.git/"

local function save_repos(output)
  local file = io.open(repos_cache, "w")
  if file == nil then return end
  for repo in output:gmatch("([^/\n]+)/%.git/") do file:write(repo, "\n") end
  file:close()
end

local function devbox_repos()
  local file = io.open(repos_cache)
  if file == nil then
    rex.exec{ "/bin/mkdir", "-p", (repos_cache:match("^(.*)/")) }
    save_repos(devbox(list_repos))
    file = assert(io.open(repos_cache))
  end
  local repos = {}
  for line in file:lines() do repos[#repos + 1] = line end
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

    local output = devbox("rwt --json " .. table.concat(words, " ") .. " && " .. list_repos)
    save_repos(output)
    local id = output:match('"session_id":"([^"]+)"')
    if id == nil then error("rwt didn't return a session", 0) end
    if ctx.origin == "api" then return { session_id = id } end
    -- session.select only looks on this Mac's server; a link finds the session on any host.
    rex.exec{ "/usr/bin/open", "rex://session/" .. id }
  end,
}
rex.bind("ctrl+b>n", "open_worktree")

local vm_push_bin = os.getenv("HOME") .. "/.local/bin/vm-push"

local function vm_push(...)
  local r, err = rex.exec({ vm_push_bin, ... }, { timeout = 120 })
  if err ~= nil then error(err, 0) end
  if r.code ~= 0 then error(r.stderr ~= "" and r.stderr or "vm-push failed", 0) end
  return r.stdout
end

-- ctrl+b p: push the VM pane's branch as me, from the Mac, and create or open its PR. The question is what keeps a bad commit on
-- the VM from going out under my name, so nothing is pushed without it.
rex.action{
  name  = "push_pr",
  title = "Push VM Branch and Open PR…",
  run   = function(ctx)
    local p = ctx.block_id and rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
    local dir = p and p.foreground and p.foreground.cwd
    if dir == nil then error("can't tell which folder this pane is in", 0) end

    local info, lost, commits, files, workflows = {}, {}, {}, {}, false
    for line in vm_push("prepare", dir):gmatch("[^\n]+") do
      local kind, text, detail = line:match("^(%w+)\t([^\t]*)\t?(.*)$")
      if kind == "commit" then
        commits[#commits + 1] = { id = "commit" .. #commits, title = text, detail = detail, icon = "tag" }
      elseif kind == "lost" then
        lost[#lost + 1] = { id = "lost" .. #lost, title = "DROPS " .. text, detail = detail, icon = "clock" }
      elseif kind == "file" then
        files[#files + 1] = { id = "file" .. #files, title = text, detail = detail, icon = "document" }
        workflows = workflows or text:match("^%.github/") ~= nil
      elseif kind ~= nil then
        info[kind] = text
      end
    end

    local notes = {}
    if workflows then notes[#notes + 1] = "CHANGES .github" end
    if info.dirty ~= "0" then notes[#notes + 1] = info.dirty .. " uncommitted file(s) left out" end
    local count = #commits .. (#commits == 1 and " commit" or " commits")
    local items = { {
      id       = "push",
      title    = info.state == "same" and "Already pushed: open the PR" or "Push " .. count .. " to " .. info.repo,
      subtitle = info.branch .. (#notes > 0 and " · " .. table.concat(notes, " · ") or ""),
      icon     = "branch",
    } }
    if info.old ~= nil then
      items[1].title = "Force-push " .. count .. " to " .. info.repo
      table.insert(notes, 1, #lost == 0 and "rebased, drops nothing" or "drops " .. #lost .. " from GitHub")
      items[1].subtitle = info.branch .. " · " .. table.concat(notes, " · ")
      -- Return alone shouldn't rewrite history.
      table.insert(items, 1, { id = "cancel", title = "Cancel", subtitle = "The branch on GitHub has different history" })
    end
    for _, list in ipairs{ lost, commits, files } do
      for _, item in ipairs(list) do
        if #items < 2000 then items[#items + 1] = item end
      end
    end
    local answer = rex.ui.pick{
      title       = info.repo .. " · " .. info.branch,
      placeholder = info.old and "Pick Force-push to replace the branch on GitHub. Anything else cancels."
        or "Return pushes. Esc, or picking a commit or file, cancels.",
      items       = items,
    }
    if answer ~= "push" then return end

    local url = vm_push("push", info.repo, info.branch, info.sha, info.old):match("https://github%.com/%S+")
    if url ~= nil then
      rex.exec{ "/usr/bin/open", url }
      return
    end

    -- No PR yet: gh asks for its details in a session on this Mac, which then closes and returns here.
    -- rex.call would create it on the VM, the host of the session showing.
    local r, err = rex.exec{
      os.getenv("HOME") .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current"
        .. "/Rex Server.app/Contents/MacOS/rex",
      "session", "new", "PR · " .. info.branch:sub(1, 100), "--json",
      "--", vm_push_bin, "create", info.repo, info.branch, ctx.session_id,
    }
    if err ~= nil then error(err, 0) end
    local session = r.stdout:match('"session_id":%s*"([^"]+)"')
    if session == nil then error("pushed, but couldn't open a session for the PR: " .. r.stderr, 0) end
    rex.exec{ "/usr/bin/open", "rex://session/" .. session }
  end,
}
rex.bind("ctrl+b>p", "push_pr")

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
