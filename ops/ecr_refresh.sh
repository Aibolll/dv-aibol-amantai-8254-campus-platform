#!/usr/bin/env bash
# Manage the ECR pull-secret refresh on the k3s node through SSM (ops/node_exec.sh).
#   install  copy ops/node/ecr-refresh.sh + systemd service/timer to the node, enable the timer, run once
#   run      refresh now (do this before the defence / a demo)
#   status   timer schedule, last run log, Secret age (never the token)
# Usage: ops/ecr_refresh.sh install|run|status
# Exit:  non-zero if the remote command fails.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
u=dv-aibol-amantai-8254-ecr-refresh
case "${1:-}" in
  install)
    {
      echo "set -euo pipefail"
      echo "cat > /usr/local/sbin/$u <<'DV_EOF'"; cat "$here/node/ecr-refresh.sh"; echo "DV_EOF"
      echo "cat > /etc/systemd/system/$u.service <<'DV_EOF'"; cat "$here/node/$u.service"; echo "DV_EOF"
      echo "cat > /etc/systemd/system/$u.timer <<'DV_EOF'"; cat "$here/node/$u.timer"; echo "DV_EOF"
      echo "chmod 0750 /usr/local/sbin/$u; chmod 0644 /etc/systemd/system/$u.service /etc/systemd/system/$u.timer"
      echo "systemctl daemon-reload && systemctl enable --now $u.timer && systemctl start $u.service"
      echo "systemctl list-timers $u.timer --no-pager; journalctl -u $u.service -n 3 --no-pager -o cat"
    } | "$here/node_exec.sh" ;;
  run)
    echo "systemctl start $u.service && journalctl -u $u.service -n 1 --no-pager -o cat" | "$here/node_exec.sh" ;;
  status)
    "$here/node_exec.sh" <<'REMOTE' ;;
u=dv-aibol-amantai-8254-ecr-refresh
systemctl list-timers "$u.timer" --no-pager; echo
journalctl -u "$u.service" -n 4 --no-pager -o short-iso; echo
k3s kubectl -n dv-aibol-amantai-8254 get secret dv-aibol-amantai-8254-ecr \
  -o go-template='{{.metadata.name}} type={{.type}} refreshed-at={{index .metadata.annotations "dv-aibol-amantai-8254/refreshed-at"}}{{"\n"}}'
REMOTE
  *) echo "usage: $0 install|run|status" >&2; exit 64 ;;
esac
