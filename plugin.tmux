# Collector erst starten, wenn ein Client angehängt ist (dann existiert eine Session)
# Der Collector selbst sorgt per PID-File dafür, dass nur eine Instanz läuft.

set-hook -g client-attached 'run-shell -b "$HOME/.config/tmux/plugins/tmux-cpu-ram-collector/scripts/collector.sh"'

