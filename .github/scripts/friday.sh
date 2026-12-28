#!/bin/bash
# Prints the seconds until the server may change again: 0, or on Fridays from
# 10:50 to 15:00 in Berlin the time until 15:00. Ten minutes early, so that a
# deploy never ends inside the khutbah time. Tests set NOW (seconds since 1970).
now="${NOW:-$(date +%s)}"
read -r day h m s <<< "$(TZ=Europe/Berlin date -d "@$now" '+%u %H %M %S')"
sec=$((10#$h * 3600 + 10#$m * 60 + 10#$s))
if [ "$day" = 5 ] && [ $sec -ge $((10 * 3600 + 50 * 60)) ] && [ $sec -lt $((15 * 3600)) ]; then
  echo $((15 * 3600 - sec))
else
  echo 0
fi
