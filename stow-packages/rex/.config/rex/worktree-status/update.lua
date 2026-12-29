-- Renames the tabs on one host, which rex do connects to. git runs there, and gh here, so hosts need no GitHub login.
local terminal = "com.superlogical.terminal"
local agents = { claude = true, opencode = true, codex = true, pi = true, agy = true, shell = true }

-- Whether a tab may be renamed, whether its name is one of ours, and the agent to keep in it.
local function parse(label, tab)
  if agents[label] then return true, false, label end
  local rest = label:match("%+%d+ −%d+(.*)$")
  if rest ~= nil then return true, true, rest:match("^ · (%l+)$") end
  if not label:match("^Window %x+$") then return false end
  -- An unnamed tab shows its program's title, which is only worth replacing for an agent.
  local status = rex.block.call(terminal, "program_status", tab)
  return status ~= nil and next(status.records or {}) ~= nil, false
end

local tabs, dirs = {}, {}
for _, session in ipairs(assert(rex.call("session.list", {})).sessions) do
  rex.call("session.attach", { session_id = session.session_id })
  local view = rex.call("session.view", { session_id = session.session_id })
  for _, window in ipairs(view and view.windows or {}) do
    local tab = { session_id = session.session_id, block_id = window.focused_block_id }
    if tab.block_id ~= nil then
      local ok, ours, agent = parse(window.label, tab)
      local p = ok and rex.block.call(terminal, "process", tab)
      local dir = p and p.foreground and p.foreground.cwd
      if dir then
        dirs[#dirs + 1] = dir
        tabs[#dirs] = { session_id = session.session_id, window_id = window.window_id, label = window.label, ours = ours,
          agent = agent }
      end
    end
  end
end
if #dirs == 0 then return end

-- For each folder on a branch: number|owner/repo|added|deleted|branch, or number|default.
local facts = [[
export GIT_OPTIONAL_LOCKS=0
i=0
for dir; do
  i=$((i + 1))
  cd "$dir" 2>/dev/null && branch=$(git symbolic-ref --short -q HEAD 2>/dev/null) || continue
  main=
  for ref in "$(git symbolic-ref --short -q refs/remotes/origin/HEAD)" origin/main origin/master main master; do
    [ -n "$ref" ] && git rev-parse -q --verify "$ref^{commit}" >/dev/null && main=$ref && break
  done
  [ -n "$main" ] || continue
  if [ "$branch" = "${main#origin/}" ]; then echo "$i|default"; continue; fi
  base=$(git merge-base "$main" HEAD) || continue
  size=$(git diff --no-ext-diff --no-textconv --numstat "$base" | awk '{ a += $1; d += $2 } END { printf "%d|%d", a, d }')
  repo=$(git remote get-url origin 2>/dev/null | sed -nE 's#^(https://([^/@]*@)?|ssh://git@|git@)github\.com[:/]([^/]+/[^/]+)$#\3#p')
  echo "$i|${repo%.git}|$size|$branch"
done
]]
local r = assert(rex.exec.session({ "sh", "-c", facts, "sh", unpack(dirs) }, { timeout = 30 }))
if r.timed_out then error("git took too long", 0) end

local query, params, results = {}, {}, {}
for line in r.output:gmatch("[^\r\n]+") do
  local i = tonumber(line:match("^(%d+)|"))
  local tab = i and tabs[i]
  if tab and line:match("|default$") then
    tab.default = true
  elseif tab then
    local repo, added, deleted, branch = line:match("^%d+|([^|]*)|(%d+)|(%d+)|(.+)$")
    if repo ~= nil then
      tab.size = "+" .. added .. " −" .. deleted
      local owner, name = repo:match("^([%w-]+)/([%w._-]+)$")
      if owner ~= nil then
        tab.owner = owner
        local prs = "pullRequests(first: 10, headRefName: $b" .. i .. ", states: [OPEN, MERGED], orderBy: "
          .. "{field: CREATED_AT, direction: DESC}) { nodes { number state headRepositoryOwner { login } "
          .. "commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } } }"
        params[#params + 1] = ("$o%d: String!, $n%d: String!, $b%d: String!"):format(i, i, i)
        -- A fork's PRs are in its parent.
        query[#query + 1] = ("r%d: repository(owner: $o%d, name: $n%d) { %s parent { %s } }"):format(i, i, i, prs, prs)
        for key, value in pairs{ o = owner, n = name, b = branch } do
          results[#results + 1] = "-f"
          results[#results + 1] = key .. i .. "=" .. value
        end
      end
    end
  end
end

local answer = {}
if #query > 0 then
  local command = { "gh", "api", "graphql", "--hostname", "github.com", "-f",
    "query=query(" .. table.concat(params, ", ") .. ") { " .. table.concat(query, " ") .. " }", unpack(results) }
  -- gh fails if any repo can't be read, but still prints the others.
  local g = rex.exec(command, { timeout = 15 })
  local ok, body = pcall(rex.json.decode, g and g.stdout or "")
  answer = ok and type(body) == "table" and type(body.data) == "table" and body.data or {}
end

local circles = { SUCCESS = "🟢", FAILURE = "🔴", ERROR = "🔴", PENDING = "🟡", EXPECTED = "🟡" }

-- The branch's PR, preferring an open one, or nothing if GitHub didn't answer.
local function status(repo, owner)
  if type(repo) ~= "table" then return "" end
  local best
  for _, from in ipairs{ repo, type(repo.parent) == "table" and repo.parent or nil } do
    for _, pr in ipairs(from.pullRequests.nodes) do
      local head = type(pr.headRepositoryOwner) == "table" and pr.headRepositoryOwner.login or ""
      if head:lower() == owner:lower() and (best == nil or (best.state ~= "OPEN" and pr.state == "OPEN")) then best = pr end
    end
  end
  if best == nil then return "⚪ " end
  local circle = "🟣"
  if best.state == "OPEN" then
    local commit = best.commits.nodes[1]
    local rollup = commit and commit.commit.statusCheckRollup
    circle = circles[type(rollup) == "table" and rollup.state or ""] or "⚪"
  end
  return ("%s #%d · "):format(circle, best.number)
end

for i, tab in pairs(tabs) do
  local label
  if tab.size ~= nil then
    label = (tab.owner and status(answer["r" .. i], tab.owner) or "") .. tab.size
    if tab.agent ~= nil and tab.agent ~= "claude" then label = label .. " · " .. tab.agent end
  elseif tab.default and tab.ours then
    label = tab.agent or "" -- no longer on that branch; an empty label gives the tab its own name back
  end
  if label ~= nil and label ~= tab.label then
    rex.call("session.set_window_label", { session_id = tab.session_id, window_id = tab.window_id, label = label })
  end
end
