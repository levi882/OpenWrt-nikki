#!/bin/sh
# Used by both the profile test and procd respawns after a dashboard upgrade.
set -eu
core=/usr/bin/mihomo
state=/etc/nikki/core-guard
profile=/etc/nikki/run/config.yaml
prev=
test_only=0
for arg in "$@"; do
	if [ "$prev" = -f ]; then profile=$arg; fi
	if [ "$arg" = -t ]; then test_only=1; fi
	prev=$arg
done
if ! yq -e '[."proxy-groups"[] | select(.type=="smart")] | length>0' "$profile" >/dev/null 2>&1; then
	exec "$core" "$@"
fi

umask 077
mkdir -p "$state"
chmod 700 "$state"
digest() {
	sha256sum "$1" | cut -d ' ' -f 1
}
valid() {
	[ -n "$1" ] && [ -x "$2" ] && [ "$(digest "$2")" = "$1" ]
}
saved=$(cat "$state/sha256" 2>/dev/null || :)
if valid "$saved" "$core" && valid "$saved" "$state/backup"; then
	exec "$core" "$@"
fi
if report=$("$core" "$@" -t 2>&1); then
	# Never promote a core solely because its version string matches.
	hash=$(digest "$core")
	if cp -p "$core" "$state/backup.$$" && valid "$hash" "$state/backup.$$"; then
		printf '%s\n' "$hash" > "$state/sha256.$$"
		mv "$state/backup.$$" "$state/backup"
		mv "$state/sha256.$$" "$state/sha256"
	else
		logger -t nikki-core-guard 'Could not save Smart core backup'
		rm -f "$state/backup.$$"
	fi
	if [ "$test_only" = 1 ]; then printf '%s\n' "$report"; exit 0; fi
	exec "$core" "$@"
fi
case "$report" in
	*'unsupported type: smart'*)
		if valid "$saved" "$state/backup"; then
			# The updater replaces its own executable. Keep the backup separate.
			if ! valid "$saved" "$state/mihomo"; then
				cp -p "$state/backup" "$state/rescue.$$"
				mv "$state/rescue.$$" "$state/mihomo"
			fi
			logger -t nikki-core-guard 'Installed core lacks Smart support. Using saved Smart core.'
			exec "$state/mihomo" "$@"
		fi
		;;
esac
printf '%s\n' "$report" >&2
exit 1
