#!/usr/bin/env bash
set -eu
hook=$(cd "$(dirname "$0")" && pwd)/session-start.sh
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/bin" "$fixture/project"
printf '{}\n' > "$fixture/project/package.json"
printf '#!/bin/sh\nprintf "%%s %%s" "$PNPM_CONFIG_NPMRC_AUTH_FILE" "$*" > "$PNPM_CALL"\nexit "${PNPM_EXIT:-0}"\n' > "$fixture/bin/pnpm"
chmod +x "$fixture/bin/pnpm"
export PATH="$fixture/bin:$PATH" CLAUDE_PROJECT_DIR="$fixture/project" PNPM_CALL="$fixture/call" CI=
CLAUDE_CODE_REMOTE=false bash "$hook" > "$fixture/out"
test ! -e "$PNPM_CALL"
node -e 'if (!require("fs").readFileSync(process.argv[1], "utf8").includes("Dependencies missing")) process.exit(1)' "$fixture/out"
CLAUDE_CODE_REMOTE=true bash "$hook" > /dev/null
test "$(cat "$PNPM_CALL")" = '.npmrc install --frozen-lockfile --ignore-scripts'
rm "$PNPM_CALL"
mkdir "$fixture/project/node_modules"
CLAUDE_CODE_REMOTE=true bash "$hook" > /dev/null
test "$(cat "$PNPM_CALL")" = '.npmrc install --frozen-lockfile --ignore-scripts'
rm "$PNPM_CALL"
mkdir "$fixture/project/node_modules/.bin"
ln -s "$fixture/bin/pnpm" "$fixture/project/node_modules/.bin/oxfmt"
CLAUDE_CODE_REMOTE=true bash "$hook" > /dev/null
test ! -e "$PNPM_CALL"
rm "$fixture/project/node_modules/.bin/oxfmt"
rmdir "$fixture/project/node_modules/.bin" "$fixture/project/node_modules"
CI=true CLAUDE_CODE_REMOTE=true bash "$hook"
test ! -e "$PNPM_CALL"
if PNPM_EXIT=1 CLAUDE_CODE_REMOTE=true bash "$hook" > "$fixture/out" 2>&1; then exit 1; fi
node -e 'if (!require("fs").readFileSync(process.argv[1], "utf8").includes("NOT ready")) process.exit(1)' "$fixture/out"
rm "$PNPM_CALL"
ln -s "$fixture/missing" "$fixture/project/node_modules"
CLAUDE_CODE_REMOTE=true bash "$hook" > /dev/null
test "$(cat "$PNPM_CALL")" = '.npmrc install --frozen-lockfile --ignore-scripts'
echo 'session-start self-test passed'
