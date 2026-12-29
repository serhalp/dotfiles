#!/bin/sh
# Keeps watch.lua connected to this machine's Rex server: start.sh <plugin folder> <cache folder> <token>
PATH="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS:$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin"
export PATH
exec >"$2/log" 2>&1 </dev/null
# The server may still be starting, or restarting. If it's gone for good, so is the watcher.
tries=0
while [ $tries -lt 15 ] && [ "$(cat "$2/owner")" = "$3" ]; do
  started=$(date +%s)
  rex --autostart=false "do" "$1/watch.lua" dir="$1" cache="$2" token="$3" && exit
  [ $(($(date +%s) - started)) -lt 60 ] || tries=0
  tries=$((tries + 1))
  sleep 2
done
