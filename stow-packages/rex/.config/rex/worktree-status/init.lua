-- worktree-status: name each agent's tab after its branch's PR, CI and diff size, on this machine and every host Rex
-- knows. Needs Rex Server 1.1, and gh for the PR and CI part.
--
--   require("worktree-status")

-- Scripts and tests can load the config too. Only they have rex.every, and only the server should start the watcher.
if rex.every ~= nil then return end
if rex.exec.session == nil then
  rex.log("warn", "worktree-status needs Rex Server 1.1 or later: see Settings > Server > Server Version")
  return
end

local dir = debug.getinfo(1, "S").source:match("^@?(.*)/[^/]*$")
local cache = os.getenv("HOME") .. "/.cache/rex-worktree-status"
rex.exec{ "/bin/mkdir", "-p", cache }

-- The config can't use timers, so a separate process does the work. It outlives a reload, but stops when it sees that a
-- newer one has put its own token here.
local token = os.time() .. "-" .. tostring({}):gsub("%W", "")
local file = assert(io.open(cache .. "/owner", "w"))
file:write(token)
file:close()
rex.exec.start({ "/bin/sh", dir .. "/start.sh", dir, cache, token }, { detach = true, stdout = false, stderr = false })
