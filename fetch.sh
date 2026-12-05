#!/bin/sh
# angelOS VPN: robust subscription download.
#
# Some providers (Fortuna) publish several A-records where one address can be dead or fail
# TLS. A single curl picks one address and gives up, so the list randomly comes up empty.
# Here we resolve every IPv4 address and try each in turn, twice, until one returns a body.
#
# Progress goes to stderr, one line per step, so the UI can show what is happening:
#   angelos-fetch resolve          resolving the host name
#   angelos-fetch try <i> <n>      trying address i of n
#
# Usage: fetch.sh <url> <headers-file> [hwid] [user-agent]
#   stdout = subscription body, exit 0 on success.

url="$1"
hdr="$2"
hw="$3"
agent="${4:-v2rayNG/1.8.5}"
[ -n "$url" ] || exit 2
# http(s) only. curl also services file://, dict://, gopher:// and friends, and this script
# writes whatever comes back into the subscription cache — so an unchecked URL would be a
# local file read primitive.
case "$url" in
    http://*|https://*) ;;
    *) echo "angelos-fetch unsupported URL scheme" >&2; exit 2 ;;
esac

host=$(printf '%s' "$url" | sed -E 's#^[a-zA-Z]+://([^/:]+).*#\1#')
port=$(printf '%s' "$url" | sed -nE 's#^[a-zA-Z]+://[^/:]+:([0-9]+).*#\1#p')
# The default port depends on the scheme. Hardcoding 443 meant an http:// subscription without
# an explicit port got `--resolve host:443:addr`, which never matches — so curl silently fell
# back to its own resolution and the whole A-record walkthrough this script exists for did
# nothing at all for plain HTTP, with nothing to say so.
if [ -z "$port" ]; then
    case "$url" in
        https://*) port=443 ;;
        http://*)  port=80 ;;
    esac
fi

echo "angelos-fetch resolve" >&2
ips=$(getent ahostsv4 "$host" 2>/dev/null | awk '{print $1}' | sort -u)
[ -n "$ips" ] || ips=$(getent hosts "$host" 2>/dev/null | awk '{print $1}' | sort -u)
[ -n "$ips" ] || ips=auto
total=$(printf '%s\n' $ips | grep -c .)
[ "$total" -gt 0 ] || total=1

# Buffer each response separately so a failed transfer cannot prefix the next
# attempt's body with a fragment of YAML or JSON.
body=$(mktemp) || exit 2
trap 'rm -f -- "$body"' EXIT
trap 'exit 1' HUP INT TERM

fetch_ip() {
    addr="$1"
    set --
    if [ "$addr" != auto ]; then
        case "$addr" in *:*) addr="[$addr]" ;; esac
        set -- --resolve "$host:$port:$addr"
    fi
    if [ -n "$hw" ]; then
        set -- "$@" -H "X-HWID: $hw"
    fi
    status=$(curl -fsL --proto-redir =http,https --connect-timeout 8 --max-time 40 \
        -A "$agent" "$@" -D "$hdr" -o "$body" -w '%{http_code}' -- "$url")
    curl_code=$?
    if [ "$curl_code" -eq 0 ]; then
        cat -- "$body"
        return $?
    fi
    case "$status" in
        [45][0-9][0-9]) http_error="$status" ;;
    esac
    return "$curl_code"
}

round=0
while [ "$round" -lt 2 ]; do
    i=0
    for ip in $ips; do
        i=$((i + 1))
        echo "angelos-fetch try $i $total" >&2
        if fetch_ip "$ip"; then
            exit 0
        fi
    done
    round=$((round + 1))
done
if [ -n "$http_error" ]; then
    echo "HTTP $http_error" >&2
else
    echo "curl $curl_code" >&2
fi
exit 1
