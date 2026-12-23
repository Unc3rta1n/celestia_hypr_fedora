#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
    printf 'Run this script with sudo.\n' >&2
    exit 1
fi

wolf_dir=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
rule_file=/etc/udev/rules.d/72-wolf-local.rules
zone=public
interface=wlo1
lan_address=192.168.0.16
lan_subnet=192.168.0.0/24
local_zones=(docker libvirt)

if [[ $(firewall-cmd --get-zone-of-interface="$interface") != "$zone" ]] ||
   ! ip -o -4 addr show dev "$interface" | awk -v ip="$lan_address" '
       { split($4, address, "/"); if (address[1] == ip) found = 1 }
       END { exit !found }
   '; then
    printf 'Expected %s with IPv4 address %s in firewalld zone %s.\n' \
        "$interface" "$lan_address" "$zone" >&2
    exit 1
fi

udevadm verify "$wolf_dir/72-wolf-local.rules"
backup=$(mktemp -d /var/lib/wolf-host-backup.XXXXXXXX)
for config in "$rule_file" "/etc/firewalld/zones/$zone.xml" \
    /etc/firewalld/zones/docker.xml /etc/firewalld/zones/libvirt.xml; do
    if [[ -e $config ]]; then
        cp -a -- "$config" "$backup/"
    fi
done
printf 'Host configuration backup: %s\n' "$backup"

install -m 0644 -- "$wolf_dir/72-wolf-local.rules" "$rule_file"
restorecon "$rule_file"
udevadm control --reload-rules

for endpoint in 47984/tcp 47989/tcp 48010/tcp 47999/udp 48100/udp 48200/udp; do
    port_match="port port=\"${endpoint%/*}\" protocol=\"${endpoint#*/}\""
    rule="rule family=\"ipv4\" source address=\"$lan_subnet\" destination address=\"$lan_address\" $port_match accept"
    firewall-cmd --zone="$zone" --add-rich-rule="$rule"
    firewall-cmd --permanent --zone="$zone" --add-rich-rule="$rule"
    for local_zone in "${local_zones[@]}"; do
        rule="rule priority=\"-10\" $port_match drop"
        firewall-cmd --zone="$local_zone" --add-rich-rule="$rule"
        firewall-cmd --permanent --zone="$local_zone" --add-rich-rule="$rule"
    done
done
