-- remote-worktree: open a git worktree on a remote host as a session with an agent in it, and switch there. Nothing of
-- this plugin is installed on the remote, which only needs wt (Worktrunk), jq and an agent. Needs Rex Server 1.1.
--
--   require("remote-worktree").setup{ host = "devbox", projects = "/home/me/Projects", layout = "/path/to/layout.lua" }
--   rex.bind("ctrl+b>n", "open_worktree")
--
-- agent, if set, is the one to start when none is typed, instead of claude.
-- layout, if set, is a Lua file on this Mac that lays out the panes: see rwt. Without it, there's only the agent.
-- projects is the absolute path on the remote that holds the repos. host is an SSH host, only used when the focused pane
-- isn't in there, such as in a session on this Mac.

local M = {}

local rwt = debug.getinfo(1, "S").source:match("^@?(.*)/[^/]*$") .. "/rwt"

local agents = { claude = true, opencode = true, codex = true, pi = true, agy = true, shell = true }

function M.setup(opts)
  assert(opts.projects:match("^/[%w._/-]+$"), "remote-worktree: projects must be an absolute path without spaces")
  assert(opts.agent == nil or agents[opts.agent], "remote-worktree: unknown agent")

  local function read(path)
    local file = assert(io.open(path))
    local text = file:read("*a")
    file:close()
    return text
  end

  -- Runs rwt, if given arguments, then lists the repos. Only pass checked text: a shell reads it.
  local function remote(on_host, args)
    -- A worktree's .git is a file, so ls skips those. It may see a terminal, where it prints columns without -1.
    local command = "cd " .. opts.projects .. " && ls -1d */.git/"
    if args ~= nil then
      local agent = opts.agent and " RWT_AGENT=" .. opts.agent or ""
      command = "RWT_PROJECTS=" .. opts.projects .. agent .. ' bash -c "$rwt" rwt --json ' .. args .. " && " .. command
    end
    local layout = opts.layout and read(opts.layout) or ""

    local r, err, output
    if on_host then
      -- Uses Rex's own connection, so there's no Touch ID prompt.
      r, err = rex.exec.session({ "bash", "-c", command }, { env = { rwt = read(rwt), RWT_LAYOUT = layout }, timeout = 28 })
      output = r and r.output
    elseif opts.host ~= nil then
      r, err = rex.exec({ "/usr/bin/ssh", "-o", "BatchMode=yes", opts.host, "IFS= read -r -d '' RWT_LAYOUT; export RWT_LAYOUT; rwt=$(cat) bash -lc '" .. command .. "'" },
        { stdin = layout .. "\0" .. read(rwt), timeout = 28 })
      output = r and (r.code == 0 and r.stdout or r.stderr)
    else
      error("go to a pane in " .. opts.projects .. " first", 0)
    end
    if err ~= nil then error(err, 0) end
    if r.timed_out then error("timed out", 0) end
    if r.code ~= 0 then error(output ~= "" and output or "failed", 0) end
    return output
  end

  -- The repos on the remote, as of the last time a worktree was opened, so the picker opens at once.
  local repos_cache = os.getenv("HOME") .. "/.cache/rex-remote-worktree/repos"

  local function save_repos(output)
    local file = io.open(repos_cache, "w")
    if file == nil then return end
    for repo in output:gmatch("([^/\n]+)/%.git/") do file:write(repo, "\n") end
    file:close()
  end

  local function remote_repos(on_host)
    local file = io.open(repos_cache)
    if file == nil then
      rex.exec{ "/bin/mkdir", "-p", (repos_cache:match("^(.*)/")) }
      save_repos(remote(on_host))
      file = assert(io.open(repos_cache))
    end
    local repos = {}
    for line in file:lines() do repos[#repos + 1] = line end
    file:close()
    return repos
  end

  -- The focused pane's folder below projects, or nil when it isn't in there.
  local function folder(ctx)
    local p = ctx.block_id and rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
    local dir, root = p and p.foreground and p.foreground.cwd or "", opts.projects .. "/"
    if (dir .. "/"):sub(1, #root) == root then return dir:sub(#root + 1) end
  end

  rex.action{
    name  = "open_worktree",
    title = "Open Remote Worktree…",
    args  = { target = "string?" },
    run   = function(ctx, args)
      -- Not at load, where an error would take the rest of the config down with it.
      if rex.exec.session == nil then
        error("remote-worktree needs Rex Server 1.1 or later on this Mac: see Settings > Server > Server Version", 0)
      end
      local dir = folder(ctx)
      local repos, current = remote_repos(dir ~= nil), nil
      -- Worktrunk's default is repo.branch, and workmux's is repo__worktrees/branch. A repo's own name can have a dot.
      local name = (dir or ""):match("^[^/]*"):gsub("__worktrees$", "")
      for _, repo in ipairs(repos) do
        if (name .. "."):sub(1, #repo + 1) == repo .. "." and #repo > #(current or "") then current = repo end
      end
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
            placeholder = "branch [claude|opencode|codex|pi|agy|shell], or nothing for the default branch",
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
        if current == nil then error("not in a repo the remote has, so include its name: repo " .. target, 0) end
        table.insert(words, 1, current)
      end

      local output = remote(dir ~= nil, table.concat(words, " "))
      save_repos(output)
      local id = output:match('"session_id":"([^"]+)"')
      if id == nil then error("rwt didn't return a session", 0) end
      if ctx.origin == "api" then return { session_id = id } end
      -- session.select only looks on this Mac's server; a link finds the session on any host.
      rex.exec{ "/usr/bin/open", "rex://session/" .. id }
    end,
  }
end

return M
