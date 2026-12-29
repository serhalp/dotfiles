# last-session

Jump back to the session you were just in. Press it again to return.

It's `alt+tab` for Rex sessions, and it works between your Mac and remote machines. Rex's own _back_ steps through every
pane you've visited, so it can take several presses to leave a session.

## Setup

Copy this folder to `~/.config/rex/last-session`, then add to `~/.config/rex/init.lua`:

```lua
require("last-session")
rex.bind("ctrl+b>tab", "last_session")
```
