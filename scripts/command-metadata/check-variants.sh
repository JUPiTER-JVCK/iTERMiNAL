#!/bin/sh
# Run with bsd on macOS, and with gnu or busybox in the corresponding Linux image.
set -eu
export LC_ALL=C

profile=${1:?expected bsd, gnu or busybox}
case "$profile" in
    bsd)
        export PATH=/usr/bin:/bin
        grep_command=/usr/bin/grep
        stat_command=/usr/bin/stat
        ;;
    gnu|busybox) grep_command=grep; stat_command=stat ;;
    *) printf 'Unknown command profile %s\n' "$profile" >&2; exit 1 ;;
esac

fixtures=$(mktemp -d)
trap 'rm -f "$fixtures/input" "$fixtures/sequence" "$fixtures/stderr"; rmdir "$fixtures"' EXIT
input="$fixtures/input"
printf 'prematch\nskip\n' > "$input"
sequence="$fixtures/sequence"
printf 'skip\nprematch\nprematch\n' > "$sequence"

accepts() {
    expected=$1
    shift
    if ! actual=$("$@" 2>"$fixtures/stderr") || [ "$actual" != "$expected" ]; then
        printf '%s: expected [%s] from %s; got [%s]\n' "$profile" "$expected" "$*" "$actual" >&2
        cat "$fixtures/stderr" >&2
        exit 1
    fi
}

rejects() {
    if "$@" >/dev/null 2>"$fixtures/stderr" || [ ! -s "$fixtures/stderr" ]; then
        printf '%s: expected a failing diagnostic from %s\n' "$profile" "$*" >&2
        exit 1
    fi
}

accepts prematch "$grep_command" -x prematch "$input"
case "$profile" in
    gnu) accepts prematch "$grep_command" -P '(?<=pre)match' "$input" ;;
    bsd|busybox) rejects "$grep_command" -P '(?<=pre)match' "$input" ;;
esac

case "$profile" in
    bsd)
        accepts 14 "$stat_command" -f %z "$input"
        rejects "$stat_command" -c %s "$input"
        ;;
    gnu|busybox)
        accepts 14 "$stat_command" -c %s "$input"
        rejects "$stat_command" -f %z "$input"
        "$stat_command" -f "$input" >/dev/null
        ;;
esac

lines=$(printf 'prematch\nskip')
accepts "$lines" cat "$input"
accepts prematch head -n 1 "$input"
accepts skip tail -n 1 "$input"
accepts 2 sh -c 'count=$(wc -l < "$1") && printf "%d\n" "$count"' sh "$input"
accepts "$(printf 'prematch\nprematch\nskip')" sort "$sequence"
accepts "$(printf 'skip\nprematch')" uniq "$sequence"
accepts "$(printf 'pre\nski')" cut -c 1-3 "$input"
accepts "$(printf 'PREMATCH\nSKIP')" tr '[:lower:]' '[:upper:]' < "$input"
accepts matched sed -n 's/^prematch$/matched/p' "$input"
accepts input basename "$input"
accepts "$fixtures" dirname "$input"
accepts "$lines" tee < "$input"

case "$profile" in
    gnu|busybox) accepts prematch head -n -1 "$input" ;;
    bsd) rejects head -n -1 "$input" ;;
esac
case "$profile" in
    bsd) accepts "$(printf 'skip\nprematch')" tail -r "$input" ;;
    gnu|busybox) rejects tail -r "$input" ;;
esac
printf '%s: all command variant fixtures passed\n' "$profile"
