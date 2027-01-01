#!/bin/sh
# Report the PID through a detail frame, then ignore stop and EOF.
frame='{"type":"render","revision":1,"ui":{"type":"detail","isLoading":false,"markdown":"PID '"$$"'","actions":[{"id":"greet","title":"Greet"}]}}'
printf "\\$(printf '%03o' "${#frame}")\\000\\000\\000%s" "$frame"
exec /bin/sleep 30
