#!/bin/bash
# smart-dns-ir: DNS Auto-Updater
# Benchmarks 60+ DNS servers, picks the top 10, writes /etc/dnsmasq.conf.
# Preserves manual overrides in the MANUAL-BEGIN/MANUAL-END block.
# Installed to /usr/local/bin/smart-dns-ir-update by install.sh.
# Runs daily via cron.

DNS_SERVERS=(
    "8.8.8.8" "8.8.4.4" "1.1.1.1" "1.0.0.1"
    "178.22.122.100" "185.51.200.2" "178.22.122.101" "185.51.200.1"
    "172.29.2.100" "172.29.0.100"
    "10.202.10.202" "10.202.10.102" "78.157.42.100" "78.157.42.101"
    "10.202.10.10" "10.202.10.11" "185.55.226.26" "185.55.225.25"
    "77.77.77.77" "77.77.77.78"
    "85.15.1.14" "85.15.1.15" "94.182.39.201" "94.182.39.228" "94.182.39.238"
    "2.188.21.90" "2.188.21.100" "2.188.21.120" "2.188.21.190"
    "2.188.21.230" "2.188.21.240" "2.189.44.44" "2.188.21.130" "2.188.21.131" "2.188.21.132"
    "217.218.155.155" "217.218.127.127" "5.200.200.200"
    "217.219.72.194" "2.185.239.133" "2.185.239.134" "2.185.239.135"
    "2.185.239.136" "2.185.239.137" "2.185.239.138" "2.185.239.139"
    "185.98.113.113" "185.98.114.114" "95.38.15.205"
    "194.225.152.12" "194.225.152.10" "194.225.152.13"
    "193.151.128.100" "193.151.128.200" "81.91.144.116" "185.51.200.4"
    "193.189.123.2" "193.189.122.83" "194.225.70.83"
    "5.202.100.100" "5.202.100.101" "185.243.50.1" "185.243.50.30"
    "193.186.32.32" "208.67.220.200" "208.67.222.222"
    "74.82.42.42" "91.239.100.100" "89.223.43.71"
)

DOMAINS=(
    "google.com" "github.com" "gitlab.com" "docker.com"
    "developer.apple.com" "android.com" "epicgames.com" "oracle.com"
    "tgju.org" "aparat.com" "digikala.com" "varzesh3.com" "torob.com"
    "shaparak.ir" "sep.shaparak.ir"
    "digiato.com" "isna.ir" "irna.ir" "zoomit.ir" "zarebin.ir"
    "gateway.zibal.ir" "zibal.ir" "web.bale.ai"
    "eitaa.com" "web.eitaa.com" "quera.ir" "quera.org" "ramzinex.com" "cdn.ir"
    "matrix.org"
)

CONF=/etc/dnsmasq.conf
TMP_DIR=$(mktemp -d)
# The new config is built next to the live one (same filesystem, so the final
# mv is atomic) and only swapped in once dnsmasq accepts it.
NEW_CONF=""
PREV_CONF="${CONF}.prev"
trap 'rm -rf "$TMP_DIR"; [[ -n "$NEW_CONF" ]] && rm -f "$NEW_CONF"' EXIT

# Upstreams hosted outside Iran — unreachable during international blackouts,
# so they can't serve as the domestic .ir fallback.
GLOBAL_SERVERS=" 8.8.8.8 8.8.4.4 1.1.1.1 1.0.0.1 208.67.220.200 208.67.222.222 74.82.42.42 "

test_dns() {
    local dns=$1
    local success_count=0
    local total_time=0
    local failed_domains=""

    for domain in "${DOMAINS[@]}"; do
        result=$(dig @"$dns" "$domain" A +noall +answer +stats +time=2 +tries=1 2>/dev/null)
        ips=$(echo "$result" | grep -v '^;' | grep -oE '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b')

        if [[ -n "$ips" ]] && ! echo "$ips" | grep -qE '^10\.10\.'; then
            ((success_count++))
            q_time=$(echo "$result" | grep "Query time:" | awk '{print $4}')
            if [[ -n "$q_time" && "$q_time" =~ ^[0-9]+$ ]]; then
                total_time=$((total_time + q_time))
            fi
        else
            failed_domains+="$domain,"
        fi
    done

    failed_domains=${failed_domains%,}
    local avg_time=9999
    if [[ $success_count -gt 0 ]]; then
        avg_time=$((total_time / success_count))
    fi
    echo "$success_count $avg_time $failed_domains" > "$TMP_DIR/$dns"
}

for dns in "${DNS_SERVERS[@]}"; do test_dns "$dns" & done
wait

declare -A results
for dns in "${DNS_SERVERS[@]}"; do
    if [[ -f "$TMP_DIR/$dns" ]]; then
        results["$dns"]=$(cat "$TMP_DIR/$dns")
    else
        results["$dns"]="0 9999 ALL_FAILED"
    fi
done
rm -rf "$TMP_DIR"

echo "================================================================================"
echo " Top 15 DNS Servers (by domain support, then latency):"
echo "================================================================================"

provider_of() {
    case $1 in
        "8.8.8.8"|"8.8.4.4") echo "Google" ;;
        "1.1.1.1"|"1.0.0.1") echo "Cloudflare" ;;
        "178.22.122.101"|"185.51.200.1") echo "Shecan Pro" ;;
        "178.22.122.100"|"185.51.200.2") echo "Shecan Normal" ;;
        "172.29.2.100"|"172.29.0.100") echo "HostIran" ;;
        "10.202.10.202"|"10.202.10.102") echo "403.online" ;;
        "78.157.42.100"|"78.157.42.101") echo "Electro" ;;
        "10.202.10.10"|"10.202.10.11") echo "Radar Game" ;;
        "185.55.226.26"|"185.55.225.25") echo "Begzar" ;;
        "77.77.77.77"|"77.77.77.78") echo "3dns" ;;
        "85.15.1.14"|"85.15.1.15"|"94.182.39."*) echo "Shatel" ;;
        "217.218.155.155"|"217.218.127.127"|"2.189.44.44"|"2.188.21."*) echo "TIC" ;;
        "5.200.200.200") echo "Mokhaberat" ;;
        "217.219.72.194"|"2.185.239."*) echo "Mokhaberat AZ" ;;
        "185.98.113.113"|"185.98.114.114") echo "Asiatech" ;;
        "95.38.15.205") echo "Fanava" ;;
        "194.225.152.12"|"194.225.152."*) echo "IPM" ;;
        "193.151.128.100"|"193.151.128.200") echo "Derak Cloud" ;;
        "81.91.144.116") echo "Faradadeh" ;;
        "185.51.200.4") echo "Amirkabir" ;;
        "193.189.123.2"|"193.189.122.83"|"194.225.70.83") echo "IRNIC" ;;
        "5.202.100.100"|"5.202.100.101") echo "Pishgaman" ;;
        "185.243.50.1"|"185.243.50.30") echo "Toloe Rayaneh" ;;
        "193.186.32.32") echo "Bertina" ;;
        "208.67.220.200"|"208.67.222.222") echo "OpenDNS" ;;
        "74.82.42.42") echo "HE" ;;
        "91.239.100.100"|"89.223.43.71") echo "Rightel" ;;
        *) echo "Unknown" ;;
    esac
}

rank=1
TOP_TEN=""
RANKED_TEN=""
DOMESTIC_FALLBACK=""
declare -A PROVIDER_PICKS

while read -r dns score latency failed_list; do
    provider=$(provider_of "$dns")

    if [[ $rank -le 10 ]]; then
        RANKED_TEN+="$dns "
    fi

    # Cap at 2 IPs per provider so one provider going bad overnight
    # can't take out most of the upstream set at once.
    if [[ $(wc -w <<< "$TOP_TEN") -lt 10 && $score -gt 0 ]] \
        && [[ ${PROVIDER_PICKS[$provider]:-0} -lt 2 ]]; then
        TOP_TEN+="$dns "
        PROVIDER_PICKS[$provider]=$(( ${PROVIDER_PICKS[$provider]:-0} + 1 ))
    fi

    if [[ $(wc -w <<< "$DOMESTIC_FALLBACK") -lt 2 && $score -gt 0 ]] \
        && [[ "$GLOBAL_SERVERS" != *" $dns "* ]]; then
        DOMESTIC_FALLBACK+="$dns "
    fi

    if [[ $rank -le 15 ]]; then
        name="$provider"

        [[ "$latency" == "9999" ]] && lat_display="N/A" || lat_display="${latency} ms"

        fail_col=""
        if [[ $score -eq ${#DOMAINS[@]} ]]; then
            fail_col="Failed: None"
        else
            fail_col="Failed: $(echo "$failed_list" | sed 's/,/, /g')"
        fi

        printf "%-18s | %-16s | %2d / %2d | %-7s | %s\n" \
            "$dns" "$name" "$score" "${#DOMAINS[@]}" "$lat_display" "$fail_col"
    fi
    ((rank++))
done < <(for dns in "${!results[@]}"; do echo "$dns ${results[$dns]}"; done | sort -k2,2rn -k3,3n)

# Nothing resolved during the benchmark (e.g. total outage at run time):
# keep the best-ranked servers anyway rather than writing an empty upstream list.
if [[ -z "$TOP_TEN" ]]; then
    TOP_TEN="$RANKED_TEN"
fi

echo "================================================================================"

# Auto-detect Docker bridge IPs
LISTEN="127.0.0.1"
if command -v docker &>/dev/null; then
    for bridge_ip in $(ip -4 addr show 2>/dev/null | grep -oP 'inet \K[\d.]+(?=/.*(docker|br-))'); do
        LISTEN+=",${bridge_ip}"
    done
fi

# Preserve existing MANUAL block
MANUAL_BLOCK=""
if [[ -f "$CONF" ]]; then
    MANUAL_BLOCK=$(sed -n '/^# MANUAL-BEGIN/,/^# MANUAL-END/p' "$CONF")
fi

if [[ -z "$MANUAL_BLOCK" ]]; then
    MANUAL_BLOCK='# MANUAL-BEGIN — preserved across auto-updates. Edit freely.
# Anti-censorship: reject responses containing hijacked IPs.
# Iranian censors return 10.10.x.x for blocked domains.
bogus-nxdomain=10.10.34.35
bogus-nxdomain=10.10.34.36
bogus-nxdomain=10.10.34.34
# To force a specific domain through an uncensored resolver:
# server=/example.com/194.225.152.10
# MANUAL-END'
fi

# Never write the live file in place. A run killed half-way (OOM, reboot,
# Ctrl-C) or a bad line in the MANUAL block would otherwise leave dnsmasq with
# a config it refuses, and the unit's ExecStartPre=dnsmasq --test keeps it down,
# taking DNS for the host and every container with it.
NEW_CONF=$(mktemp "${CONF}.new.XXXXXX")

cat <<CONFIG_EOF > "$NEW_CONF"
# Auto-generated by smart-dns-ir-update on $(date '+%Y-%m-%d %H:%M')
# Manual overrides between MANUAL-BEGIN and MANUAL-END are preserved.
port=53
listen-address=${LISTEN}
bind-dynamic
no-resolv
no-poll
filter-AAAA
# Race every upstream in parallel and take the first valid answer,
# so one upstream dying doesn't stall resolution until the next health check.
all-servers

cache-size=10000
min-cache-ttl=604800
max-cache-ttl=604800
local-ttl=604800
neg-ttl=60

$MANUAL_BLOCK

# Top 10 upstream servers
CONFIG_EOF

for ip in $TOP_TEN; do
    echo "server=$ip" >> "$NEW_CONF"
done

if [[ -n "$DOMESTIC_FALLBACK" ]]; then
    {
        echo ""
        echo "# Domestic fallback: route .ir through resolvers inside Iran so Iranian"
        echo "# services keep resolving even during a full international blackout."
        for ip in $DOMESTIC_FALLBACK; do
            echo "server=/ir/$ip"
        done
    } >> "$NEW_CONF"
fi

restart_dnsmasq() {
    if systemctl cat dnsmasq.service &>/dev/null; then
        systemctl restart dnsmasq
    else
        # No systemd unit — manage the process directly
        if [[ -f /run/dnsmasq.pid ]] && kill -0 "$(cat /run/dnsmasq.pid)" 2>/dev/null; then
            kill "$(cat /run/dnsmasq.pid)"
            sleep 1
        fi
        pkill -x dnsmasq 2>/dev/null || true
        /usr/sbin/dnsmasq -x /run/dnsmasq.pid
    fi
}

dnsmasq_running() {
    if systemctl cat dnsmasq.service &>/dev/null; then
        systemctl is-active --quiet dnsmasq
    else
        pgrep -x dnsmasq &>/dev/null
    fi
}

if ! test_output=$(dnsmasq --test -C "$NEW_CONF" 2>&1); then
    echo "ERROR: generated config rejected by dnsmasq; keeping the current $CONF" >&2
    echo "$test_output" >&2
    exit 1
fi

# Keep the last config that dnsmasq was actually running with, then swap.
[[ -f "$CONF" ]] && cp -p "$CONF" "$PREV_CONF"
chmod 0644 "$NEW_CONF"
mv -f "$NEW_CONF" "$CONF"
NEW_CONF=""

restart_dnsmasq || true
sleep 1
if ! dnsmasq_running; then
    echo "ERROR: dnsmasq did not come back with the new config" >&2
    if [[ -f "$PREV_CONF" ]]; then
        echo "Rolling back to $PREV_CONF" >&2
        cp -p "$PREV_CONF" "$CONF"
        restart_dnsmasq || true
    fi
    exit 1
fi
echo "dnsmasq restarted with ${LISTEN} and $(echo $TOP_TEN | wc -w | tr -d ' ') upstreams."
