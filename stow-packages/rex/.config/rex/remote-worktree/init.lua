-- remote-worktree: open a git worktree on a remote host as a session with an agent in it, and switch there. The work is
-- done by rwt, which must be on the remote's login PATH.
--
--   require("remote-worktree").setup{ host = "devbox", projects = "/home/me/Projects" }
--   rex.bind("ctrl+b>n", "open_worktree")
--
-- host is an SSH host, and projects the absolute path on it that holds the repos.

local M = {}

local agents = { claude = true, opencode = true, codex = true, agy = true, shell = true }

function M.setup(opts)
  assert(opts.projects:match("^/[%w._/-]+$"), "remote-worktree: projects must be an absolute path without spaces")

  -- Runs a command on the remote. Only pass it checked text: a shell there reads it.
  local function remote(command)
    local r, err = rex.exec(
      { "/usr/bin/ssh", "-o", "BatchMode=yes", opts.host, "bash -lc '" .. command .. "'" }, { timeout = 60 })
    if err ~= nil then error(err, 0) end
    if r.code ~= 0 then error(r.stderr ~= "" and r.stderr or "failed on " .. opts.host .. ": " .. command, 0) end
    return r.stdout
  end

  -- The repos on the remote, as of the last time a worktree was opened. Each connection can ask for Touch ID, so the list
  -- is only refreshed along with rwt (or here, the first time). A worktree's .git is a file, so ls skips those.
  local repos_cache = os.getenv("HOME") .. "/.cache/rex-remote-worktree/repos"
  local list_repos = "cd " .. opts.projects .. " && ls -d */.git/"

  local function save_repos(output)
    local file = io.open(repos_cache, "w")
    if file == nil then return end
    for repo in output:gmatch("([^/\n]+)/%.git/") do file:write(repo, "\n") end
    file:close()
  end

  local function remote_repos()
    local file = io.open(repos_cache)
    if file == nil then
      rex.exec{ "/bin/mkdir", "-p", (repos_cache:match("^(.*)/")) }
      save_repos(remote(list_repos))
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
    local root = opts.projects .. "/"
    if dir:sub(1, #root) ~= root then return end
    local name = dir:sub(#root + 1):match("^[^/]*"):gsub("__worktrees$", "")
    for _, repo in ipairs(repos) do
      if repo == name then return repo end
    end
  end

  rex.action{
    name  = "open_worktree",
    title = "Open Remote Worktree…",
    args  = { target = "string?" },
    run   = function(ctx, args)
      local repos = remote_repos()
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
        if current == nil then error("not in a repo the remote has, so include its name: repo " .. target, 0) end
        table.insert(words, 1, current)
      end

      local output = remote("rwt --json " .. table.concat(words, " ") .. " && " .. list_repos)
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
