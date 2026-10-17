#!/bin/bash
# Tests for the `pingHost auto` target selection in Service.qml: the pingTarget
# block is pure JavaScript over detail(), so it is extracted and run in node.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
service="$here/../Service.qml"
pass=0 fail=0

if ! command -v node >/dev/null 2>&1; then echo "SKIP node not installed"; exit 0; fi

body="$(awk '/readonly property string pingTarget: \{/{f=1;next} f&&/^  }$/{exit} f' "$service")"

target() { # allowed dns pingHost
  ALLOWED="$1" DNS="$2" HOST="${3:-auto}" BODY="$body" node -e '
    const f = new Function("detail", "pingHost", process.env.BODY);
    const d = { allowed: process.env.ALLOWED, dns: process.env.DNS };
    process.stdout.write(f(k => d[k] || "", process.env.HOST));'
}

expect() { # name expected actual
  if [ "$2" = "$3" ]; then echo "PASS $1"; pass=$((pass+1))
  else echo "FAIL $1 (want '$2', got '$3')"; fail=$((fail+1)); fi
}

expect "dns inside allowed prefix"       "10.20.30.1" "$(target 10.20.30.0/24 10.20.30.1)"
expect "no dns: first host of prefix"    "10.8.0.1"   "$(target 10.8.0.0/24 '')"
expect "dns outside prefix is skipped"   "192.168.5.1" "$(target 192.168.5.0/24 8.8.8.8)"
expect "single allowed host"             "10.0.0.1"   "$(target 10.0.0.1/32 '')"
expect "full tunnel uses its dns"        "1.1.1.1"    "$(target '0.0.0.0/0, ::/0' 1.1.1.1)"
expect "full tunnel without dns: none"   ""           "$(target 0.0.0.0/0 '')"
expect "ipv6 only: none"                 ""           "$(target ::/0 '')"
expect "fixed pingHost is used as given" "9.9.9.9"    "$(target 10.8.0.0/24 '' 9.9.9.9)"

echo "----"
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
