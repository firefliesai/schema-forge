#!/usr/bin/env bash
set -eu
cd "${CLAUDE_PROJECT_DIR:-$(pwd)}"
[ -f package.json ] || exit 0
[ -z "${CI:-}" ] || exit 0
if [ ! -e node_modules ] && [ ! -L node_modules ]; then
  if [ "${CLAUDE_CODE_REMOTE:-}" = true ]; then
    if ! PNPM_CONFIG_NPMRC_AUTH_FILE=.npmrc pnpm install --frozen-lockfile --ignore-scripts; then
      echo 'Dependencies NOT ready: pnpm install failed.' >&2
      exit 1
    fi
  else
    echo 'Dependencies missing. Run PNPM_CONFIG_NPMRC_AUTH_FILE=.npmrc pnpm install --frozen-lockfile --ignore-scripts.'
  fi
fi
echo 'Verify with .agents/skills/verify-schema-forge/SKILL.md (offline first).'
