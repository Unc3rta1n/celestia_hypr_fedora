#!/usr/bin/python3
"""Save the WinApps VM after its remote connections have been idle."""

import json
import logging
import re
import subprocess
import time
from pathlib import Path

VM = "win10-crop"
IDLE_SECONDS = 600
POLL_SECONDS = 10
VIRSH = ("/usr/bin/virsh", "--connect", "qemu:///system")


def virsh(*args: str) -> str:
    result = subprocess.run(
        (*VIRSH, *args), check=True, capture_output=True, text=True,
        timeout=300 if args[0] == "managedsave" else 15,
    )
    return result.stdout


def monitor(command: str) -> dict:
    request = json.dumps({"execute": command})
    response = json.loads(virsh("qemu-monitor-command", VM, request))
    if "error" in response or not isinstance(response.get("return"), dict):
        raise ValueError(f"QEMU monitor failed: {response}")
    return response["return"]


def connected() -> bool:
    spice = monitor("query-spice")
    vnc = monitor("query-vnc")
    if spice.get("channels") or vnc.get("clients"):
        return True

    leases = virsh("domifaddr", VM, "--source", "lease")
    addresses = set(re.findall(r"\b(?:\d{1,3}\.){3}\d{1,3}(?=/\d+)", leases))
    if not addresses:
        raise ValueError("No IPv4 lease for VM; cannot check RDP connections")

    # Both directions are recorded by conntrack, including forwarded connections.
    lines = Path("/proc/net/nf_conntrack").read_text().splitlines()
    for line in lines:
        fields = line.split()
        if "tcp" not in fields or "ESTABLISHED" not in fields:
            continue
        if any(f"dst={address}" in fields for address in addresses) and "dport=3389" in fields:
            return True
    return False


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    idle_since = None
    while True:
        try:
            state = virsh("domstate", VM).strip()
            if state != "running" or connected():
                idle_since = None
            elif idle_since is None:
                idle_since = time.monotonic()
            elif time.monotonic() - idle_since >= IDLE_SECONDS:
                # Recheck immediately before saving; errors always cancel the timer.
                if not connected():
                    logging.info("Saving idle VM %s", VM)
                    virsh("managedsave", VM)
                idle_since = None
        except (OSError, subprocess.SubprocessError, ValueError) as exc:
            logging.error("Cannot check or save %s: %s", VM, exc)
            idle_since = None
        time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    main()
