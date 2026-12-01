#!/bin/sh
# The real watcher (shell/search/watch-scripts.sh), started one second late: a change made during a restart of the watcher falls
# in the gap where no watch exists yet, on every run instead of only on a busy machine.
sleep 1
exec sh "$(dirname "$0")/search/watch-scripts.sh" "$@"
