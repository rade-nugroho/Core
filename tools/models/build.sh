#!/bin/bash
# Rebuilds every model in game/models. Needs Blender. Takes about a minute.
# build.sh head jacket  rebuilds only those. "head" also makes the hair.
cd "$(dirname "$0")" || exit 1
blender=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}
out=$PWD/../../game/models
mkdir -p "$out"
all=(head jacket coat umbrella long hood soldier hollow)
kinds=("$@"); [ $# = 0 ] && kinds=("${all[@]}")
logs=$(mktemp -d)
for kind in "${kinds[@]}"; do
	if [ "$kind" = head ]; then
		{ "$blender" -b --factory-startup -P head.py -- "$out" && "$blender" -b --factory-startup -P hair.py -- "$out"; } > "$logs/$kind" 2>&1 &
	else
		"$blender" -b --factory-startup -P outfits.py -- "$kind" "$out" > "$logs/$kind" 2>&1 &
	fi
done
wait
failed=0
for kind in "${kinds[@]}"; do grep -h "^DONE" "$logs/$kind" || { failed=1; echo "FAILED: $kind"; grep -vE "^Fra" "$logs/$kind" | tail -12; }; done
rm -r "$logs"
exit $failed
