-- Runs update.lua on each host once a minute, until a newer watcher takes over. See init.lua.
local a = rex.args

local function owner()
  local file = io.open(a.cache .. "/owner")
  if file == nil then return end
  local token = file:read("*a")
  file:close()
  return token
end

local function tick()
  if owner() ~= a.token then rex.stop(0) end
  if rex.call("session.list", {}) == nil then rex.stop(1) end

  -- The same host can be listed under two names.
  local seen = {}
  local function update(call, server)
    local list = call("session.list", {})
    local first = list and list.sessions[1]
    if first == nil or seen[first.session_id] then return end
    for _, session in ipairs(list.sessions) do seen[session.session_id] = true end

    local command = { "rex", "--autostart=false", "do", a.dir .. "/update.lua", "-s", first.session_id }
    if server ~= nil then
      table.insert(command, 2, server)
      table.insert(command, 2, "-S")
    end
    local r, err = rex.exec(command, { timeout = 50 })
    if err ~= nil or not r.ok then print(os.date("%F %T"), server or "local", err or r.stderr) end
  end

  update(rex.call)
  for _, label in ipairs(rex.servers()) do update(rex.server(label).call, label) end
end

rex.after(0, tick)
rex.every(60, tick)
