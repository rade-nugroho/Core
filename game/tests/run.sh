#!/bin/bash
# Runs every test in parallel, each with its own save folder so real saves are never touched.
# Each test is stopped after 90 seconds.
# tests/run.sh 12 also plays 12 more worlds, six at a time.
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
pids=()
godot --headless --path . --import > /dev/null 2>&1

run() {
	local name=$1 script=$2
	mkdir -p "$out/home/$name"
	HOME="$out/home/$name" godot --headless --fixed-fps 60 --path . -s "tests/$script.gd" > "$out/$name.log" 2>&1 &
	local pid=$!
	( sleep 90; kill "$pid" 2> /dev/null && echo "GAGAL: $name melewati 90 detik" >> "$out/$name.log" ) > /dev/null 2>&1 &
	local guard=$!
	disown "$guard"
	wait "$pid"
	local result=$?
	pkill -P "$guard" 2> /dev/null; kill "$guard" 2> /dev/null
	grep -q "SCRIPT ERROR" "$out/$name.log" && result=1
	return $result
}

run story story_test & pids+=($!)
run systems systems & pids+=($!)
BOT_SEED=1 BOT_HABIT=0,0,0,0,0,0 run route_a playthrough & pids+=($!)
BOT_SEED=2 BOT_HABIT=1,1,1,1,1,1 run route_b playthrough & pids+=($!)
BOT_SEED=3 BOT_HABIT=2,2,2,2,2,2 run route_c playthrough & pids+=($!)
BOT_SEED=4 BOT_HABIT=0,1,2,2,1,0 BOT_WARDEN=1 run route_d playthrough & pids+=($!)

failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
for ((first = 11; first < 11 + ${1:-0}; first += 6)); do
	pids=()
	for ((seed = first; seed < first + 6 && seed < 11 + $1; seed++)); do
		BOT_SEED=$seed BOT_HABIT=$((seed % 3)),$((seed / 3 % 3)),$((seed / 9 % 3)) run "seed_$seed" playthrough & pids+=($!)
	done
	for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
done
grep -E "darah|TAMAT|LULUS|GAGAL|MACET|SCRIPT ERROR|GDScript::" "$out"/*.log | sed "s|$out/||"
rm -rf "$out"
if [ $failed = 0 ]; then echo "SEMUA LULUS"; else echo "ADA YANG GAGAL"; fi
exit $failed
