-- last-session: toggle between the last two sessions, like tmux's last-window but across hosts.
--
--   require("last-session")
--   rex.bind("ctrl+b>tab", "last_session")

-- Unlike client.navigate.back, this skips panes in the same session and returns when repeated.
rex.action{
  name  = "last_session",
  title = "Last Session",
  run   = function(ctx)
    -- Each host has its own history. rex.call goes to the host of the session showing, so that one is asked first.
    local calls = { rex.call }
    for _, label in ipairs(rex.servers()) do calls[#calls + 1] = rex.server(label).call end
    for _, call in ipairs(calls) do
      local last = call("focus_history.reverse", { not_session_id = ctx.session_id })
      if last and last.reversed and last.session_id then
        rex.exec{ "/usr/bin/open", "rex://session/" .. last.session_id }
        return
      end
    end
  end,
}
