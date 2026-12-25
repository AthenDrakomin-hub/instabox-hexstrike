FROM kalilinux/kali-rolling
ENV DEBIAN_FRONTEND=noninteractive
RUN printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d && chmod +x /usr/sbin/policy-rc.d \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
    hexstrike-ai \
    nmap masscan rustscan whatweb sqlmap ffuf gobuster feroxbuster dirsearch dirb nikto wpscan nuclei \
    subfinder amass theharvester wafw00f dalfox hydra john hashcat netexec smbmap enum4linux-ng responder \
    curl jq git ca-certificates \
 && apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*
WORKDIR /opt/hexstrike
EXPOSE 8888
CMD ["hexstrike_server", "--port", "8888"]
