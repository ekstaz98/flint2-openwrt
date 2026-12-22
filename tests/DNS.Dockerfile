FROM adguard/adguardhome@sha256:3b4649c9b1488ba0f4aca57c9a054bf70af1d712d34accd061c7d6fb7e450eb5 AS agh
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends dnsmasq-base dnsutils nftables python3 iproute2 && rm -rf /var/lib/apt/lists/*
COPY --from=agh /opt/adguardhome/AdGuardHome /usr/bin/AdGuardHome
