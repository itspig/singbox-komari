# sing-box + 官方 komari-agent 一体镜像

把 **sing-box 1.14.9**（Go，VLESS+WS 服务端）和 **官方 komari-agent 1.6.20**（Go）打进一个 Alpine 镜像，用于 Scaleway Serverless Containers（也适用于普通 Docker）。

## 为什么

Node.js 版 node-ws 在 70mvCPU 的极小配额下 V8/GC 突发频繁触发 CPU throttling（实测 ~40%），表现为速度慢/卡顿。Go 静态二进制无 JIT/GC 突发、启动快、内存低，代理转发更稳。

## 镜像

`ghcr.io/itspig/singbox-komari:latest`（linux/amd64 + linux/arm64）

## 环境变量

| 变量 | 必填 | 默认 | 说明 |
| --- | --- | --- | --- |
| `UUID` | ✅ | — | VLESS UUID（与你的客户端一致） |
| `PORT` | | 8181 | 监听端口（Scaleway 注入） |
| `WSPATH` | | `api/v3/download.getFile` | WS 路径，不带 `/` |
| `MAX_EARLY_DATA` | | 2048 | early data 字节数 |
| `DOH_URL` | | `https://dns.google/dns-query` | 服务端出站域名的 DoH 解析器（RFC 8484）；设为空字符串则改用系统 DNS |
| `DNS_STRATEGY` | | `ipv4_only` | DNS 策略：`ipv4_only` / `ipv6_only` / `prefer_ipv4` / `prefer_ipv6` |
| `AGENT_ENDPOINT` | | — | Komari 面板地址（如 `https://komari.example.com`）；留空则不启动 agent |
| `AGENT_TOKEN` | | — | Komari 节点 token |
| `AGENT_INTERVAL` | | 官方默认 | 上报间隔（秒） |
| `AGENT_DISABLE_WEB_SSH` | | false | `true` 禁用 exec/terminal/file |
| `AGENT_DISK_TOTAL` | | — | 官方磁盘总量覆盖（如 `1G`），解决 virtiofs 磁盘显示问题 |
| `AGENT_CUSTOM_IPV4` | | — | 手动指定上报 IPv4 |
| `HOST_PROC` | | — | 宿主机 /proc 挂载点（一般容器不用） |

> 官方 agent 全部 `AGENT_*` 环境变量见 [komari-agent](https://github.com/komari-monitor/komari-agent)。

## Scaleway 部署要点

- Image URL: `ghcr.io/itspig/singbox-komari:latest`
- Port: 8181，`protocol=http1`，`https-connections-only=true`
- **timeout=3600s**（默认 300s 会掐断 WS）
- min-scale=1 / max-scale=1；128MB / 70mvCPU
- `sandbox=v1`（Go 二进制兼容性好）

## 客户端配置（不变）

```json
{
  "type": "vless",
  "server": "fr.220331.xyz",
  "server_port": 443,
  "uuid": "<你的UUID>",
  "tls": { "enabled": true },
  "packet_encoding": "xudp",
  "transport": {
    "type": "ws",
    "path": "/api/v3/download.getFile",
    "max_early_data": 2048,
    "early_data_header_name": "Sec-WebSocket-Protocol"
  }
}
```

UUID / path 与原 node-ws 节点保持一致即可平滑切换。sing-box 服务端原生支持 VLESS command=1(TCP)/2(UDP)/3(XUDP)，无需额外配置。

## 许可证

sing-box (GPL-3.0) 与 komari-agent (MIT) 均为上游原样二进制，见各自仓库。
