#!/usr/bin/env bash
set -euo pipefail
unset GTP_TOKEN

cd "$(dirname "$0")/.."

fnm_version=v1.39.0
fnm_dir="$HOME/.local/share/fnm"

install_node() {
  version=$(tr -d '\n' < .nvmrc)
  if ! dpkg -s unzip libatomic1 >/dev/null 2>&1; then
    sudo apt-get update -qq
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq unzip libatomic1
  fi
  case "$(uname -m)" in
    aarch64 | arm64) asset=fnm-arm64.zip sha=4eaff58b2c5bf30d0934027572dd0b5bbb60d2a1af309230b53662d4b1d45599 ;;
    *) asset=fnm-linux.zip sha=7807664f39d39fc518da1c35ba0181e4b3267603c4b1dedeb4b5fc6ae440a224 ;;
  esac
  if [ "$("$fnm_dir/fnm" --version 2>/dev/null | awk '{print $2}')" != "${fnm_version#v}" ]; then
    tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/$asset" "https://github.com/Schniz/fnm/releases/download/$fnm_version/$asset"
    echo "$sha  $tmp/$asset" | sha256sum -c -
    mkdir -p "$fnm_dir"
    unzip -o -q "$tmp/$asset" -d "$fnm_dir"
    chmod +x "$fnm_dir/fnm"
    rm -rf "$tmp"
  fi
  export PATH="$fnm_dir:$PATH"
  fnm install "$version"
  fnm default "$version"
  for bin in node npm npx; do
    sudo ln -sf "$fnm_dir/aliases/default/bin/$bin" "/usr/local/bin/$bin"
  done
}

install_dependencies() {
  pin=$(node -p 'require("./package.json").packageManager')
  npm install --global "$pin" &&
    if [[ -x "$fnm_dir/aliases/default/bin/pnpm" ]]; then
      sudo ln -sf "$fnm_dir/aliases/default/bin/pnpm" /usr/local/bin/pnpm
    fi &&
    pnpm install --frozen-lockfile --ignore-scripts
}

case "${1:-}" in
  install)
    install_node
    export PATH="$fnm_dir/aliases/default/bin:$PATH"
    if ! install_dependencies; then
      echo "dependency setup failed; the agent can retry it in the session" >&2
    fi
    ;;
  *)
    echo "usage: setup.sh install" >&2
    exit 2
    ;;
esac
