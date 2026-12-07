#!/usr/bin/env python3
"""TechCorp network container lab (NET-PRC-008).

Builds TechCorp's Milestone 4 network inside one Linux host (a privileged
container or a CI runner) with network namespaces, then tests it:

  TC-SW01   Linux bridge with 802.1Q VLAN filtering; every port that is used
            is configured from switch-port-plan.csv (access / trunk / native)
  TC-FW01   namespace "fw": router-on-a-stick sub-interfaces from
            vlan-subnets.csv, stateful nftables rule base from
            firewall-rules.md, NAT to the ISP, dnsmasq for DHCP and DNS
  ISP       namespace "isp": WAN gateway 203.0.113.9, a public DNS server and
            a web server on 1.1.1.1, the Exchange Online MX on 198.51.100.25
  Hosts     TC-LT-001 (STAFF, DHCP), a visitor laptop on the meeting-room
            table port (GUEST, DHCP), the IT service port (MGMT, DHCP),
            TC-PRN01 (static), TC-HV01 with TC-DC01 / TC-FS01 behind a VLAN 30
            virtual switch, the switch's management SVI

Then it runs the verification matrix and three fault scenarios
(SC-NET-001, SC-NET-003, SC-NET-004): inject -> observe -> fix -> verify.
Results: lab-report.md + lab-results.csv in the output directory.

This is an emulation of the design, not pfSense or Cisco IOS: it proves the
IP plan, VLAN/trunk plan, DHCP scopes, DNS, routing, NAT and the policy work
together. Run with: run-lab.sh (needs root, iproute2, nftables, dnsmasq,
busybox udhcpc/nslookup, python3).
"""
import argparse
import csv
import datetime
import ipaddress
import os
import platform
import re
import socket
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
RUN = "/run/lab"

PROCS = []
LOG = []          # transcript of commands shown in the report
RESULTS = []      # test results


# ------------------------------------------------------------------ helpers
def sh(cmd, ns=None, check=True, capture=True, timeout=30, record=False):
    full = (["ip", "netns", "exec", ns] if ns else []) + cmd
    p = subprocess.run(full, capture_output=capture, text=True, timeout=timeout)
    if record:
        LOG.append((ns or "host", " ".join(cmd), (p.stdout or "") + (p.stderr or "")))
    if check and p.returncode != 0:
        raise RuntimeError(f"{' '.join(full)} failed: {p.stderr.strip()}")
    return p


def bg(cmd, ns=None):
    full = (["ip", "netns", "exec", ns] if ns else []) + cmd
    p = subprocess.Popen(full, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    PROCS.append(p)
    return p


def read_csv(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def netns(name):
    sh(["ip", "netns", "add", name])
    sh(["ip", "link", "set", "lo", "up"], ns=name)
    os.makedirs(f"/etc/netns/{name}", exist_ok=True)


def veth_to_switch(port_label, ns, ifname="eth0"):
    """Patch a namespace into the switch: switch side 'p<label>', host side ifname."""
    sw_if = f"p{port_label}"
    tmp = f"t{port_label}"
    sh(["ip", "link", "add", sw_if, "type", "veth", "peer", "name", tmp])
    sh(["ip", "link", "set", tmp, "netns", ns])
    sh(["ip", "link", "set", tmp, "name", ifname], ns=ns)
    sh(["ip", "link", "set", ifname, "up"], ns=ns)
    sh(["ip", "link", "set", sw_if, "master", "sw"])
    sh(["ip", "link", "set", sw_if, "up"])
    return sw_if


def bridge_vlans_from_plan(sw_if, row):
    """Configure a switch port exactly as switch-port-plan.csv says."""
    sh(["bridge", "vlan", "del", "dev", sw_if, "vid", "1"], check=False)
    if row["Mode"] == "access":
        sh(["bridge", "vlan", "add", "dev", sw_if, "vid", row["AccessVLAN"], "pvid", "untagged"])
    elif row["Mode"] == "trunk":
        sh(["bridge", "vlan", "add", "dev", sw_if, "vid", row["NativeVLAN"], "pvid", "untagged"])
        for v in row["AllowedVLANs"].split(","):
            sh(["bridge", "vlan", "add", "dev", sw_if, "vid", v.strip()])
    if row["AdminState"] == "down":
        sh(["ip", "link", "set", sw_if, "down"])


def prefix(cidr):
    return ipaddress.ip_network(cidr).prefixlen


# ------------------------------------------------------------------ build
def build():
    os.makedirs(RUN, exist_ok=True)
    vlans = {r["VLAN"]: r for r in read_csv("02-network-infrastructure/ip-addressing/vlan-subnets.csv")}
    ports = {r["Port"]: r for r in read_csv("02-network-infrastructure/switching/switch-port-plan.csv")}
    by_device = {r["Device"]: r for r in ports.values() if r["Device"]}

    # TC-SW01 -------------------------------------------------------------
    sh(["ip", "link", "add", "sw", "type", "bridge", "vlan_filtering", "1", "vlan_default_pvid", "0"])
    sh(["ip", "link", "set", "sw", "up"])

    # TC-FW01 on the uplink trunk (port 41) --------------------------------
    uplink = by_device["TC-FW01"]
    netns("fw")
    sw_if = veth_to_switch(uplink["Port"], "fw")
    bridge_vlans_from_plan(sw_if, uplink)
    routed = [v for v in uplink["AllowedVLANs"].split(",")]
    for v in routed:
        gw, net = vlans[v]["Gateway"], vlans[v]["Subnet"]
        sh(["ip", "link", "add", "link", "eth0", "name", f"eth0.{v}", "type", "vlan", "id", v], ns="fw")
        sh(["ip", "addr", "add", f"{gw}/{prefix(net)}", "dev", f"eth0.{v}"], ns="fw")
        sh(["ip", "link", "set", f"eth0.{v}", "up"], ns="fw")
    sh(["sysctl", "-qw", "net.ipv4.ip_forward=1"], ns="fw")

    # ISP / WAN ------------------------------------------------------------
    netns("isp")
    sh(["ip", "link", "add", "wan", "type", "veth", "peer", "name", "ispside"])
    sh(["ip", "link", "set", "wan", "netns", "fw"])
    sh(["ip", "link", "set", "ispside", "netns", "isp"])
    sh(["ip", "addr", "add", "203.0.113.10/29", "dev", "wan"], ns="fw")
    sh(["ip", "link", "set", "wan", "up"], ns="fw")
    sh(["ip", "route", "add", "default", "via", "203.0.113.9"], ns="fw")
    sh(["ip", "addr", "add", "203.0.113.9/29", "dev", "ispside"], ns="isp")
    sh(["ip", "link", "set", "ispside", "up"], ns="isp")
    sh(["ip", "link", "add", "inet", "type", "dummy"], ns="isp")
    for a in ("1.1.1.1/32", "198.51.100.25/32"):
        sh(["ip", "addr", "add", a, "dev", "inet"], ns="isp")
    sh(["ip", "link", "set", "inet", "up"], ns="isp")
    # "The internet": public DNS + web on 1.1.1.1, Exchange Online MX on 198.51.100.25
    with open(f"{RUN}/isp-dns.conf", "w") as f:
        f.write("no-resolv\nno-hosts\nlisten-address=1.1.1.1\nbind-interfaces\n"
                "address=/example.com/1.1.1.1\naddress=/microsoft.com/1.1.1.1\n"
                "address=/techcorp-example.mail.protection.outlook.com/198.51.100.25\n")
    bg(["dnsmasq", "-k", "-u", "root", f"--conf-file={RUN}/isp-dns.conf", f"--pid-file={RUN}/isp-dns.pid"], ns="isp")
    bg(["python3", f"{HERE}/svc.py", "internet-web", "1.1.1.1:443", "1.1.1.1:80"], ns="isp")
    bg(["python3", f"{HERE}/svc.py", "exo-mx", "198.51.100.25:25"], ns="isp")

    # Switch management SVI (VLAN 10) ---------------------------------------
    netns("swmgmt")
    sw_if = veth_to_switch("cpu", "swmgmt")
    sh(["bridge", "vlan", "del", "dev", sw_if, "vid", "1"], check=False)
    sh(["bridge", "vlan", "add", "dev", sw_if, "vid", "10", "pvid", "untagged"])
    sh(["ip", "addr", "add", "10.10.10.2/24", "dev", "eth0"], ns="swmgmt")
    sh(["ip", "route", "add", "default", "via", "10.10.10.1"], ns="swmgmt")
    bg(["python3", f"{HERE}/svc.py", "tc-sw01-ssh", "10.10.10.2:22"], ns="swmgmt")

    # TC-HV01 on its trunk (port 42) with a VLAN 30 virtual switch ---------
    hv = by_device["TC-HV01"] if by_device["TC-HV01"]["Mode"] == "trunk" else ports["42"]
    netns("hv01")
    sw_if = veth_to_switch(hv["Port"], "hv01")
    bridge_vlans_from_plan(sw_if, hv)
    sh(["ip", "link", "add", "link", "eth0", "name", "eth0.30", "type", "vlan", "id", "30"], ns="hv01")
    sh(["ip", "link", "add", "vsw30", "type", "bridge"], ns="hv01")
    sh(["ip", "link", "set", "eth0.30", "master", "vsw30"], ns="hv01")
    for i in ("eth0.30", "vsw30"):
        sh(["ip", "link", "set", i, "up"], ns="hv01")
    sh(["ip", "addr", "add", "10.10.30.10/24", "dev", "vsw30"], ns="hv01")
    for vm, ip, svc_ports in (("dc01", "10.10.30.11", [53, 88, 135, 389, 445, 464, 636, 3268]),
                              ("fs01", "10.10.30.20", [445])):
        netns(vm)
        sh(["ip", "link", "add", f"{vm}-nic", "type", "veth", "peer", "name", "tmpvm"])
        sh(["ip", "link", "set", f"{vm}-nic", "netns", "hv01"])
        sh(["ip", "link", "set", f"{vm}-nic", "master", "vsw30"], ns="hv01")
        sh(["ip", "link", "set", f"{vm}-nic", "up"], ns="hv01")
        sh(["ip", "link", "set", "tmpvm", "netns", vm])
        sh(["ip", "link", "set", "tmpvm", "name", "eth0"], ns=vm)
        sh(["ip", "link", "set", "eth0", "up"], ns=vm)
        sh(["ip", "addr", "add", f"{ip}/24", "dev", "eth0"], ns=vm)
        sh(["ip", "route", "add", "default", "via", "10.10.30.1"], ns=vm)
        bg(["python3", f"{HERE}/svc.py", f"tc-{vm}", *[f"{ip}:{p}" for p in svc_ports]], ns=vm)

    # TC-PRN01 (static, VLAN 40) -------------------------------------------
    prn = by_device.get("TC-PRN01")
    netns("prn01")
    sw_if = veth_to_switch(prn["Port"], "prn01")
    bridge_vlans_from_plan(sw_if, prn)
    sh(["ip", "addr", "add", "10.10.40.10/24", "dev", "eth0"], ns="prn01")
    sh(["ip", "route", "add", "default", "via", "10.10.40.1"], ns="prn01")
    bg(["python3", f"{HERE}/svc.py", "tc-prn01", "10.10.40.10:9100", "10.10.40.10:631", "10.10.40.10:443"], ns="prn01")

    # DHCP clients ---------------------------------------------------------
    for ns, port in (("staff", "1"), ("guest", "26"), ("admin", "48"), ("guest2", "28")):
        netns(ns)
        sw_if = veth_to_switch(port, ns)
        bridge_vlans_from_plan(sw_if, ports[port])
    # A phone on the TechCorp-Guest SSID: the AP bridges the SSID untagged into VLAN 50
    netns("phone")
    sw_if = veth_to_switch("wifi", "phone")
    sh(["bridge", "vlan", "del", "dev", sw_if, "vid", "1"], check=False)
    sh(["bridge", "vlan", "add", "dev", sw_if, "vid", "50", "pvid", "untagged"])

    # Firewall services, DNS/DHCP, rule base --------------------------------
    bg(["python3", f"{HERE}/svc.py", "tc-fw01-admin", "0.0.0.0:443", "0.0.0.0:22"], ns="fw")
    write_dnsmasq(vlans, routed)
    start_dnsmasq()
    load_firewall()
    time.sleep(1.5)
    return vlans, ports


def write_dnsmasq(vlans, routed, staff_dns=None, guest_range=None):
    lease_times = {"10": "1d", "20": "8d", "50": "4h"}
    lines = ["no-resolv", "no-hosts", "server=1.1.1.1", "bind-interfaces", "except-interface=wan",
             "domain-needed", "bogus-priv", f"dhcp-leasefile={RUN}/fw.leases", "dhcp-authoritative",
             "log-dhcp", f"log-facility={RUN}/dnsmasq.log"]
    for v in routed:
        lines.append(f"interface=eth0.{v}")
    # Host overrides (dns-design.md section 3)
    for host, ip in (("tc-fw01", "10.10.10.1"), ("tc-sw01", "10.10.10.2"), ("tc-ups01", "10.10.10.5"),
                     ("tc-ap01", "10.10.10.11"), ("tc-ap02", "10.10.10.12"), ("tc-ap03", "10.10.10.13"),
                     ("tc-hv01", "10.10.30.10"), ("tc-nas01", "10.10.30.30"),
                     ("tc-prn01", "10.10.40.10"), ("tc-prn02", "10.10.40.11")):
        lines.append(f"host-record={host}.corp.techcorp.example,{ip}")
    for v in routed:
        r = vlans[v]
        if not r["DHCPServer"].startswith("TC-FW01") or not r["DHCPRange"]:
            continue
        start, end = r["DHCPRange"].split("-")
        if v == "50" and guest_range:
            start, end = guest_range
        net = ipaddress.ip_network(r["Subnet"])
        lines.append(f"dhcp-range=set:v{v},{start},{end},{net.netmask},{lease_times.get(v, '1d')}")
        lines.append(f"dhcp-option=tag:v{v},option:router,{r['Gateway']}")
        dns = staff_dns if (v == "20" and staff_dns) else r["Gateway"]   # M4 state: firewall resolver
        lines.append(f"dhcp-option=tag:v{v},option:dns-server,{dns}")
        if v != "50":
            lines.append(f"domain=corp.techcorp.example,{r['Subnet']}")
            lines.append(f"dhcp-option=tag:v{v},option:domain-search,corp.techcorp.example")
    with open(f"{RUN}/fw-dnsmasq.conf", "w") as f:
        f.write("\n".join(lines) + "\n")


def start_dnsmasq():
    for p in PROCS:
        if p.args[-1].startswith(f"--pid-file={RUN}/fw-dns") and p.poll() is None:
            p.terminate()
            p.wait()
    bg(["dnsmasq", "-k", "-u", "root", f"--conf-file={RUN}/fw-dnsmasq.conf", f"--pid-file={RUN}/fw-dns.pid"], ns="fw")
    time.sleep(1)


# Stateful rule base, transcribed from firewall-rules.md section 2.
# Interfaces: eth0.10 MGMT, eth0.20 STAFF, eth0.30 SERVERS, eth0.40 PRINTERS, eth0.50 GUEST, wan.
FIREWALL = r"""
flush ruleset
table inet tc {
  set NET_INTERNAL  { type ipv4_addr; flags interval; elements = { 10.10.0.0/16 } }
  set NET_RFC1918   { type ipv4_addr; flags interval; elements = { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } }
  set HOST_DCS      { type ipv4_addr; elements = { 10.10.30.11, 10.10.30.12 } }
  set HOST_FS       { type ipv4_addr; elements = { 10.10.30.20 } }
  set HOST_EXO_MX   { type ipv4_addr; elements = { 198.51.100.25 } }
  set NET_PRINTERS  { type ipv4_addr; flags interval; elements = { 10.10.40.0/24 } }
  set PORTS_AD      { type inet_service; flags interval; elements = { 53, 88, 123, 135, 389, 445, 464, 636, 3268, 3269, 9389, 49152-65535 } }
  set PORTS_PRINT   { type inet_service; elements = { 443, 631, 9100 } }
  set PORTS_FW_ADMIN { type inet_service; elements = { 22, 80, 443 } }

  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iif lo accept
    udp dport 67 iifname { "eth0.10", "eth0.20", "eth0.50" } accept      # DHCP on enabled interfaces
    iifname "eth0.10" tcp dport @PORTS_FW_ADMIN accept                  # MGMT 1 anti-lockout
    iifname "eth0.10" accept                                            # MGMT 3 (DNS, NTP, ping)
    iifname "eth0.20" meta l4proto { tcp, udp } th dport { 53, 123 } accept   # STAFF 1
    iifname "eth0.20" icmp type echo-request accept                     # STAFF 1 (ping gateway)
    iifname "eth0.30" meta l4proto { tcp, udp } th dport { 53, 123 } accept   # SERVERS 1
    iifname "eth0.30" icmp type echo-request accept
    iifname "eth0.40" meta l4proto { tcp, udp } th dport { 53, 123 } accept   # PRINTERS 1
    iifname "eth0.50" meta l4proto { tcp, udp } th dport 53 accept      # GUEST 1
    log prefix "fw-in-drop " drop                                       # STAFF 2, GUEST 2, default deny
  }

  chain forward {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept

    # MGMT (VLAN 10)
    iifname "eth0.10" ip daddr { 10.10.20.0/24, 10.10.50.0/24 } log prefix "fw-mgmt-clients " drop   # MGMT 2 (NET-CHG-003)
    iifname "eth0.10" accept                                            # MGMT 3: any

    # STAFF (VLAN 20)
    iifname "eth0.20" ip daddr @HOST_DCS meta l4proto { tcp, udp } th dport @PORTS_AD accept   # STAFF 3
    iifname "eth0.20" ip daddr @HOST_FS tcp dport 445 accept                                    # STAFF 4
    iifname "eth0.20" ip daddr @NET_PRINTERS tcp dport @PORTS_PRINT accept                      # STAFF 5
    iifname "eth0.20" ip daddr @NET_INTERNAL counter log prefix "fw-staff-internal " drop       # STAFF 6
    iifname "eth0.20" oifname "wan" accept                                                       # STAFF 7

    # SERVERS (VLAN 30)
    iifname "eth0.30" ip daddr 10.10.50.0/24 drop                                               # SERVERS 2
    iifname "eth0.30" ip daddr @NET_INTERNAL accept                                             # SERVERS 3
    iifname "eth0.30" oifname "wan" accept                                                       # SERVERS 4

    # PRINTERS (VLAN 40)
    iifname "eth0.40" ip daddr @HOST_FS tcp dport 445 accept                                    # PRINTERS 2
    iifname "eth0.40" ip daddr @HOST_EXO_MX tcp dport 25 accept                                 # PRINTERS 3
    iifname "eth0.40" log prefix "fw-printers " drop                                            # PRINTERS 4

    # GUEST (VLAN 50)
    iifname "eth0.50" ip daddr @NET_RFC1918 log prefix "fw-guest-internal " drop                # GUEST 3
    iifname "eth0.50" oifname "wan" accept                                                       # GUEST 4
  }

  chain postrouting {
    type nat hook postrouting priority 100;
    oifname "wan" masquerade                                            # outbound NAT
  }
}
"""


def load_firewall():
    with open(f"{RUN}/fw.nft", "w") as f:
        f.write(FIREWALL)
    sh(["nft", "-f", f"{RUN}/fw.nft"], ns="fw")


# ------------------------------------------------------------------ probes
def dhcp(ns, hostname):
    lease_file = f"{RUN}/{ns}.lease"
    if os.path.exists(lease_file):
        os.remove(lease_file)
    sh(["ip", "addr", "flush", "dev", "eth0"], ns=ns, check=False)
    p = subprocess.run(["ip", "netns", "exec", ns, "env", f"LAB_NS={ns}", "udhcpc", "-i", "eth0", "-n", "-q",
                        "-t", "3", "-T", "2", "-x", f"hostname:{hostname}", "-s", f"{RUN}/udhcpc-script.sh"],
                       capture_output=True, text=True, timeout=30)
    LOG.append((ns, f"udhcpc -i eth0 -x hostname:{hostname}", p.stdout + p.stderr))
    if not os.path.exists(lease_file):
        return None
    lease = dict(line.split("=", 1) for line in open(lease_file).read().splitlines() if "=" in line)
    net = ipaddress.ip_network(f"{lease['ip']}/{lease['subnet']}", strict=False)
    sh(["ip", "addr", "add", f"{lease['ip']}/{net.prefixlen}", "dev", "eth0"], ns=ns)
    sh(["ip", "route", "replace", "default", "via", lease["router"].split()[0]], ns=ns)
    with open(f"/etc/netns/{ns}/resolv.conf", "w") as f:
        f.write(f"nameserver {lease['dns'].split()[0]}\n")
    return lease


def tcp(ns, host, port, timeout=1.5):
    code = ("import socket,sys\n"
            "s=socket.socket();s.settimeout(%s)\n"
            "try:\n s.connect((%r,%d))\n"
            " try:\n  d=s.recv(200).decode().strip()\n except Exception:\n  d=''\n"
            " print('open|'+d)\n"
            "except ConnectionRefusedError:\n print('refused|')\n"
            "except Exception:\n print('filtered|')\n") % (timeout, host, port)
    out = sh(["python3", "-c", code], ns=ns, check=False).stdout.strip()
    state, _, banner = out.partition("|")
    return state, banner


def ping(ns, host):
    return sh(["ping", "-c", "1", "-W", "1", host], ns=ns, check=False).returncode == 0


def resolve(ns, name, server=None):
    cmd = ["nslookup", name] + ([server] if server else [])
    p = sh(cmd, ns=ns, check=False, timeout=15)
    addrs = []
    seen_name = False
    for line in p.stdout.splitlines():
        if line.startswith("Name:"):
            seen_name = True
        elif seen_name and line.strip().startswith("Address"):
            addrs.append(line.split()[-1])
    return addrs


def record(group, test_id, source, check, expected, actual, ok, ref=""):
    RESULTS.append({"Group": group, "Id": test_id, "Source": source, "Check": check,
                    "Expected": expected, "Actual": actual, "Result": "PASS" if ok else "FAIL", "Reference": ref})


def expect_tcp(group, tid, ns, host, port, want, ref):
    state, banner = tcp(ns, host, port)
    ok = (state == "open") if want == "allowed" else (state in ("filtered", "refused") and state != "open")
    if want == "blocked":
        ok = state == "filtered"     # pfSense "Block" = silent drop
    record(group, tid, ns, f"TCP {host}:{port}", want, f"{state} {banner}".strip(), ok, ref)
    return state, banner


# ------------------------------------------------------------------ tests
def baseline_tests(vlans):
    leases = {}
    for ns, host, vlan in (("staff", "TC-LT-001", "20"), ("guest", "VISITOR-LAPTOP", "50"), ("admin", "IT-SERVICE-PORT", "10")):
        lease = dhcp(ns, host)
        leases[ns] = lease
        r = vlans[vlan]
        start, end = (ipaddress.ip_address(a) for a in r["DHCPRange"].split("-"))
        if not lease:
            record("DHCP", f"DHCP-{vlan}", ns, "Lease obtained", "lease in pool", "no lease", False, "dhcp-configuration.md")
            continue
        ip = ipaddress.ip_address(lease["ip"])
        record("DHCP", f"DHCP-{vlan}-POOL", ns, "Lease in pool", f"{start}-{end}", lease["ip"], start <= ip <= end, "vlan-subnets.csv")
        record("DHCP", f"DHCP-{vlan}-GW", ns, "Option 3 router", r["Gateway"], lease["router"], lease["router"] == r["Gateway"], "dhcp-configuration.md")
        record("DHCP", f"DHCP-{vlan}-DNS", ns, "Option 6 DNS (M4: firewall)", r["Gateway"], lease["dns"], lease["dns"] == r["Gateway"], "dns-design.md")
        want_domain = "" if vlan == "50" else "corp.techcorp.example"
        record("DHCP", f"DHCP-{vlan}-DOMAIN", ns, "Option 15 domain", want_domain or "(none)", lease.get("domain") or "(none)",
               (lease.get("domain") or "") == want_domain, "dhcp-configuration.md")

    # Gateway and DNS (guests may only use DNS on the firewall - GUEST 1/2 - so their ping is dropped)
    for ns, gw, want in (("staff", "10.10.20.1", True), ("guest", "10.10.50.1", False), ("admin", "10.10.10.1", True)):
        got = ping(ns, gw)
        record("Routing", f"GW-{ns}", ns, f"Ping gateway {gw}", "reply" if want else "no reply (GUEST 2)",
               "reply" if got else "no reply", got == want, "firewall-rules.md")
    for ns in ("staff", "admin"):
        a = resolve(ns, "tc-sw01.corp.techcorp.example")
        record("DNS", f"DNS-HOST-{ns}", ns, "tc-sw01.corp.techcorp.example", "10.10.10.2", ",".join(a) or "no answer", "10.10.10.2" in a, "dns-design.md")
    for ns in ("staff", "guest"):
        a = resolve(ns, "www.microsoft.com")
        record("DNS", f"DNS-PUBLIC-{ns}", ns, "www.microsoft.com (recursion via upstream)", "1.1.1.1", ",".join(a) or "no answer", "1.1.1.1" in a, "dns-design.md")

    # Verification matrix (firewall-rules.md section 3) + policy summary
    m = "Policy"
    expect_tcp(m, "STAFF-LDAP", "staff", "10.10.30.11", 389, "allowed", "STAFF 3")
    expect_tcp(m, "STAFF-KERB", "staff", "10.10.30.11", 88, "allowed", "STAFF 3")
    expect_tcp(m, "STAFF-SMB", "staff", "10.10.30.20", 445, "allowed", "STAFF 4")
    expect_tcp(m, "STAFF-PRINT", "staff", "10.10.40.10", 9100, "allowed", "STAFF 5")
    expect_tcp(m, "STAFF-SWSSH", "staff", "10.10.10.2", 22, "blocked", "STAFF 6")
    expect_tcp(m, "STAFF-FWGUI", "staff", "10.10.20.1", 443, "blocked", "STAFF 2")
    expect_tcp(m, "STAFF-HVMGMT", "staff", "10.10.30.10", 443, "blocked", "STAFF 6")
    state, banner = expect_tcp(m, "STAFF-INET", "staff", "1.1.1.1", 443, "allowed", "STAFF 7")
    record("NAT", "NAT-STAFF", "staff", "Source address seen by the internet server", "203.0.113.10",
           banner.split()[-1] if banner else "-", banner.endswith("203.0.113.10"), "inter-vlan-routing.md (NAT)")

    expect_tcp(m, "GUEST-LDAP", "guest", "10.10.30.11", 389, "blocked", "GUEST 3")
    expect_tcp(m, "GUEST-SMB", "guest", "10.10.30.20", 445, "blocked", "GUEST 3")
    expect_tcp(m, "GUEST-SWSSH", "guest", "10.10.10.2", 22, "blocked", "GUEST 3")
    expect_tcp(m, "GUEST-FWGUI", "guest", "10.10.50.1", 443, "blocked", "GUEST 2")
    expect_tcp(m, "GUEST-PRINT", "guest", "10.10.40.10", 9100, "blocked", "GUEST 3")
    expect_tcp(m, "GUEST-INET", "guest", "1.1.1.1", 443, "allowed", "GUEST 4")

    expect_tcp(m, "PRN-SMB", "prn01", "10.10.30.20", 445, "allowed", "PRINTERS 2")
    expect_tcp(m, "PRN-MX", "prn01", "198.51.100.25", 25, "allowed", "PRINTERS 3 (M365-CHG-001)")
    expect_tcp(m, "PRN-LDAP", "prn01", "10.10.30.11", 389, "blocked", "PRINTERS 4")
    expect_tcp(m, "PRN-SWSSH", "prn01", "10.10.10.2", 22, "blocked", "PRINTERS 4")
    expect_tcp(m, "PRN-INET", "prn01", "1.1.1.1", 443, "blocked", "PRINTERS 4")

    expect_tcp(m, "MGMT-FWGUI", "admin", "10.10.10.1", 443, "allowed", "MGMT 1")
    expect_tcp(m, "MGMT-SWSSH", "admin", "10.10.10.2", 22, "allowed", "same VLAN (switched)")
    expect_tcp(m, "MGMT-LDAP", "admin", "10.10.30.11", 389, "allowed", "MGMT 2")
    expect_tcp(m, "MGMT-INET", "admin", "1.1.1.1", 443, "allowed", "MGMT 2")

    expect_tcp(m, "SRV-INET", "dc01", "1.1.1.1", 443, "allowed", "SERVERS 4")
    expect_tcp(m, "SRV-PRINT", "fs01", "10.10.40.10", 9100, "allowed", "SERVERS 3")
    expect_tcp(m, "SRV-SWSSH", "dc01", "10.10.10.2", 22, "allowed", "SERVERS 3 (SNMP/UPS mgmt)")

    # Flows towards clients: the staff laptop listens on WinRM 5985, the visitor on 445
    staff_ip = leases["staff"]["ip"] if leases.get("staff") else None
    guest_ip = leases["guest"]["ip"] if leases.get("guest") else None
    if staff_ip:
        bg(["python3", f"{HERE}/svc.py", "tc-lt-001-winrm", f"{staff_ip}:5985"], ns="staff")
    if guest_ip:
        bg(["python3", f"{HERE}/svc.py", "visitor-smb", f"{guest_ip}:445"], ns="guest")
    time.sleep(0.8)
    if staff_ip:
        expect_tcp(m, "SRV-TO-STAFF", "dc01", staff_ip, 5985, "allowed", "SERVERS 3 / policy matrix SERVERS->STAFF")
        expect_tcp(m, "GUEST-TO-STAFF", "guest", staff_ip, 5985, "blocked", "GUEST 3")
        expect_tcp(m, "MGMT-TO-STAFF", "admin", staff_ip, 5985, "blocked", "policy matrix MGMT->STAFF")
    if guest_ip:
        expect_tcp(m, "STAFF-TO-GUEST", "staff", guest_ip, 445, "blocked", "STAFF 6")
        expect_tcp(m, "SRV-TO-GUEST", "dc01", guest_ip, 445, "blocked", "SERVERS 2")
        expect_tcp(m, "MGMT-TO-GUEST", "admin", guest_ip, 445, "blocked", "policy matrix MGMT->GUEST")

    # Switch configuration vs the plan
    out = sh(["bridge", "-j", "vlan", "show"], record=True).stdout
    import json
    table = {e["ifname"]: sorted(v["vlan"] for v in e.get("vlans", [])) for e in json.loads(out)}
    for label, row in (("41", None), ("1", None), ("26", None), ("48", None)):
        row = read_csv("02-network-infrastructure/switching/switch-port-plan.csv")[int(label) - 1]
        want = sorted(int(v) for v in (row["AllowedVLANs"].split(",") + [row["NativeVLAN"]])) if row["Mode"] == "trunk" else [int(row["AccessVLAN"])]
        record("Switching", f"PORT-{label}", "TC-SW01", f"{row['Interface']} ({row['Description']}) VLANs", ",".join(map(str, want)),
               ",".join(map(str, table.get(f"p{label}", []))), table.get(f"p{label}") == want, "switch-port-plan.csv")
    return leases


def fault_scenarios(vlans):
    """Inject -> observe -> fix -> verify, as written in the scenario documents."""
    sc = "SC-NET-001"
    sh(["bridge", "vlan", "del", "dev", "p41", "vid", "20"], record=True)              # allowed list retyped without 20
    lease = dhcp("staff", "TC-LT-001")
    record(sc, "SC1-BROKEN", "staff", "Inject: VLAN 20 removed from trunk Gi1/0/41", "no lease", "lease " + lease["ip"] if lease else "no lease", lease is None,
           "sc-net-001-staff-pc-no-ip.md")
    out = sh(["bridge", "vlan", "show", "dev", "p41"], record=True).stdout
    record(sc, "SC1-DIAG", "TC-SW01", "Diagnose: VLANs allowed on the uplink trunk", "20 missing", " ".join(out.split()[1:]), " 20" not in out.replace("\n", " "),
           "show interfaces trunk")
    sh(["bridge", "vlan", "add", "dev", "p41", "vid", "20"], record=True)              # switchport trunk allowed vlan add 20
    lease = dhcp("staff", "TC-LT-001")
    record(sc, "SC1-FIXED", "staff", "Fix: VLAN 20 added back, renew", "lease in 10.10.20.0/24", lease["ip"] if lease else "no lease",
           bool(lease) and lease["ip"].startswith("10.10.20."), "switchport trunk allowed vlan add 20")

    sc = "SC-NET-003"
    sh(["bridge", "vlan", "del", "dev", "p26", "vid", "50"], record=True)              # pre-NET-CHG-002 port plan
    sh(["bridge", "vlan", "add", "dev", "p26", "vid", "20", "pvid", "untagged"], record=True)
    lease = dhcp("guest", "VISITOR-LAPTOP")
    record(sc, "SC3-BROKEN-IP", "guest", "Inject: table port Gi1/0/26 in VLAN 20 (old M3 design)", "STAFF address", lease["ip"] if lease else "no lease",
           bool(lease) and lease["ip"].startswith("10.10.20."), "sc-net-003-guest-reaches-internal.md")
    state, _ = tcp("guest", "10.10.30.20", 445)
    record(sc, "SC3-BROKEN-SMB", "guest", "Visitor reaches TC-FS01:445", "open (the flaw)", state, state == "open", "STAFF 4")
    sh(["bridge", "vlan", "del", "dev", "p26", "vid", "20"], record=True)              # NET-CHG-002
    sh(["bridge", "vlan", "add", "dev", "p26", "vid", "50", "pvid", "untagged"], record=True)
    lease = dhcp("guest", "VISITOR-LAPTOP")
    record(sc, "SC3-FIXED-IP", "guest", "Fix (NET-CHG-002): port back in VLAN 50, renew", "GUEST address", lease["ip"] if lease else "no lease",
           bool(lease) and lease["ip"].startswith("10.10.50."), "switch-port-plan.csv")
    state, _ = tcp("guest", "10.10.30.20", 445)
    record(sc, "SC3-FIXED-SMB", "guest", "Visitor reaches TC-FS01:445", "filtered", state, state == "filtered", "GUEST 3")

    sc = "SC-NET-004"
    routed = ["10", "20", "30", "40", "50"]
    write_dnsmasq(vlans, routed, staff_dns="10.10.30.99")                              # typo in the STAFF scope
    start_dnsmasq()
    lease = dhcp("staff", "TC-LT-001")
    dns = lease["dns"] if lease else "-"
    pinged = ping("staff", "1.1.1.1")
    names = resolve("staff", "www.microsoft.com")
    record(sc, "SC4-BROKEN-DNSOPT", "staff", "Inject: STAFF option 6 = 10.10.30.99", "10.10.30.99", dns, dns == "10.10.30.99", "sc-net-004-internet-by-ip-not-by-name.md")
    record(sc, "SC4-BROKEN-IP", "staff", "ping 1.1.1.1 (by IP)", "reply", "reply" if pinged else "no reply", pinged, "routing and NAT fine")
    record(sc, "SC4-BROKEN-NAME", "staff", "Resolve www.microsoft.com", "fails", ",".join(names) or "no answer", not names, "DNS is the problem")
    write_dnsmasq(vlans, routed)
    start_dnsmasq()
    lease = dhcp("staff", "TC-LT-001")
    names = resolve("staff", "www.microsoft.com")
    record(sc, "SC4-FIXED", "staff", "Fix: option 6 corrected, renew, resolve", "1.1.1.1", ",".join(names) or "no answer", "1.1.1.1" in names, "dhcp-configuration.md")

    sc = "SC-NET-006"
    inject("SC-NET-006", vlans)
    got = [dhcp(ns, h) for ns, h in (("guest", "VISITOR-LAPTOP"), ("guest2", "VISITOR-2"), ("phone", "VISITOR-PHONE"))]
    record(sc, "SC6-BROKEN", "phone", "Inject: guest pool shrunk to 2 addresses; 3rd guest device asks", "first two leased, phone no lease",
           ", ".join(g["ip"] if g else "no lease" for g in got), bool(got[0]) and bool(got[1]) and got[2] is None, "sc-net-006-guest-dhcp-pool-exhausted.md")
    log = open(f"{RUN}/dnsmasq.log").read() if os.path.exists(f"{RUN}/dnsmasq.log") else ""
    record(sc, "SC6-DIAG", "TC-FW01", "Diagnose: DHCP server log", "no address available", "found" if "no address available" in log else "not found",
           "no address available" in log, "Status -> DHCP Leases / system log")
    fix("SC-NET-006", vlans)
    g = dhcp("phone", "VISITOR-PHONE")
    record(sc, "SC6-FIXED", "phone", "Fix: pool restored to .50-.250, phone retries", "GUEST address", g["ip"] if g else "no lease",
           bool(g) and g["ip"].startswith("10.10.50."), "dhcp-configuration.md")

    sc = "SC-NET-007"
    inject("SC-NET-007", vlans)
    s_staff, _ = tcp("staff", "10.10.30.20", 445)
    s_prn, _ = tcp("prn01", "10.10.30.20", 445)
    s_mgmt, _ = tcp("admin", "10.10.30.20", 445)
    record(sc, "SC7-BROKEN", "staff/prn01", "Inject: alias HOST_FS = 10.10.30.21 (typo); SMB from STAFF and PRINTERS", "both filtered",
           f"staff {s_staff}, printer {s_prn}", s_staff == "filtered" and s_prn == "filtered", "sc-net-007-file-server-alias-typo.md")
    record(sc, "SC7-DIAG-SERVER", "admin", "Diagnose: is TC-FS01 up? (MGMT may reach anything)", "open", s_mgmt, s_mgmt == "open", "split the problem: server vs path")
    alias = sh(["nft", "list", "set", "inet", "tc", "HOST_FS"], ns="fw", record=True).stdout
    record(sc, "SC7-DIAG-ALIAS", "TC-FW01", "Diagnose: contents of alias HOST_FS", "10.10.30.21 (wrong)", " ".join(alias.split()), "10.10.30.21" in alias, "Firewall -> Aliases")
    fix("SC-NET-007", vlans)
    s_staff, _ = tcp("staff", "10.10.30.20", 445)
    s_prn, _ = tcp("prn01", "10.10.30.20", 445)
    record(sc, "SC7-FIXED", "staff/prn01", "Fix: alias corrected; SMB from STAFF and PRINTERS", "both open",
           f"staff {s_staff}, printer {s_prn}", s_staff == "open" and s_prn == "open", "firewall-rules.md section 1")

    sc = "SC-NET-008"
    inject("SC-NET-008", vlans)
    s_staff, _ = tcp("staff", "1.1.1.1", 443)
    s_fw, _ = tcp("fw", "1.1.1.1", 443)
    names = resolve("staff", "www.microsoft.com")
    record(sc, "SC8-BROKEN", "staff", "Inject: outbound NAT rule deleted; staff to 1.1.1.1:443", "filtered", s_staff, s_staff == "filtered", "sc-net-008-internet-down-nat.md")
    record(sc, "SC8-DIAG-WAN", "TC-FW01", "Diagnose: firewall itself to 1.1.1.1:443", "open (WAN is fine)", s_fw, s_fw == "open", "Diagnostics -> Test Port")
    record(sc, "SC8-DIAG-DNS", "staff", "Diagnose: names still resolve (resolver uses the WAN address)", "1.1.1.1", ",".join(names) or "no answer", "1.1.1.1" in names, "dns-design.md")
    nat = sh(["nft", "list", "chain", "inet", "tc", "postrouting"], ns="fw", record=True).stdout
    record(sc, "SC8-DIAG-NAT", "TC-FW01", "Diagnose: outbound NAT rules", "no masquerade", "masquerade present" if "masquerade" in nat else "no masquerade", "masquerade" not in nat, "Firewall -> NAT -> Outbound")
    fix("SC-NET-008", vlans)
    s_staff, banner = tcp("staff", "1.1.1.1", 443)
    record(sc, "SC8-FIXED", "staff", "Fix: outbound NAT restored; source seen by the internet", "open from 203.0.113.10", f"{s_staff} {banner}".strip(),
           s_staff == "open" and banner.endswith("203.0.113.10"), "inter-vlan-routing.md (NAT)")


ROUTED = ["10", "20", "30", "40", "50"]
EXERCISES = {
    "SC-NET-001": "Staff laptops on VLAN 20 get no IP address. Start on the 'staff' client.",
    "SC-NET-003": "A visitor's laptop on the meeting-room table port can open the file server.",
    "SC-NET-004": "Staff: Teams-style traffic by IP works, but no website opens.",
    "SC-NET-006": "Visitors' phones on TechCorp-Guest get no IP address (start on 'phone').",
    "SC-NET-007": "Nobody can open the S: drive and scans to the network folder fail.",
    "SC-NET-008": "The whole office says 'the internet is down'.",
}


def inject(sc, vlans):
    if sc == "SC-NET-001":
        sh(["bridge", "vlan", "del", "dev", "p41", "vid", "20"], record=True)
    elif sc == "SC-NET-003":
        sh(["bridge", "vlan", "del", "dev", "p26", "vid", "50"], record=True)
        sh(["bridge", "vlan", "add", "dev", "p26", "vid", "20", "pvid", "untagged"], record=True)
    elif sc == "SC-NET-004":
        write_dnsmasq(vlans, ROUTED, staff_dns="10.10.30.99")
        start_dnsmasq()
    elif sc == "SC-NET-006":
        write_dnsmasq(vlans, ROUTED, guest_range=("10.10.50.50", "10.10.50.51"))
        if os.path.exists(f"{RUN}/fw.leases"):
            os.remove(f"{RUN}/fw.leases")
        start_dnsmasq()
    elif sc == "SC-NET-007":
        sh(["nft", "flush", "set", "inet", "tc", "HOST_FS"], ns="fw", record=True)
        sh(["nft", "add", "element", "inet", "tc", "HOST_FS", "{ 10.10.30.21 }"], ns="fw", record=True)
    elif sc == "SC-NET-008":
        sh(["nft", "flush", "chain", "inet", "tc", "postrouting"], ns="fw", record=True)
        sh(["conntrack", "-F"], ns="fw", check=False)


def fix(sc, vlans):
    if sc == "SC-NET-006":
        write_dnsmasq(vlans, ROUTED)
        start_dnsmasq()
    elif sc == "SC-NET-007":
        sh(["nft", "flush", "set", "inet", "tc", "HOST_FS"], ns="fw", record=True)
        sh(["nft", "add", "element", "inet", "tc", "HOST_FS", "{ 10.10.30.20 }"], ns="fw", record=True)
    elif sc == "SC-NET-008":
        sh(["nft", "add", "rule", "inet", "tc", "postrouting", "oifname", "wan", "masquerade"], ns="fw", record=True)


def exercise(sc, vlans):
    """Hands-on mode: healthy network, one fault, then an interactive shell."""
    for ns, h in (("staff", "TC-LT-001"), ("guest", "VISITOR-LAPTOP"), ("admin", "IT-SERVICE-PORT")):
        dhcp(ns, h)
    inject(sc, vlans)
    banner = f"""
==================================================================
 TechCorp network lab - exercise {sc}
 Ticket: {EXERCISES[sc]}
------------------------------------------------------------------
 Hosts (namespaces): staff guest guest2 phone admin prn01 dc01 fs01
                     hv01 swmgmt fw isp      (switch = this shell)
 Run a command on a host:   ip netns exec staff <command>
   e.g. ip netns exec staff udhcpc -i eth0 -n -q -s {RUN}/udhcpc-script.sh
        ip netns exec staff nslookup www.microsoft.com
        ip netns exec staff nc -w 2 10.10.30.20 445
 Switch:   bridge vlan show          Firewall: ip netns exec fw nft list ruleset
 DHCP log: cat {RUN}/dnsmasq.log     Leases:   cat {RUN}/fw.leases
 Write-up and expected investigation: 14-scenarios/networking/
 Type 'exit' when done.
==================================================================
"""
    print(banner)
    subprocess.call(["sh"])


# ------------------------------------------------------------------ report
def snapshot():
    snaps = []
    for ns, cmd in (("host", ["bridge", "vlan", "show"]), ("fw", ["ip", "-br", "addr"]), ("fw", ["ip", "route"]),
                    ("fw", ["nft", "list", "ruleset"]), ("hv01", ["ip", "-br", "addr"])):
        p = sh(cmd, ns=None if ns == "host" else ns, check=False)
        snaps.append((ns, " ".join(cmd), p.stdout))
    leases = open(f"{RUN}/fw.leases").read() if os.path.exists(f"{RUN}/fw.leases") else ""
    snaps.append(("fw", "cat dnsmasq leases", leases))
    return snaps


def write_report(outdir, snaps, started):
    os.makedirs(outdir, exist_ok=True)
    with open(os.path.join(outdir, "lab-results.csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(RESULTS[0].keys()))
        w.writeheader()
        w.writerows(RESULTS)
    passed = sum(r["Result"] == "PASS" for r in RESULTS)
    failed = len(RESULTS) - passed
    lines = [
        "# Network Container Lab – Evidence Report",
        "",
        "| Field | Value |",
        "|---|---|",
        "| Document ID | NET-RPT-001 |",
        f"| Run (UTC) | {started:%Y-%m-%d %H:%M} |",
        f"| Kernel | {platform.release()} |",
        f"| Result | **{passed} PASS / {failed} FAIL** |",
        "| Generated by | `02-network-infrastructure/container-lab/netlab.py` – do not edit by hand |",
        "",
        "Emulation of the Milestone 4 design (Linux bridge + namespaces + nftables + dnsmasq),",
        "built from `switch-port-plan.csv` and `vlan-subnets.csv`. It proves the design;",
        "it is not pfSense / Cisco IOS evidence ([container-lab README](../../02-network-infrastructure/container-lab/README.md)).",
        "",
    ]
    for group in dict.fromkeys(r["Group"] for r in RESULTS):
        lines += [f"## {group}", "", "| Id | Source | Check | Expected | Actual | Result | Reference |", "|---|---|---|---|---|---|---|"]
        for r in (x for x in RESULTS if x["Group"] == group):
            act = r["Actual"].replace("|", "/")
            check = re.sub(r"(?<![`\w.])(www\.[\w.-]+)", r"`\1`", r["Check"])  # host names in code spans, not bare URLs (MD034)
            lines.append(f"| {r['Id']} | {r['Source']} | {check} | {r['Expected']} | {act} | {'✅' if r['Result'] == 'PASS' else '❌'} {r['Result']} | {r['Reference']} |")
        lines.append("")
    lines += ["## Configuration snapshots", ""]
    for ns, cmd, out in snaps:
        lines += [f"### `{cmd}` ({ns})", "", "```text", out.expandtabs(4).rstrip() or "(empty)", "```", ""]
    lines += ["## Fault-scenario transcript", ""]
    for ns, cmd, out in LOG:
        lines += [f"- `{ns}$ {cmd}`" + (f" → `{out.strip().splitlines()[-1][:120].strip()}`" if out.strip() else "")]
    with open(os.path.join(outdir, "lab-report.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    return passed, failed


def main():
    global ROOT
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=os.path.abspath(os.path.join(HERE, "..", "..")))
    ap.add_argument("--out", default="/out")
    ap.add_argument("--exercise", choices=sorted(EXERCISES), help="inject one fault and open a shell")
    args = ap.parse_args()
    ROOT = args.root
    started = datetime.datetime.now(datetime.timezone.utc)
    os.makedirs(RUN, exist_ok=True)
    subprocess.run(["cp", f"{HERE}/udhcpc-script.sh", f"{RUN}/udhcpc-script.sh"], check=True)
    os.chmod(f"{RUN}/udhcpc-script.sh", 0o755)
    if args.exercise:
        try:
            vlans, _ = build()
            exercise(args.exercise, vlans)
        finally:
            for p in PROCS:
                if p.poll() is None:
                    p.terminate()
        return
    try:
        vlans, _ = build()
        baseline_tests(vlans)
        fault_scenarios(vlans)
        snaps = snapshot()
        passed, failed = write_report(args.out, snaps, started)
    finally:
        for p in PROCS:
            if p.poll() is None:
                p.terminate()
    print(f"{passed} PASS / {failed} FAIL - report in {args.out}")
    for r in RESULTS:
        if r["Result"] == "FAIL":
            print(f"FAIL {r['Id']}: {r['Check']} expected {r['Expected']} got {r['Actual']}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
