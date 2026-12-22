FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends nginx samba smbclient curl nftables iproute2 python3 && rm -rf /var/lib/apt/lists/*
