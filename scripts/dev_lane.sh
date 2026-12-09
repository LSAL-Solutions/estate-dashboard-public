#!/usr/bin/env bash
# The console's hot-reload lane on the LAN: flutter run (debug, DDC) on :5185 with /api proxied to the ops
# service by web_dev_config.yaml. Usage: scripts/dev_lane.sh start|sync|reload|restart|stop|status|log
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH=/home/leoc619/.local/share/flutter/bin:$PATH
LANE=${LANE_DIR:-$HOME/console-lane}
PORT=${LANE_PORT:-5185}
HOST_IP=${LANE_HOST:-192.168.4.85}
mkdir -p "$LANE"
pid() { [ -f "$LANE/flutter.pid" ] && cat "$LANE/flutter.pid" || true; }
case "${1:-status}" in
  start)
    if [ -n "$(pid)" ] && kill -0 "$(pid)" 2>/dev/null; then echo "running pid $(pid)"; exit 0; fi
    rm -f "$LANE/in" && mkfifo "$LANE/in"
    # hold the fifo open so flutter run never sees end-of-input
    setsid nohup sleep infinity > "$LANE/in" 2>/dev/null &
    echo $! > "$LANE/holder.pid"
    setsid nohup flutter run -d web-server --web-hostname 0.0.0.0 --web-port "$PORT" --no-web-resources-cdn \
      --pid-file "$LANE/flutter.pid" --dart-define=QUANTLAY_ESTATE_URL=/api \
      --web-launch-url "http://$HOST_IP:$PORT" < "$LANE/in" >> "$LANE/lane.log" 2>&1 &
    echo "starting on http://$HOST_IP:$PORT (log $LANE/lane.log)";;
  reload) kill -USR1 "$(pid)" && echo "hot reload sent";;
  sync)
    # hot reload; when the tool rejects it (a const class lost a field, a type changed shape),
    # hot restart instead
    n=$(wc -l < "$LANE/lane.log"); kill -USR1 "$(pid)"
    for _ in $(seq 1 40); do sleep 0.5; tail -n +"$((n+1))" "$LANE/lane.log" | grep -q "Reloaded application\|rejected\|Error:" && break; done
    if tail -n +"$((n+1))" "$LANE/lane.log" | grep -q "rejected\|hot restart instead"; then kill -USR2 "$(pid)"; echo "reload rejected; hot restart sent"; else echo "hot reload applied"; fi;;
  restart) kill -USR2 "$(pid)" && echo "hot restart sent";;
  stop)
    [ -n "$(pid)" ] && kill "$(pid)" 2>/dev/null || true
    [ -f "$LANE/holder.pid" ] && kill "$(cat "$LANE/holder.pid")" 2>/dev/null || true
    rm -f "$LANE/in" "$LANE/holder.pid"; echo stopped;;
  status) if [ -n "$(pid)" ] && kill -0 "$(pid)" 2>/dev/null; then echo "running pid $(pid) on :$PORT"; else echo "not running"; fi;;
  log) tail -n "${2:-40}" "$LANE/lane.log";;
esac
