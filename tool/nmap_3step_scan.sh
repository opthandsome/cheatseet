#!/bin/bash
#
# nmap_3step_scan.sh - 3-step nmap scanner for a network range
#
#   Step 1: Host discovery        -> which hosts are alive
#   Step 2: Common port scan      -> which live hosts expose 80,443,22,21,445,3389,389
#   Step 3: Full TCP port scan    -> all open ports + service/version/OS detection
#
# Output: CSV report + raw nmap XML/log files
#
# Usage:
#   sudo ./nmap_3step_scan.sh 192.168.0.0/24
#   sudo ./nmap_3step_scan.sh -iL targets.txt -o ./results
#
# Requires: nmap, python3

VERSION="1.1"

RED=$'\033[0;31m'
GREEN=$'\033[0;32m'
YELLOW=$'\033[0;33m'
CYAN=$'\033[0;36m'
BOLD=$'\033[1m'
NC=$'\033[0m'

COMMON_PORTS="21,22,80,389,443,445,3389"
MIN_RATE=2000
ONLY_COMMON=0
OS_ENABLED=1
ALIVE_COUNT=0
TARGETS=()
TARGET_FILE=""
OUTDIR=""
START_TS=$(date +%s)

SCRIPT_NAME=$(basename "$0")

info() { printf '%s[*]%s %s\n' "$CYAN" "$NC" "$*"; }
ok()   { printf '%s[+]%s %s\n' "$GREEN" "$NC" "$*"; }
warn() { printf '%s[!]%s %s\n' "$YELLOW" "$NC" "$*"; }
fail() { printf '%s[-]%s %s\n' "$RED" "$NC" "$*" >&2; }

usage() {
cat <<EOF

${BOLD}nmap 3-step scanner v${VERSION}${NC}

${BOLD}Usage:${NC}
  sudo $SCRIPT_NAME [options] <target> [target ...]
  sudo $SCRIPT_NAME [options] -iL targets.txt

${BOLD}Target examples:${NC}
  192.168.0.0/24
  192.168.0.10
  192.168.0.10-50
  10.0.0.0/24 172.16.1.0/24

${BOLD}Options:${NC}
  -o,  --outdir DIR        Output directory (default: ./nmap_scan_<target>_<timestamp>)
  -iL, --input FILE        Read targets from file (one target per line)
  -p,  --common-ports P    Ports for step 2 (default: $COMMON_PORTS)
       --only-common       Step 3 only scans hosts with at least one common port open
       --no-os             Skip OS detection in step 3
       --min-rate N        Minimum packet rate for the full scan (default: $MIN_RATE)
  -V,  --version           Show version
  -h,  --help              Show this help

${BOLD}Steps:${NC}
  1. Host discovery        nmap -sn
  2. Common port scan      nmap -Pn -p <common ports> on live hosts
  3. Full TCP scan         nmap -Pn -p- --open
     + service/OS detect   nmap -sV -O -p <open ports>

${BOLD}Output:${NC}
  CSV report              <outdir>/nmap_report.csv
  Live host list          <outdir>/alive_hosts.txt
  Raw nmap XML/logs       <outdir>/raw/

EOF
}

# ---------------------------------------------------------------- arguments

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -V|--version)
            echo "$SCRIPT_NAME $VERSION"
            exit 0
            ;;
        -o|--outdir)
            [ $# -ge 2 ] || { fail "Missing value for $1"; exit 1; }
            OUTDIR="$2"
            shift 2
            ;;
        -iL|--input)
            [ $# -ge 2 ] || { fail "Missing value for $1"; exit 1; }
            TARGET_FILE="$2"
            shift 2
            ;;
        -p|--common-ports)
            [ $# -ge 2 ] || { fail "Missing value for $1"; exit 1; }
            COMMON_PORTS="$2"
            shift 2
            ;;
        --only-common)
            ONLY_COMMON=1
            shift
            ;;
        --no-os)
            OS_ENABLED=0
            shift
            ;;
        --min-rate)
            [ $# -ge 2 ] || { fail "Missing value for $1"; exit 1; }
            MIN_RATE="$2"
            shift 2
            ;;
        --)
            shift
            while [ $# -gt 0 ]; do
                TARGETS+=("$1")
                shift
            done
            ;;
        -*)
            fail "Unknown option: $1"
            usage
            exit 1
            ;;
        *)
            TARGETS+=("$1")
            shift
            ;;
    esac
done

if [[ ! "$MIN_RATE" =~ ^[0-9]+$ ]] || [ "$MIN_RATE" -le 0 ]; then
    fail "--min-rate must be a positive number"
    exit 1
fi

if [[ ! "$COMMON_PORTS" =~ ^[A-Za-z0-9]+([,-][A-Za-z0-9]+)*$ ]]; then
    fail "Invalid --common-ports value: $COMMON_PORTS"
    exit 1
fi

TARGET_ARGS=()
TARGET_DESC=""

if [ -n "$TARGET_FILE" ]; then
    if [ ! -r "$TARGET_FILE" ]; then
        fail "Cannot read target file: $TARGET_FILE"
        exit 1
    fi
    if ! grep -qvE '^[[:space:]]*(#|$)' "$TARGET_FILE"; then
        fail "Target file is empty: $TARGET_FILE"
        exit 1
    fi
    TARGET_ARGS+=(-iL "$TARGET_FILE")
    TARGET_DESC="file:$TARGET_FILE"
fi

for target in "${TARGETS[@]}"; do
    if [[ "$target" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[xX] ]]; then
        fail "Invalid target '$target' - use a CIDR such as 192.168.0.0/24"
        exit 1
    fi
done

if [ ${#TARGETS[@]} -gt 0 ]; then
    TARGET_ARGS+=("${TARGETS[@]}")
    TARGET_DESC="${TARGET_DESC:+$TARGET_DESC }${TARGETS[*]}"
fi

if [ ${#TARGET_ARGS[@]} -eq 0 ]; then
    fail "No target specified."
    usage
    exit 1
fi

command -v nmap >/dev/null 2>&1 || { fail "nmap is not installed."; exit 1; }
command -v python3 >/dev/null 2>&1 || { fail "python3 is not installed."; exit 1; }

NMAP_PRIVILEGED=0
if [ "$(id -u)" -eq 0 ]; then
    NMAP_PRIVILEGED=1
elif nmap -sS -n -p 1 --max-retries 0 --host-timeout 5s -oN /dev/null 127.0.0.1 >/dev/null 2>&1; then
    # Kali ships nmap with file capabilities, so raw scans work without sudo
    NMAP_PRIVILEGED=1
fi

if [ "$NMAP_PRIVILEGED" -eq 0 ]; then
    if [ "$OS_ENABLED" -eq 1 ]; then
        warn "nmap has no raw-socket privileges: OS detection disabled, TCP connect scan will be used."
    fi
    OS_ENABLED=0
fi

SAFE_NAME=$(printf '%s' "$TARGET_DESC" | tr -c 'A-Za-z0-9._-' '_' | cut -c1-60)
[ -n "$SAFE_NAME" ] || SAFE_NAME="scan"

if [ -z "$OUTDIR" ]; then
    OUTDIR="./nmap_scan_${SAFE_NAME}_$(date +%Y%m%d_%H%M%S)"
fi

RAW="$OUTDIR/raw"
CSV="$OUTDIR/nmap_report.csv"
ALIVE_TSV="$RAW/step1_alive.tsv"
ALIVE_IPS="$RAW/alive_ips.txt"
COMMON_HOSTS="$RAW/common_hosts.txt"
STEP3_HOSTS="$RAW/step3_hosts.txt"
FULL_XML="$RAW/step3_full.xml"
DETAIL_XML="$RAW/step3_detail.xml"

mkdir -p "$RAW" || { fail "Cannot create output directory: $OUTDIR"; exit 1; }
rm -f "$CSV"

echo
printf '%s============================================================%s\n' "$BOLD" "$NC"
printf '%s  nmap 3-step scanner v%s%s\n' "$BOLD" "$VERSION" "$NC"
printf '%s============================================================%s\n' "$BOLD" "$NC"
printf '  %-13s %s\n' "Target:" "$TARGET_DESC"
printf '  %-13s %s\n' "Common ports:" "$COMMON_PORTS"
printf '  %-13s %s\n' "Output:" "$OUTDIR"
if [ "$NMAP_PRIVILEGED" -eq 1 ]; then
    if [ "$OS_ENABLED" -eq 1 ]; then
        printf '  %-13s %s\n' "Mode:" "nmap privileged (SYN scan, OS detection enabled)"
    else
        printf '  %-13s %s\n' "Mode:" "nmap privileged (SYN scan, OS detection disabled)"
    fi
else
    printf '  %-13s %s\n' "Mode:" "unprivileged (connect scan, no OS detection)"
fi
echo

# ---------------------------------------------------------------- step 1

run_step1() {
    info "Step 1/3 - Host discovery"

    rm -f "$RAW/step1_discovery.xml" "$RAW/step1_discovery.nmap" \
          "$ALIVE_TSV" "$ALIVE_IPS" "$OUTDIR/alive_hosts.txt"

    # -PA (TCP ACK ping) is deliberately not used: many gateways/firewalls
    # answer unsolicited ACKs with RST for every IP, causing false positives.
    nmap -sn -PE -PS"$COMMON_PORTS" --stats-every 10s "${TARGET_ARGS[@]}" \
        -oX "$RAW/step1_discovery.xml" \
        -oN "$RAW/step1_discovery.nmap"
    local rc=$?
    if [ $rc -ne 0 ]; then
        fail "Host discovery failed (nmap exit code $rc). See $RAW/step1_discovery.nmap"
        exit 1
    fi

    local count
    count=$(python3 - "$RAW/step1_discovery.xml" "$ALIVE_TSV" <<'PY'
import sys
import xml.etree.ElementTree as ET

xml_path, out_path = sys.argv[1], sys.argv[2]
try:
    root = ET.parse(xml_path).getroot()
except Exception as exc:
    print(f"XML parse error: {exc}", file=sys.stderr)
    sys.exit(1)

rows = []
seen = set()
for host in root.findall('host'):
    status = host.find('status')
    if status is None or status.get('state') != 'up':
        continue

    ip = ''
    mac = ''
    vendor = ''
    for addr in host.findall('address'):
        atype = addr.get('addrtype', '')
        if atype in ('ipv4', 'ipv6') and not ip:
            ip = addr.get('addr', '')
        elif atype == 'mac':
            mac = addr.get('addr', '')
            vendor = addr.get('vendor', '')

    if not ip or ip in seen:
        continue
    seen.add(ip)

    hostname = ''
    hostnames = host.find('hostnames')
    if hostnames is not None:
        entries = hostnames.findall('hostname')
        ptr = [h.get('name', '') for h in entries if h.get('type') == 'PTR']
        hostname = ptr[0] if ptr else (entries[0].get('name', '') if entries else '')

    rows.append((ip, hostname, mac, vendor))

with open(out_path, 'w', encoding='utf-8') as fh:
    for row in rows:
        fh.write('\t'.join(str(x).replace('\t', ' ') for x in row) + '\n')

print(len(rows))
PY
) || { fail "Failed to parse host discovery results."; exit 1; }

    if [ "$count" -eq 0 ]; then
        warn "No live hosts found."
        : > "$ALIVE_IPS"
        : > "$COMMON_HOSTS"
        return 1
    fi

    ALIVE_COUNT=$count
    ok "Found $count live host(s):"
    while IFS=$'\t' read -r ip hostname _mac _vendor; do
        if [ -n "$hostname" ]; then
            printf '      %s (%s)\n' "$ip" "$hostname"
        else
            printf '      %s\n' "$ip"
        fi
    done < "$ALIVE_TSV"

    cut -f1 "$ALIVE_TSV" > "$ALIVE_IPS"
    cp "$ALIVE_IPS" "$OUTDIR/alive_hosts.txt"
    return 0
}

# ---------------------------------------------------------------- step 2

run_step2() {
    info "Step 2/3 - Common port scan: $COMMON_PORTS"

    rm -f "$RAW/step2_common.xml" "$RAW/step2_common.nmap" \
          "$RAW/step2_common.tsv" "$COMMON_HOSTS"

    if ! nmap -Pn -n -T4 --open -p "$COMMON_PORTS" --stats-every 10s \
        -iL "$ALIVE_IPS" \
        -oX "$RAW/step2_common.xml" \
        -oN "$RAW/step2_common.nmap"; then
        warn "Common port scan failed. See $RAW/step2_common.nmap"
        : > "$COMMON_HOSTS"
        return 1
    fi

    if ! python3 - "$RAW/step2_common.xml" "$RAW/step2_common.tsv" <<'PY'
import sys
import xml.etree.ElementTree as ET

xml_path, out_path = sys.argv[1], sys.argv[2]
root = ET.parse(xml_path).getroot()

with open(out_path, 'w', encoding='utf-8') as fh:
    for host in root.findall('host'):
        ip = ''
        for addr in host.findall('address'):
            if addr.get('addrtype') in ('ipv4', 'ipv6'):
                ip = addr.get('addr', '')
                break
        if not ip:
            continue

        ports = []
        for port in host.findall('./ports/port'):
            state = port.find('state')
            if state is None or state.get('state') != 'open':
                continue
            pid = port.get('portid', '')
            if not pid.isdigit():
                continue
            service = port.find('service')
            sname = service.get('name', '') if service is not None else ''
            ports.append((int(pid), port.get('protocol', 'tcp'), sname))

        ports.sort()
        portlist = ','.join(str(p[0]) for p in ports)
        detail = '; '.join(
            f"{p[0]}/{p[1]}" + (f" {p[2]}" if p[2] else '')
            for p in ports
        )
        fh.write(f"{ip}\t{portlist}\t{detail}\n")
PY
    then
        warn "Failed to parse common port scan results."
        : > "$COMMON_HOSTS"
        return 1
    fi

    : > "$COMMON_HOSTS"
    local common_count=0
    declare -A common_map=()
    while IFS=$'\t' read -r ip portlist detail; do
        if [ -n "$portlist" ]; then
            common_map["$ip"]="$detail"
        fi
    done < "$RAW/step2_common.tsv"

    while IFS=$'\t' read -r ip _hostname _mac _vendor; do
        if [ -n "${common_map[$ip]:-}" ]; then
            common_count=$((common_count + 1))
            printf '    %s%s%s  ->  %s\n' "$GREEN" "$ip" "$NC" "${common_map[$ip]}"
            echo "$ip" >> "$COMMON_HOSTS"
        else
            printf '    %s  ->  no common ports open\n' "$ip"
        fi
    done < "$ALIVE_TSV"

    ok "$common_count/$ALIVE_COUNT live host(s) expose at least one common port"
    return 0
}

# ---------------------------------------------------------------- step 3

run_step3() {
    rm -f "$STEP3_HOSTS" "$FULL_XML" "$RAW/step3_full.nmap" \
          "$RAW/full_open.tsv" "$RAW/detail_hosts.txt" "$RAW/detail_ports.txt" \
          "$DETAIL_XML" "$RAW/step3_detail.nmap"

    local host_source="$ALIVE_IPS"
    if [ "$ONLY_COMMON" -eq 1 ]; then
        host_source="$COMMON_HOSTS"
    fi

    cp "$host_source" "$STEP3_HOSTS"
    local host_count
    host_count=$(wc -l < "$STEP3_HOSTS")

    if [ "$host_count" -eq 0 ]; then
        warn "No host selected for step 3 (--only-common is enabled)."
        return 0
    fi

    info "Step 3/3a - Full TCP port scan (1-65535) on $host_count host(s)"
    if ! nmap -Pn -n -T4 -p- --open --min-rate "$MIN_RATE" --max-retries 2 \
        --stats-every 15s -iL "$STEP3_HOSTS" \
        -oX "$FULL_XML" \
        -oN "$RAW/step3_full.nmap"; then
        warn "Full port scan failed. See $RAW/step3_full.nmap"
        return 1
    fi

    if ! python3 - "$FULL_XML" "$RAW/full_open.tsv" "$RAW/detail_hosts.txt" "$RAW/detail_ports.txt" <<'PY'
import sys
import xml.etree.ElementTree as ET

xml_path, tsv_path, hosts_path, ports_path = sys.argv[1:5]
root = ET.parse(xml_path).getroot()

rows = []
all_ports = set()
for host in root.findall('host'):
    ip = ''
    for addr in host.findall('address'):
        if addr.get('addrtype') in ('ipv4', 'ipv6'):
            ip = addr.get('addr', '')
            break
    if not ip:
        continue

    ports = []
    for port in host.findall('./ports/port'):
        state = port.find('state')
        if state is None or state.get('state') != 'open':
            continue
        pid = port.get('portid', '')
        if pid.isdigit():
            ports.append(int(pid))

    if ports:
        ports.sort()
        rows.append((ip, ports))
        all_ports.update(ports)

with open(tsv_path, 'w', encoding='utf-8') as fh:
    for ip, ports in rows:
        fh.write(f"{ip}\t{','.join(str(p) for p in ports)}\n")

with open(hosts_path, 'w', encoding='utf-8') as fh:
    for ip, _ports in rows:
        fh.write(ip + '\n')

with open(ports_path, 'w', encoding='utf-8') as fh:
    fh.write(','.join(str(p) for p in sorted(all_ports)))
PY
    then
        warn "Failed to parse full port scan results."
        return 1
    fi

    local total_ports
    total_ports=$(awk -F'\t' '{n=split($2, a, ","); s+=n} END {print s+0}' "$RAW/full_open.tsv")
    local detail_hosts
    detail_hosts=$(wc -l < "$RAW/detail_hosts.txt")
    local union_ports
    union_ports=$(cat "$RAW/detail_ports.txt")

    if [ -z "$union_ports" ] || [ "$detail_hosts" -eq 0 ]; then
        warn "No open TCP ports found on the selected host(s)."
        return 0
    fi

    ok "Full scan found $total_ports open port(s) on $detail_hosts host(s)"
    info "Step 3/3b - Service/version/OS detection on port(s): $union_ports"

    local os_flags=()
    if [ "$OS_ENABLED" -eq 1 ]; then
        os_flags=(-O --osscan-guess --max-os-tries 2)
    fi

    if ! nmap -Pn -n -sV "${os_flags[@]}" --open -p "$union_ports" \
        --stats-every 15s -iL "$RAW/detail_hosts.txt" \
        -oX "$DETAIL_XML" \
        -oN "$RAW/step3_detail.nmap"; then
        warn "Service/OS detection failed. See $RAW/step3_detail.nmap"
        return 1
    fi

    return 0
}

# ---------------------------------------------------------------- report

write_report() {
    local step2_xml="$RAW/step2_common.xml"
    [ -f "$step2_xml" ] || step2_xml=""
    local full_xml="$FULL_XML"
    [ -f "$full_xml" ] || full_xml=""
    local detail_xml="$DETAIL_XML"
    [ -f "$detail_xml" ] || detail_xml=""

    python3 - "$ALIVE_TSV" "$step2_xml" "$full_xml" "$detail_xml" "$CSV" "$COMMON_PORTS" <<'PY'
import csv
import ipaddress
import os
import re
import sys
import xml.etree.ElementTree as ET

alive_tsv, step2_xml, full_xml, detail_xml, out_csv, common_str = sys.argv[1:7]

common_ports = set()
for token in re.findall(r'\d+', common_str):
    try:
        common_ports.add(int(token))
    except ValueError:
        pass

HEADER = [
    'IP', 'Hostname', 'MAC', 'Vendor',
    'OS', 'OS_Family', 'OS_Vendor', 'OS_Accuracy',
    'Port', 'Protocol', 'State', 'Service', 'Product', 'Version',
    'ExtraInfo', 'CPE', 'Common_Port',
]


def first_ip(host):
    for addr in host.findall('address'):
        if addr.get('addrtype') in ('ipv4', 'ipv6'):
            return addr.get('addr', '')
    return ''


def parse_xml(path):
    data = {}
    if not path or not os.path.isfile(path):
        return data
    try:
        root = ET.parse(path).getroot()
    except Exception:
        return data

    for host in root.findall('host'):
        ip = first_ip(host)
        if not ip:
            continue

        status = host.find('status')
        if status is not None and status.get('state') not in (None, 'up'):
            continue

        ports = {}
        for port in host.findall('./ports/port'):
            state_el = port.find('state')
            state = state_el.get('state', '') if state_el is not None else ''
            if state != 'open':
                continue
            pid = port.get('portid', '')
            if not pid.isdigit():
                continue

            service = port.find('service')
            svc = {}
            if service is not None:
                svc = {
                    'service': service.get('name', ''),
                    'product': service.get('product', ''),
                    'version': service.get('version', ''),
                    'extrainfo': service.get('extrainfo', ''),
                    'cpe': '; '.join(c.text for c in service.findall('cpe') if c.text),
                }

            ports[int(pid)] = {
                'protocol': port.get('protocol', ''),
                'state': state,
                'service': svc.get('service', ''),
                'product': svc.get('product', ''),
                'version': svc.get('version', ''),
                'extrainfo': svc.get('extrainfo', ''),
                'cpe': svc.get('cpe', ''),
            }

        os_name = os_family = os_vendor = os_accuracy = ''
        os_el = host.find('os')
        if os_el is not None:
            matches = os_el.findall('osmatch')
            if matches:
                best = matches[0]
                os_name = best.get('name', '')
                os_accuracy = best.get('accuracy', '')
                classes = best.findall('osclass')
                if classes:
                    os_family = classes[0].get('osfamily', '')
                    os_vendor = classes[0].get('vendor', '')

        data[ip] = {
            'ports': ports,
            'os_name': os_name,
            'os_family': os_family,
            'os_vendor': os_vendor,
            'os_accuracy': os_accuracy,
        }

    return data


def ip_sort_key(value):
    try:
        return (0, int(ipaddress.ip_address(value)))
    except ValueError:
        return (1, value)


alive = []
with open(alive_tsv, encoding='utf-8') as fh:
    for line in fh:
        line = line.rstrip('\n')
        if not line:
            continue
        parts = line.split('\t')
        while len(parts) < 4:
            parts.append('')
        alive.append({
            'ip': parts[0],
            'hostname': parts[1],
            'mac': parts[2],
            'vendor': parts[3],
        })

sources = [parse_xml(step2_xml), parse_xml(full_xml), parse_xml(detail_xml)]

results = []
for entry in sorted(alive, key=lambda item: ip_sort_key(item['ip'])):
    ip = entry['ip']
    ports = {}
    osinfo = {'os_name': '', 'os_family': '', 'os_vendor': '', 'os_accuracy': ''}

    for source in sources:
        host_data = source.get(ip)
        if not host_data:
            continue
        ports.update(host_data['ports'])
        if host_data['os_name']:
            osinfo = host_data

    results.append({'entry': entry, 'ports': ports, 'os': osinfo})

rows = []
for result in results:
    entry = result['entry']
    osinfo = result['os']
    base = [
        entry['ip'], entry['hostname'], entry['mac'], entry['vendor'],
        osinfo['os_name'], osinfo['os_family'], osinfo['os_vendor'], osinfo['os_accuracy'],
    ]

    if not result['ports']:
        rows.append(base + ['', '', '', '', '', '', '', '', ''])
        continue

    for pid in sorted(result['ports']):
        port = result['ports'][pid]
        rows.append(base + [
            pid,
            port['protocol'],
            port['state'],
            port['service'],
            port['product'],
            port['version'],
            port['extrainfo'],
            port['cpe'],
            'yes' if pid in common_ports else 'no',
        ])

with open(out_csv, 'w', newline='', encoding='utf-8-sig') as fh:
    writer = csv.writer(fh, lineterminator='\n')
    writer.writerow(HEADER)
    writer.writerows(rows)

# ---------------------------------------------------------------- summary

hosts_with_ports = sum(1 for r in results if r['ports'])
total_ports = sum(len(r['ports']) for r in results)

print()
print('====================== SCAN SUMMARY ======================')
for result in results:
    entry = result['entry']
    osinfo = result['os']
    label = entry['ip']
    if entry['hostname']:
        label += f" ({entry['hostname']})"

    if osinfo['os_name']:
        accuracy = f", {osinfo['os_accuracy']}%" if osinfo['os_accuracy'] else ''
        print(f"\n{label}  [OS: {osinfo['os_name']}{accuracy}]")
    else:
        print(f"\n{label}")

    if not result['ports']:
        print('    no open TCP ports')
        continue

    for pid in sorted(result['ports']):
        port = result['ports'][pid]
        desc = ' '.join(x for x in (port['product'], port['version']) if x)
        if port['extrainfo']:
            desc += f" ({port['extrainfo']})"
        if not desc:
            desc = port['service']
        print(f"    {str(pid) + '/' + port['protocol']:<10} {port['state']:<5} {port['service']:<12} {desc}")

print()
print('---------------------------------------------------------')
print(f"Hosts alive       : {len(results)}")
print(f"Hosts with ports  : {hosts_with_ports}")
print(f"Open ports        : {total_ports}")
print('---------------------------------------------------------')
PY

    if [ $? -ne 0 ]; then
        fail "Failed to write CSV report."
        return 1
    fi

    ok "CSV report: $CSV"
    ok "Live hosts: $OUTDIR/alive_hosts.txt"
    ok "Raw files : $RAW/"
}

# ---------------------------------------------------------------- footer

print_footer() {
    local elapsed=$(( $(date +%s) - START_TS ))
    local hours=$((elapsed / 3600))
    local minutes=$(( (elapsed % 3600) / 60 ))
    local seconds=$(( elapsed % 60 ))

    echo
    if [ "$hours" -gt 0 ]; then
        ok "Completed in ${hours}h ${minutes}m ${seconds}s"
    elif [ "$minutes" -gt 0 ]; then
        ok "Completed in ${minutes}m ${seconds}s"
    else
        ok "Completed in ${seconds}s"
    fi
    echo
}

# ---------------------------------------------------------------- main

if ! run_step1; then
    write_report
    print_footer
    exit 0
fi

run_step2
run_step3
write_report
print_footer
