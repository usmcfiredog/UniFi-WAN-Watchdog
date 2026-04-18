#!/bin/bash
# wan-watchdog.sh
# Monitors WAN and calls renew-dhcp.sh when the connection goes down.
# Run as a systemd service or drop it in screen/tmux.

# ── Config ────────────────────────────────────────────────────────────────────
PING_TARGET="8.8.8.8"
CHECK_INTERVAL=30        # seconds between pings
FAIL_THRESHOLD=3         # consecutive failures before acting
RESTORE_WAIT=15          # seconds to wait after renew before re-checking
COOLDOWN=300             # seconds to wait after a repair before resuming

RENEW_SCRIPT="$(dirname "$0")/renew-dhcp.sh"
LOG_FILE="/var/log/wan-watchdog.log"
# ─────────────────────────────────────────────────────────────────────────────

fail_count=0

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
}

check_wan() {
    ping -c 1 -W 5 "$PING_TARGET" > /dev/null 2>&1
}

log "WAN watchdog started. Pinging $PING_TARGET every ${CHECK_INTERVAL}s."

while true; do
    if check_wan; then
        [ "$fail_count" -gt 0 ] && log "WAN is back. Resetting counter."
        fail_count=0
    else
        fail_count=$((fail_count + 1))
        log "Ping failed. Consecutive failures: ${fail_count}/${FAIL_THRESHOLD}"

        if [ "$fail_count" -ge "$FAIL_THRESHOLD" ]; then
            log "WAN is down. Running renew script..."
            bash "$RENEW_SCRIPT" 2>&1 | tee -a "$LOG_FILE"

            log "Waiting ${RESTORE_WAIT}s for WAN to restore..."
            sleep "$RESTORE_WAIT"

            if check_wan; then
                log "SUCCESS: WAN is back up."
            else
                log "WARNING: WAN still down after renew. Will keep monitoring."
            fi

            fail_count=0
            log "Cooldown for ${COOLDOWN}s..."
            sleep "$COOLDOWN"
            continue
        fi
    fi

    sleep "$CHECK_INTERVAL"
done
