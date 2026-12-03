#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

fnm_version=v1.39.0
fnm_dir="$HOME/.local/share/fnm"
health_url=http://codex-ff.staging.ff.local/health

install_warp() {
  command -v warp-cli >/dev/null && return
  curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg |
    sudo gpg --yes --dearmor -o /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
  codename=$(sed -n 's/^VERSION_CODENAME=//p' /etc/os-release)
  echo "deb [signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ $codename main" |
    sudo tee /etc/apt/sources.list.d/cloudflare-client.list >/dev/null
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold cloudflare-warp
}

node_version() {
  for f in .nvmrc .node-version; do
    if [ -s "$f" ]; then tr -d 'v \n' <"$f"; return; fi
  done
  sed -n 's/.*"node": *"[^0-9]*\([0-9][0-9.]*\).*/\1/p' package.json 2>/dev/null | head -n 1
}

install_node() {
  version=$(node_version)
  [ -n "$version" ] || return 0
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

install_deps() {
  [ -f package.json ] || return 0
  manager=$(sed -n 's/.*"packageManager": *"\([a-z]*@[0-9][^"+]*\).*/\1/p' package.json)
  if [ -f package-lock.json ]; then
    npm ci
  elif [ -f pnpm-lock.yaml ]; then
    npx --yes "${manager:-pnpm}" install --frozen-lockfile
  elif [ -f yarn.lock ]; then
    npx --yes "${manager:-yarn}" install --frozen-lockfile
  fi
}

start_warp() {
  if [ -z "${CF_WARP_CLIENT_ID:-}" ] || [ -z "${CF_WARP_CLIENT_SECRET:-}" ]; then
    echo "CF_WARP_CLIENT_ID/CF_WARP_CLIENT_SECRET not set; no staging network" >&2
    return 0
  fi
  install_warp
  sudo install -d -m 0755 /var/lib/cloudflare-warp
  printf '<dict><key>organization</key><string>firefliesai</string><key>auth_client_id</key><string>%s</string><key>auth_client_secret</key><string>%s</string><key>service_mode</key><string>warp</string><key>auto_connect</key><integer>1</integer></dict>' \
    "$CF_WARP_CLIENT_ID" "$CF_WARP_CLIENT_SECRET" | sudo tee /var/lib/cloudflare-warp/mdm.xml >/dev/null
  sudo chmod 0600 /var/lib/cloudflare-warp/mdm.xml
  pgrep -x warp-svc >/dev/null || sudo sh -c 'nohup warp-svc >/var/log/warp-svc.log 2>&1 &'
  for _ in $(seq 1 40); do
    warp-cli --accept-tos connect >/dev/null 2>&1 || true
    if curl -fsS -o /dev/null -m 5 "$health_url"; then
      echo "staging reachable through WARP"
      return 0
    fi
    sleep 3
  done
  echo "WARP did not reach staging; running without staging network" >&2
  warp-cli --accept-tos status >&2 || true
}

case "${1:-}" in
  install)
    install_warp
    install_node
    install_deps || echo "dependency install failed; the agent can retry it in the session" >&2
    ;;
  start) start_warp ;;
  *)
    echo "usage: setup.sh install|start" >&2
    exit 2
    ;;
esac
