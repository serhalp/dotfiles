-- remote-pr: push the branch in a remote host's pane with this Mac's GitHub login, and create or open its PR. The remote
-- needs no GitHub credentials. Needs git, gh and an SSH host that connects without asking for a password.
--
--   require("remote-pr").setup{ host = "devbox", projects = "/home/me/Projects" }
--   rex.bind("ctrl+b>p", "push_pr")
--
-- host is an SSH host, and projects the absolute path on it that holds the repos.

local M = {}

local script = debug.getinfo(1, "S").source:match("^@?(.*)/[^/]*$") .. "/push.sh"

local function push(...)
  local r, err = rex.exec({ script, ... }, { timeout = 120 })
  if err ~= nil then error(err, 0) end
  if r.code ~= 0 then error(r.stderr ~= "" and r.stderr or "the push failed", 0) end
  return r.stdout
end

function M.setup(opts)
  -- The question is what keeps a bad commit on the remote from going out under your name, so nothing is pushed without it.
  rex.action{
    name  = "push_pr",
    title = "Push Remote Branch and Open PR…",
    run   = function(ctx)
      local p = ctx.block_id and rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
      local dir = p and p.foreground and p.foreground.cwd
      if dir == nil then error("can't tell which folder this pane is in", 0) end

      local info, lost, commits, files, workflows = {}, {}, {}, {}, false
      for line in push("prepare", opts.host, opts.projects, dir):gmatch("[^\n]+") do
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
      -- On a checkout of someone's PR, the commits go to their branch.
      local where = info.pr and "PR #" .. info.pr or info.repo
      local branch = info.pr and info.to .. ":" .. info.tobranch or info.branch
      local items = { {
        id       = "push",
        title    = info.state == "same" and "Already pushed: open the PR" or "Push " .. count .. " to " .. where,
        subtitle = branch .. (#notes > 0 and " · " .. table.concat(notes, " · ") or ""),
        icon     = "branch",
      } }
      if info.old ~= nil then
        items[1].title = "Force-push " .. count .. " to " .. where
        table.insert(notes, 1, #lost == 0 and "rebased, drops nothing" or "drops " .. #lost .. " from GitHub")
        items[1].subtitle = branch .. " · " .. table.concat(notes, " · ")
        -- Return alone shouldn't rewrite history.
        table.insert(items, 1, { id = "cancel", title = "Cancel", subtitle = "The branch on GitHub has different history" })
      end
      if info.state == "new" then
        items[2] = { id = "base", title = "Push, and choose the PR's base branch…", icon = "branch" }
      end
      for _, list in ipairs{ lost, commits, files } do
        for _, item in ipairs(list) do
          if #items < 2000 then items[#items + 1] = item end
        end
      end
      local answer = rex.ui.pick{
        title       = info.repo .. " · " .. (info.pr and "PR #" .. info.pr or info.branch),
        placeholder = info.old and "Pick Force-push to replace the branch on GitHub. Anything else cancels."
          or "Return pushes. Esc, or picking a commit or file, cancels.",
        items       = items,
      }
      local base
      if answer == "base" then
        base = rex.ui.input{ title = "Base branch", placeholder = "The branch to merge into", confirm = "Push" }
        base = base and base:match("^%s*(%S+)%s*$")
        if base == nil then return end
        push("base", info.repo, base)
      elseif answer ~= "push" then
        return
      end

      local output
      if info.pr ~= nil then
        output = push("push-pr", info.repo, info.pr, info.to, info.tobranch, info.sha, info.old)
      else
        output = push("push", info.repo, info.branch, info.sha, info.old)
      end
      local url = output:match("https://github%.com/%S+")
      if url ~= nil then
        rex.exec{ "/usr/bin/open", url }
        return
      end

      -- No PR yet: gh asks for its details in a session on this Mac, which then closes and returns here.
      -- rex.call would create it on the remote, the host of the session showing.
      local r, err = rex.exec{
        os.getenv("HOME") .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current"
          .. "/Rex Server.app/Contents/MacOS/rex",
        "session", "new", "PR · " .. info.branch:sub(1, 100), "--json",
        "--", script, "create", info.repo, info.branch, ctx.session_id, base,
      }
      if err ~= nil then error(err, 0) end
      local session = r.stdout:match('"session_id":%s*"([^"]+)"')
      if session == nil then error("pushed, but couldn't open a session for the PR: " .. r.stderr, 0) end
      rex.exec{ "/usr/bin/open", "rex://session/" .. session }
    end,
  }
end

return M
