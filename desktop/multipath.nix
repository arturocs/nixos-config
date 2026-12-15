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

  # Domains (subdomains included) whose traffic always uses WiFi while it is up.
  # dnsmasq records the addresses it resolves for them in nftables sets; packets
  # to those addresses are marked, routed through the WiFi table and SNATed to
  # the WiFi address. Apps that bypass the system resolver (DNS-over-HTTPS) are
  # not covered. BitTorrent peers are bare IPs, so torrents can't be matched by
  # domain: bind the torrent client to wlp12s0 instead.
  wifiOnlyDomains = [
    # Steam
    "steamcontent.com"
    "steampipe.akamaized.net"
    "steamstatic.com"
    "steamusercontent.com"
    "steampowered.com"
    # Hugging Face (LFS/Xet downloads come from *.hf.co)
    "huggingface.co"
    "hf.co"
    # Nix binary caches
    "cache.nixos.org"
    "cache.nixos-cuda.org"
    "cachix.org"
    # Real-Debrid (downloads are served from *.download.real-debrid.com and rdeb.io)
    "real-debrid.com"
    "rdeb.io"
  ];
  wifiMark = "0x7769";
  nftTable = "wifionly";

  wifiOnlyFor = fam: lib.concatStringsSep " " (lib.filter (d: lib.hasInfix ":" d == (fam == "6")) wifiOnly);

  # Policy routing tables/rule priorities start here (one per link, per family).
  tableBase = 100;

  nftRules = pkgs.writeText "wifi-only.nft" ''
    table inet ${nftTable}
    delete table inet ${nftTable}
    table inet ${nftTable} {
      # Filled by dnsmasq with addresses of wifiOnlyDomains.
      set dns4 { type ipv4_addr; }
      set dns6 { type ipv6_addr; }

      chain output {
        type route hook output priority mangle; policy accept;
        ip daddr @dns4 meta mark set ${wifiMark}
        ip6 daddr @dns6 meta mark set ${wifiMark}
      }

      # The source address was picked before marking and may belong to the PLC link.
      chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        meta mark ${wifiMark} oifname "${wifiDev}" masquerade
      }
    }
  '';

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
      while ${ip} -$fam rule del priority ${toString tableBase} 2>/dev/null; do :; done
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

        if [ "$dev" = ${wifiDev} ]; then
          wifigw=$gw
          # Traffic to wifiOnlyDomains, marked by nftables.
          ${ip} -$fam rule add priority ${toString tableBase} fwmark ${wifiMark} lookup $table
        fi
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
  # Use NetworkManager's dnsmasq as the local resolver, so it can fill the nftables sets.
  networking.networkmanager.dns = "dnsmasq";
  environment.etc."NetworkManager/dnsmasq.d/wifi-only.conf".text = ''
    nftset=/${lib.concatStringsSep "/" wifiOnlyDomains}/4#inet#${nftTable}#dns4,6#inet#${nftTable}#dns6
  '';

  # Standalone table instead of networking.nftables, which blacklists ip_tables (used by Docker).
  systemd.services.wifi-only-nftables = {
    description = "nftables sets and marks for WiFi-only domains";
    wantedBy = ["multi-user.target"];
    before = ["NetworkManager.service"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.nftables}/bin/nft -f ${nftRules}";
      ExecStop = "${pkgs.nftables}/bin/nft delete table inet ${nftTable}";
    };
  };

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
