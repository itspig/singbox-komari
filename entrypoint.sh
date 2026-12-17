#!/bin/sh
set -eu

# === Required VLESS settings ===
: "${UUID:?UUID is required}"
PORT="${PORT:-8181}"
WSPATH="${WSPATH:-api/v3/download.getFile}"
WSPATH="$(printf '%s' "$WSPATH" | sed 's#^/*##; s#/*$##')"
MAX_EARLY_DATA="${MAX_EARLY_DATA:-2048}"

cat > /etc/sing-box/config.json <<EOF
{
  "log": { "level": "info", "timestamp": true },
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
  ]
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
