FROM --platform=$BUILDPLATFORM alpine:3.20 AS builder
ARG TARGETARCH
RUN apk add --no-cache curl tar

WORKDIR /dl
# sing-box (musl static build) and official komari-agent (Go static binary)
RUN set -eux; \
    SB_VER=1.14.9; \
    KA_VER=1.6.20; \
    case "$TARGETARCH" in \
      amd64) sb_arch=amd64; ka_arch=amd64 ;; \
      arm64) sb_arch=arm64; ka_arch=arm64 ;; \
      *) echo "unsupported arch: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    curl -fsSL "https://github.com/SagerNet/sing-box/releases/download/v${SB_VER}/sing-box-${SB_VER}-linux-${sb_arch}-musl.tar.gz" -o sb.tgz; \
    tar xzf sb.tgz; \
    mv "sing-box-${SB_VER}-linux-${sb_arch}-musl/sing-box" /dl/sing-box; \
    curl -fsSL "https://github.com/komari-monitor/komari-agent/releases/download/${KA_VER}/komari-agent-linux-${ka_arch}" -o /dl/komari-agent; \
    chmod +x /dl/sing-box /dl/komari-agent

FROM alpine:3.20
RUN apk add --no-cache ca-certificates tzdata \
    && mkdir -p /etc/sing-box /app

COPY --from=builder /dl/sing-box /usr/local/bin/sing-box
COPY --from=builder /dl/komari-agent /usr/local/bin/komari-agent
COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh

EXPOSE 8181
ENV PORT=8181 \
    WSPATH=api/v3/download.getFile \
    MAX_EARLY_DATA=2048 \
    DOH_URL=https://dns.google/dns-query \
    DNS_STRATEGY=ipv4_only

ENTRYPOINT ["/app/entrypoint.sh"]
