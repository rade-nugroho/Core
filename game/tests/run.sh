#!/bin/bash
# Runs the story test and four full playthroughs in parallel, each with its own save folder.
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
pids=()
godot --headless --path . --import > /dev/null 2>&1
godot --headless --path . -s tests/story_test.gd > "$out/story" 2>&1 & pids+=($!)
bot() {
	mkdir -p "$out/home$1"
	HOME="$out/home$1" BOT_SEED=$1 BOT_HABIT=$2 BOT_WARDEN=$3 \
		godot --headless --fixed-fps 60 --path . -s tests/playthrough.gd > "$out/bot$1" 2>&1
}
bot 1 0,0,0,0,0,0 0 & pids+=($!)
bot 2 1,1,1,1,1,1 0 & pids+=($!)
bot 3 2,2,2,2,2,2 0 & pids+=($!)
bot 4 0,1,2,2,1,0 1 & pids+=($!)
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
grep -qs "SCRIPT ERROR" "$out"/* && failed=1
grep -hsE "TAMAT|LULUS|GAGAL|ERROR|permainan|at: " "$out"/* | sort | uniq -c | head -40
rm -rf "$out"
[ $failed = 0 ] && echo "SEMUA LULUS" || echo "ADA YANG GAGAL"
exit $failed
