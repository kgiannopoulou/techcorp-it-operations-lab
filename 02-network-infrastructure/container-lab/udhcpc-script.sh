#!/bin/sh
# udhcpc hook for the TechCorp container lab: record the lease, apply nothing.
# netlab.py reads /run/lab/<namespace>.lease and configures the interface itself,
# so the evidence shows exactly what the DHCP server offered.
case "$1" in
  bound|renew)
    {
      echo "ip=$ip"
      echo "subnet=$subnet"
      echo "router=$router"
      echo "dns=$dns"
      echo "domain=$domain"
      echo "lease=$lease"
      echo "serverid=$serverid"
    } > "/run/lab/${LAB_NS}.lease"
    ;;
esac
exit 0
