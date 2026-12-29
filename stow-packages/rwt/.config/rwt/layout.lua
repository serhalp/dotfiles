-- The panes of a new worktree's session: the agent, nvim to its right, and the first install below nvim.
return function(wt)
  local right = wt.pane{ "nvim" }
  if wt.created then right = rex.layout.vertical(0.8, right, wt.task{ "install-deps.sh" }) end
  return rex.layout.horizontal(0.5, wt.agent, right)
end
