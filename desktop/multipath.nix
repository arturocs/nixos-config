# Per-connection load balancing (ECMP) across WiFi and the PLC ethernet link.
#
# Both links reach the same router in the same subnet. When both are up, a
# multipath default route spreads new connections across them, and per-link
# policy routing keeps each connection on the link that owns its source
# address, so uploads and downloads of one connection use the same link.
# A single connection never goes faster than the link it lands on.
{
  lib,
  pkgs,
  ...
}: let
  ip = "${pkgs.iproute2}/bin/ip";
  awk = "${pkgs.gawk}/bin/awk";

  # "device:weight". Weights roughly match real throughput (WiFi ~100 Mbps, PLC ~50 Mbps).
  links = "${wifiDev}:2 enp11s0:1";

  # Destinations (IP or CIDR, IPv4 or IPv6) that always use WiFi while it is up,
  # whatever the multipath route would pick. Domain names are not supported.
  wifiOnly = [
  ];
  wifiDev = "wlp12s0";
  wifiOnlyFor = fam: lib.concatStringsSep " " (lib.filter (d: lib.hasInfix ":" d == (fam == "6")) wifiOnly);

  # Policy routing tables/rule priorities start here (one per link, per family).
  tableBase = 100;

  ecmpScript = pkgs.writeShellScript "ecmp-default-route" ''
    set -u

    case "''${2:-}" in
      up | down | dhcp4-change | dhcp6-change) ;;
      *) exit 0 ;;
    esac

    sync_family() {
      fam=$1      # 4 or 6
      gwproto=$2  # protocol of NetworkManager's own default route (dhcp or ra)
      table=${toString tableBase}
      nexthops=""
      count=0
      wifigw=""
      pinned=$3

      for spec in ${links}; do
        dev=''${spec%%:*}
        weight=''${spec##*:}
        table=$((table + 1))

        # Drop previous per-link state; rebuilt below if the link is still usable.
        while ${ip} -$fam rule del priority $table 2>/dev/null; do :; done
        ${ip} -$fam route flush table $table 2>/dev/null

        gw=$(${ip} -$fam route show default dev "$dev" proto "$gwproto" | ${awk} '{print $3; exit}')
        [ -n "$gw" ] || continue
        addrs=$(${ip} -$fam -o addr show dev "$dev" scope global | ${awk} '{print $4}')
        [ -n "$addrs" ] || continue

        # On-link subnets, so LAN traffic from this link's address stays direct.
        nets=$(${ip} -$fam route show dev "$dev" | ${awk} '$1 !~ /^(default|nexthop|fe80|multicast|local|broadcast|unreachable)/ && !/proto static/ {print $1}')
        for net in $nets; do
          ${ip} -$fam route replace "$net" dev "$dev" table $table
        done
        ${ip} -$fam route replace default via "$gw" dev "$dev" table $table

        for cidr in $addrs; do
          ${ip} -$fam rule add priority $table from "''${cidr%/*}" lookup $table
        done

        [ "$dev" = ${wifiDev} ] && wifigw=$gw
        nexthops="$nexthops nexthop via $gw dev $dev weight $weight"
        count=$((count + 1))
      done

      if [ "$count" -ge 2 ]; then
        ${ip} -$fam route replace default proto static metric 10 $nexthops
      else
        ${ip} -$fam route del default proto static metric 10 2>/dev/null || true
      fi

      for dest in $pinned; do
        if [ -n "$wifigw" ]; then
          ${ip} -$fam route replace "$dest" via "$wifigw" dev ${wifiDev} proto static metric 10
        else
          ${ip} -$fam route del "$dest" proto static metric 10 2>/dev/null || true
        fi
      done
    }

    sync_family 4 dhcp "${wifiOnlyFor "4"}"
    sync_family 6 ra "${wifiOnlyFor "6"}"
  '';
in {
  networking.networkmanager.dispatcherScripts = [
    {
      source = ecmpScript;
      type = "basic";
    }
  ];

  boot.kernel.sysctl = {
    # Hash on ports too, so connections to different services spread across links.
    "net.ipv4.fib_multipath_hash_policy" = 1;
    "net.ipv6.fib_multipath_hash_policy" = 1;
    # Two interfaces in one subnet: each must answer ARP only for its own address,
    # or the router may send one link's traffic to the other link's MAC.
    "net.ipv4.conf.all.arp_ignore" = 1;
    "net.ipv4.conf.all.arp_announce" = 2;
    # Loose reverse-path filtering; strict mode drops replies with a multipath default.
    "net.ipv4.conf.all.rp_filter" = 2;
    "net.ipv4.conf.default.rp_filter" = 2;
  };
}
