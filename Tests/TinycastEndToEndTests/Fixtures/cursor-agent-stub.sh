#!/bin/sh
# Answers what Tinycast asks of the Cursor command to list its models, and nothing else.
case "$1" in
--version) echo 1.0.0 ;;
status) echo '{"loggedIn":true}' ;;
--list-models) echo 'sketch-1 - Sketch One' ;;
*) exit 1 ;;
esac
