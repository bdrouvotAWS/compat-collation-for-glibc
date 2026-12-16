#!/bin/sh

set -eu

if [ "$#" -ne 4 ]; then
	echo "usage: $0 POSTGRES EXPECTED_MANIFEST VERSION_MAP ADDITIONAL_SYMBOLS" >&2
	exit 2
fi

postgres=$1
expected=$2
version_map=$3
additional_symbols=$4

for file in "$postgres" "$expected" "$version_map" "$additional_symbols"; do
	if [ ! -f "$file" ]; then
		echo "file not found: $file" >&2
		exit 2
	fi
done

if ! command -v readelf >/dev/null 2>&1; then
	echo "readelf is required" >&2
	exit 2
fi

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/postgres-symbols.XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM

actual="$tmpdir/actual.imports"
required="$tmpdir/required.symbols"

# Keep type, binding, visibility, symbol name, and symbol version.  --wide is
# required because a truncated symbol name would make this audit ineffective.
readelf --wide --dyn-syms "$postgres" |
	awk '$7 == "UND" && $8 != "" {
		gsub(/@@/, "@", $8)
		print $4, $5, $6, $8
	}' |
	LC_ALL=C sort -u >"$actual"

if [ -n "${SYMBOL_MANIFEST_OUT:-}" ]; then
	cp "$actual" "$SYMBOL_MANIFEST_OUT"
fi

if ! readelf --wide --dynamic "$postgres" |
	grep '(NEEDED)' |
	grep -q 'libcompatcollation'; then
	echo "$postgres does not have a DT_NEEDED entry for libcompatcollation" >&2
	exit 1
fi

if ! grep -q '@COMPATCOLL_1\.0$' "$actual"; then
	echo "$postgres does not import any symbol from COMPATCOLL_1.0" >&2
	exit 1
fi

# The map is the current contract.  The additional file names symbols that
# PostgreSQL must obtain from compatcollation even if a map update is still
# pending.  This is how a new PostgreSQL locale API becomes a failing test
# instead of silently binding to the operating-system libc.
awk '
	/^COMPATCOLL_1\.0[[:space:]]*\{/ { in_node = 1; next }
	in_node && /^[[:space:]]*global:/ { in_global = 1; next }
	in_global && /^[[:space:]]*local:/ { exit }
	in_global {
		line = $0
		sub(/[[:space:]]*;.*/, "", line)
		gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
		if (line != "")
			print line
	}
' "$version_map" >"$required"

awk '
	/^[[:space:]]*(#|$)/ { next }
	{ print $1 }
' "$additional_symbols" >>"$required"
LC_ALL=C sort -u -o "$required" "$required"

bad=$(
	awk '
		NR == FNR { required[$1] = 1; next }
		{
			symbol = $4
			at = index(symbol, "@")
			if (at == 0) {
				name = symbol
				version = ""
			} else {
				name = substr(symbol, 1, at - 1)
				version = substr(symbol, at + 1)
			}
			if ((name in required) && version != "COMPATCOLL_1.0")
				print symbol
		}
	' "$required" "$actual"
)

if [ -n "$bad" ]; then
	echo "locale-sensitive PostgreSQL imports not resolved by compatcollation:" >&2
	echo "$bad" >&2
	exit 1
fi

if ! diff -u "$expected" "$actual"; then
	echo "PostgreSQL's imported-symbol manifest changed." >&2
	echo "Review every added symbol; locale-sensitive additions must be added" >&2
	echo "to compatcollation and/or ci/additional-compat-symbols.txt." >&2
	exit 1
fi

echo "PostgreSQL symbol manifest and compatcollation bindings are valid"
