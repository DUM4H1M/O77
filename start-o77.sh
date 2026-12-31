#!/bin/sh
# ./start-o77.sh         live server (server.jsonc)
# ./start-o77.sh local   test on this machine (server.local.jsonc)
cd "$(dirname "$0")" || exit 1
config=server.jsonc
if [ "$1" = "local" ]; then config=server.local.jsonc; shift; fi
if [ ! -f server.env ]; then echo "Copy server.env.example to server.env and fill it in first."; exit 1; fi
if [ ! -f acl.jsonc ]; then cp acl.example.jsonc acl.jsonc; fi
while IFS= read -r line || [ -n "$line" ]; do
    line=$(printf '%s' "$line" | tr -d '\r')
    case "$line" in ''|'#'*) ;; *=*) export "$line" ;; esac
done < server.env
if [ "$config" = server.jsonc ] && [ -z "$OP77_LICENSE_KEY" ]; then
    echo "OP77_LICENSE_KEY is empty in server.env. For a test without a key: ./start-o77.sh local"; exit 1
fi
exec ./Open77.Server --config "$config" --no-setup "$@"
