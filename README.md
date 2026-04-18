# UniFi-WAN-Watchdog
Monitors internet connectivity and automatically SSHes into your UniFi device to force a DHCP renew when the WAN goes down. No Docker required. Works on any UniFi OS device and any ISP. Includes a systemd service for automatic startup and recovery.

# UniFi WAN Watchdog

A simple shell script watchdog that monitors your internet connection and automatically forces a DHCP renew on your UniFi device when the WAN goes down. No Docker, no dependencies beyond `bash` and `ssh`.

Originally written to fix the AT&T fiber 2-week DHCP lease drop issue, but works for any UniFi device and any ISP.

---

## How It Works

1. `wan-watchdog.sh` pings `8.8.8.8` every 30 seconds
2. After 3 consecutive failed pings (~90 seconds), it decides the WAN is down
3. It calls `renew-dhcp.sh`, which SSHes into your UniFi device and sends a DHCP renew signal
4. Waits 15 seconds and checks if the WAN came back
5. Cools down for 5 minutes, then goes back to normal monitoring
6. Everything is logged to `/var/log/wan-watchdog.log`

---

## Requirements

- Any always-on Linux machine on your LAN (Raspberry Pi, NAS, old PC, etc.)
- `bash`, `ssh`, and `sshpass` installed
- SSH enabled on your UniFi device

---

## Setup

### Step 1 — Enable SSH on Your UniFi Device

In the UniFi web UI: **Settings → System → Advanced → SSH → Enable**

Note the password. You'll need it in Step 3.

---

### Step 2 — Copy the Scripts

```bash
sudo mkdir /opt/wan-watchdog
sudo cp wan-watchdog.sh renew-dhcp.sh /opt/wan-watchdog/
sudo chmod +x /opt/wan-watchdog/*.sh
```

---

### Step 3 — Configure renew-dhcp.sh

Open `/opt/wan-watchdog/renew-dhcp.sh` and edit the config block at the top:

```bash
UNIFI_HOST="192.168.1.1"   # IP address of your UniFi device
UNIFI_USER="root"           # SSH user — root on all UniFi OS devices
WAN_INTERFACE="eth8"        # Your WAN interface (see table below)
SSH_PASS="yourpassword"     # Your UniFi SSH password
```

**Finding your WAN interface** — SSH into your UniFi device and run `ip -br addr`. Look for the interface that has your public/ISP-assigned IP. Common values:

| Device               | Typical WAN Interface |
|----------------------|-----------------------|
| UDM Pro / UDM SE     | `eth8` or `eth9`      |
| UCG-Ultra            | `eth4`                |
| UDR                  | `eth4` or `eth5`      |
| GPON SFP bypass      | `eth6.2`              |

---

### Step 4 — Test the Renew Script Manually

Before setting up the watchdog, confirm the renew script actually works:

```bash
sudo bash /opt/wan-watchdog/renew-dhcp.sh
```

You should see it connect to your UniFi device and send the renew command without errors. Fix any SSH or config issues here before moving on.

---

### Step 5 — Install as a Systemd Service

Copy the service file and enable it:

```bash
sudo cp wan-watchdog.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now wan-watchdog
```

Verify it's running:

```bash
sudo systemctl status wan-watchdog
```

The service will now start automatically on every boot. If the script ever crashes, systemd will restart it within 10 seconds.

---

### Step 6 — Watch the Log

```bash
tail -f /var/log/wan-watchdog.log
```

Normal output looks like nothing — it only logs when something changes. When the WAN drops and recovers you'll see something like:

```
[2026-04-18 23:51:42] Ping failed. Consecutive failures: 1/3
[2026-04-18 23:52:12] Ping failed. Consecutive failures: 2/3
[2026-04-18 23:52:42] Ping failed. Consecutive failures: 3/3
[2026-04-18 23:52:42] WAN is down. Running renew script...
[2026-04-18 23:52:44] DHCP renew command sent successfully.
[2026-04-18 23:52:44] Waiting 15s for WAN to restore...
[2026-04-18 23:52:59] SUCCESS: WAN is back up.
[2026-04-18 23:52:59] Cooldown for 300s...
```

---

## Useful Commands

| Command | Description |
|---|---|
| `sudo systemctl status wan-watchdog` | Check if the service is running |
| `sudo systemctl restart wan-watchdog` | Restart after making config changes |
| `sudo systemctl stop wan-watchdog` | Stop the watchdog |
| `sudo systemctl disable wan-watchdog` | Remove from startup |
| `tail -f /var/log/wan-watchdog.log` | Watch the log live |
| `sudo bash /opt/wan-watchdog/renew-dhcp.sh` | Manually trigger a DHCP renew |

---

## Configuration Reference

All settings are at the top of each script.

**wan-watchdog.sh**

| Variable | Default | Description |
|---|---|---|
| `PING_TARGET` | `8.8.8.8` | IP to ping to test connectivity |
| `CHECK_INTERVAL` | `30` | Seconds between each ping |
| `FAIL_THRESHOLD` | `3` | Consecutive failures before acting |
| `RESTORE_WAIT` | `15` | Seconds to wait after renew before re-checking |
| `COOLDOWN` | `300` | Seconds to wait after a repair before resuming |

**renew-dhcp.sh**

| Variable | Default | Description |
|---|---|---|
| `UNIFI_HOST` | `192.168.1.1` | IP of your UniFi device |
| `UNIFI_USER` | `root` | SSH user |
| `WAN_INTERFACE` | `eth8` | WAN interface to renew DHCP on |
| `SSH_KEY` | `~/.ssh/unifi_id_rsa` | Path to SSH private key (preferred over password) |
| `SSH_PASS` | *(empty)* | SSH password — used if no key is configured |

---

## Optional: SSH Key Authentication

Using an SSH key instead of a password is more secure and avoids having a plaintext password in the script.

```bash
# Generate a key pair
ssh-keygen -t ed25519 -f ~/.ssh/unifi_id_rsa -N ""

# Copy the public key to your UniFi device
ssh-copy-id -i ~/.ssh/unifi_id_rsa.pub root@192.168.1.1
```

Then in `renew-dhcp.sh`, set `SSH_KEY="$HOME/.ssh/unifi_id_rsa"` and leave `SSH_PASS` empty.
