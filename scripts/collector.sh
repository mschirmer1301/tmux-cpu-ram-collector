#!/usr/bin/env sh
# Minimaler CPU/RAM-Collector für tmux (macOS & Linux)
# Publiziert @cpu_percentage und @mem_percentage

# --- robuste Defaults / Umgebungen ---
PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
TMUX_BIN="$(command -v tmux || echo tmux)"

# Intervall aus tmux-Option lesen (falls nicht gesetzt, 2s)
INTERVAL="$($TMUX_BIN show -gv @cpu_ram_inline_interval 2>/dev/null)"
[ -z "$INTERVAL" ] && INTERVAL=2

PIDFILE="${TMPDIR:-/tmp}/tmux-cpu-ram-inline.$USER.pid"

# Nur eine Instanz laufen lassen
if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  exit 0
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT INT HUP TERM

while :; do
  OS="$(uname 2>/dev/null || echo Unknown)"
  if [ "$OS" = "Darwin" ]; then
    # --- RAM macOS ---
    PAGESIZE="$(sysctl -n hw.pagesize 2>/dev/null || echo 4096)"
    ram="$(
      vm_stat 2>/dev/null | awk -v ps="$PAGESIZE" '
        /Pages free/        {f=$3}
        /Pages inactive/    {i=$3}
        /Pages speculative/ {s=$3}
        /Pages active/      {a=$3}
        /Pages wired/       {w=$NF}
        END {
          gsub("\\.", "", f); gsub("\\.", "", i); gsub("\\.", "", s); gsub("\\.", "", a); gsub("\\.", "", w);
          used=(a+i+s+w)*ps; total=used + f*ps;
          if (total>0) printf("%d", (used*100/total)); else print 0;
        }'
    )"
    # --- CPU macOS ---
    CORES="$(sysctl -n hw.ncpu 2>/dev/null || echo 1)"
    CPU_SUM="$(ps -A -o %cpu 2>/dev/null | awk '{s+=$1} END {printf("%d", (s>0)?s:0)}')"
    cpu=$(( CPU_SUM / CORES ))
    [ "$cpu" -gt 100 ] && cpu=100
    [ "$cpu" -lt 0 ] && cpu=0
  else
    # --- RAM Linux ---
    ram="$(awk '
      /MemTotal:/     {t=$2}
      /MemAvailable:/ {a=$2}
      END { if (t>0) printf("%d", 100*(t-a)/t); else print 0; }' /proc/meminfo 2>/dev/null)"
    [ -z "$ram" ] && ram=0

    # --- CPU Linux (Delta über /proc/stat) ---
    if [ -r /proc/stat ]; then
      read _ u1 n1 s1 i1 rest < /proc/stat
      tot1=$((u1+n1+s1+i1))
      sleep 0.3
      read _ u2 n2 s2 i2 rest < /proc/stat
      tot2=$((u2+n2+s2+i2))
      idle=$((i2-i1)); tot=$((tot2-tot1))
      cpu=$([ "$tot" -gt 0 ] && echo $(( (100*(tot-idle))/tot )) || echo 0)
    else
      cpu="$(LC_ALL=C top -bn1 2>/dev/null | awk '/Cpu\(s\)/{printf("%d", 100-$8)}')"
      [ -z "$cpu" ] && cpu=0
    fi
  fi

  # Optionen in tmux veröffentlichen (ohne %)
  $TMUX_BIN set-option -gq @cpu_percentage "$cpu"
  $TMUX_BIN set-option -gq @mem_percentage "$ram"

  sleep "$INTERVAL" || sleep 2
done

