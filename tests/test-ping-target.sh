#!/bin/bash
# Tests for the ping target selection in Service.qml (`pingHost auto`, and a
# fixed host the tunnel does not route): the pingTarget block is pure
# JavaScript over detail(), so it is extracted and run in node.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
service="$here/../Service.qml"
pass=0 fail=0

if ! command -v node >/dev/null 2>&1; then echo "SKIP node not installed"; exit 0; fi

body="$(awk '/readonly property string pingTarget: \{/{f=1;next} f&&/^  }$/{exit} f' "$service")"

target() { # allowed dns pingHost [hasDetails]
  ALLOWED="$1" DNS="$2" HOST="${3-auto}" LOADED="${4:-1}" BODY="$body" node -e '
    const f = new Function("detail", "pingHost", "hasDetails", process.env.BODY);
    const d = { allowed: process.env.ALLOWED, dns: process.env.DNS };
    process.stdout.write(f(k => d[k] || "", process.env.HOST, process.env.LOADED === "1"));'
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
expect "dns inside a later prefix"       "10.77.30.15" "$(target '10.77.1.0/24, 10.77.30.0/24, 2a02:a465:18ba:30::/64' 10.77.30.15,2a02:a465:18ba:30::15)"
expect "out-of-range octets are no ip"   "10.8.0.1"   "$(target 10.8.0.0/24 10.8.0.300)"
expect "auto waits for the details"      ""           "$(target 10.8.0.0/24 10.8.0.53 auto 0)"
# A fixed host is probed only where the tunnel routes it (issue #9).
expect "fixed host in a full tunnel"     "9.9.9.9"    "$(target '0.0.0.0/0, ::/0' '' 9.9.9.9)"
expect "fixed host inside a prefix"      "10.8.0.7"   "$(target 10.8.0.0/24 '' 10.8.0.7)"
expect "fixed host not routed: none"     ""           "$(target 10.8.0.0/24 '' 9.9.9.9)"
expect "fixed host, ipv6-only tunnel"    ""           "$(target ::/0 '' 9.9.9.9)"
expect "hostname is used as given"       "example.com" "$(target 10.8.0.0/24 '' example.com)"
expect "ipv6 host is used as given"      "2606:4700:4700::1111" "$(target 10.8.0.0/24 '' 2606:4700:4700::1111)"
expect "fixed host waits for the details" ""          "$(target '0.0.0.0/0' '' 9.9.9.9 0)"
expect "empty pingHost: no probe"        ""           "$(target '0.0.0.0/0' '' '')"

echo "----"
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
