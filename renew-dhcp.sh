#!/bin/bash
# renew-dhcp.sh
# SSHes into a UniFi device and forces a DHCP renew on the WAN interface.
# Called automatically by wan-watchdog.sh, or run manually anytime.

# ── Config ────────────────────────────────────────────────────────────────────
UNIFI_HOST="192.168.1.1"     # IP of your UniFi device
UNIFI_USER="root"             # SSH user (root on all UniFi OS devices)
WAN_INTERFACE="eth8"          # Your WAN interface — common values:
                              #   UDM Pro / UDM SE : eth8 or eth9
                              #   UCG-Ultra / UDR  : eth4 or eth5
                              #   GPON SFP bypass  : eth6.2
SSH_KEY="$HOME/.ssh/unifi_id_rsa"  # Path to SSH key (recommended)
# If you don't have a key set up, set SSH_KEY="" and put your password below:
SSH_PASS=""                   # Leave blank if using SSH key
# ─────────────────────────────────────────────────────────────────────────────

SSH_OPTS="-o StrictHostKeyChecking=no -o ConnectTimeout=10 -o BatchMode=yes"

run_remote() {
    if [ -n "$SSH_KEY" ] && [ -f "$SSH_KEY" ]; then
        ssh $SSH_OPTS -i "$SSH_KEY" "${UNIFI_USER}@${UNIFI_HOST}" "$1"
    elif [ -n "$SSH_PASS" ]; then
        sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 "${UNIFI_USER}@${UNIFI_HOST}" "$1"
    else
        echo "ERROR: No SSH key found at $SSH_KEY and SSH_PASS is not set."
        exit 1
    fi
}

echo "Connecting to ${UNIFI_HOST} to renew DHCP on ${WAN_INTERFACE}..."

run_remote "
    PID_FILE=/var/run/udhcpc.${WAN_INTERFACE}.pid
    if [ -f \"\$PID_FILE\" ]; then
        echo 'Sending USR1 to udhcpc (renew)...'
        kill -USR1 \$(cat \"\$PID_FILE\")
    else
        echo 'No pid file found, trying pgrep...'
        PID=\$(pgrep -f 'udhcpc.*${WAN_INTERFACE}')
        if [ -n \"\$PID\" ]; then
            kill -USR1 \$PID
        else
            echo 'udhcpc not found, falling back to dhclient...'
            dhclient -r ${WAN_INTERFACE} && sleep 2 && dhclient ${WAN_INTERFACE}
        fi
    fi
    echo 'Done.'
"

if [ $? -eq 0 ]; then
    echo "DHCP renew command sent successfully."
else
    echo "ERROR: SSH command failed. Check UNIFI_HOST, credentials, and SSH access."
    exit 1
fi
