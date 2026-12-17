#!/bin/sh
set -eu

# === Required VLESS settings ===
: "${UUID:?UUID is required}"
PORT="${PORT:-8181}"
WSPATH="${WSPATH:-api/v3/download.getFile}"
WSPATH="$(printf '%s' "$WSPATH" | sed 's#^/*##; s#/*$##')"
MAX_EARLY_DATA="${MAX_EARLY_DATA:-2048}"

# === DoH resolver for outbound domain resolution ===
# Default: Google DoH. Set DOH_URL="" to disable (use system DNS via bootstrap).
# Examples:
#   https://dns.google/dns-query
#   https://dns.nextdns.io/1fffaa/Scaleway
DOH_URL="${DOH_URL:-https://dns.google/dns-query}"
DNS_STRATEGY="${DNS_STRATEGY:-ipv4_only}"   # ipv4_only / ipv6_only / prefer_ipv4 / prefer_ipv6

# sing-box 1.14 HTTPS DNS server: `server` is the HOST (no scheme), `path` is separate.
# Parse DOH_URL (https://host/path) into host + path with pure shell.
DOH_HOST=""
DOH_PATH="/dns-query"
if [ -n "$DOH_URL" ]; then
  _tmp="${DOH_URL#*://}"          # strip scheme
  DOH_HOST="${_tmp%%/*}"           # host[:port]
  case "$_tmp" in
    */*) DOH_PATH="/${_tmp#*/}" ;; # rest as path
    *)   DOH_PATH="/dns-query" ;;
  esac
  echo "[entrypoint] DoH host=${DOH_HOST} path=${DOH_PATH}" >&2
fi

DNS_BLOCK=""
if [ -n "$DOH_URL" ]; then
DNS_BLOCK="\"dns\": {
    \"servers\": [
      { \"type\": \"local\", \"tag\": \"bootstrap\" },
      { \"type\": \"https\", \"tag\": \"doh\", \"server\": \"${DOH_HOST}\", \"path\": \"${DOH_PATH}\", \"domain_resolver\": \"bootstrap\" }
    ],
    \"strategy\": \"${DNS_STRATEGY}\"
  },"
else
DNS_BLOCK="\"dns\": {
    \"servers\": [ { \"type\": \"local\", \"tag\": \"bootstrap\" } ],
    \"strategy\": \"${DNS_STRATEGY}\"
  },"
fi

ROUTE_RESOLVER=""
if [ -n "$DOH_URL" ]; then
  ROUTE_RESOLVER='"default_domain_resolver": "doh",'
fi

cat > /etc/sing-box/config.json <<EOF
{
  "log": { "level": "info", "timestamp": true },
  ${DNS_BLOCK}
  "inbounds": [{
    "type": "vless",
    "tag": "vless-in",
    "listen": "0.0.0.0",
    "listen_port": ${PORT},
    "users": [
      { "uuid": "${UUID}", "flow": "" }
    ],
    "transport": {
      "type": "ws",
      "path": "/${WSPATH}",
      "max_early_data": ${MAX_EARLY_DATA},
      "early_data_header_name": "Sec-WebSocket-Protocol"
    }
  }],
  "outbounds": [
    { "type": "direct", "tag": "direct" }
  ],
  "route": {
    ${ROUTE_RESOLVER}
    "rules": []
  }
}
EOF

echo "[entrypoint] sing-box config:" >&2
cat /etc/sing-box/config.json >&2

# Validate config before starting (fail fast on bad env)
sing-box check -c /etc/sing-box/config.json

# Start sing-box in the background; it is the proxy (traffic) process.
sing-box run -c /etc/sing-box/config.json &
SB_PID=$!
echo "[entrypoint] sing-box started pid=$SB_PID" >&2

# Start official komari-agent in the foreground when configured so its logs
# are visible and container lifetime tracks the agent. If not configured,
# just wait on sing-box.
if [ -n "${AGENT_TOKEN:-}" ] && [ -n "${AGENT_ENDPOINT:-}" ]; then
  echo "[entrypoint] starting komari-agent endpoint=${AGENT_ENDPOINT}" >&2
  # 官方 agent 自动读取 AGENT_* / HOST_PROC 等环境变量
  komari-agent &
  KA_PID=$!
  echo "[entrypoint] komari-agent started pid=$KA_PID" >&2
  # 容器生命周期跟随 sing-box（代理是主进程）；sing-box 退出则一并结束 agent
  wait "$SB_PID"
  kill "$KA_PID" 2>/dev/null || true
else
  echo "[entrypoint] AGENT_TOKEN/AGENT_ENDPOINT not set; komari-agent disabled" >&2
  wait "$SB_PID"
fi
