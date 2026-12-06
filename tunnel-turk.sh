#!/usr/bin/env bash
: "${EMBED_LINK:=}"
[[ -z $EMBED_LINK && -n ${1:-} ]] && EMBED_LINK=$1   # link passed on the command line = automatic foreign setup
REPO_RAW="https://raw.githubusercontent.com/hamedstajloo/Tanel-Turk/main/tunnel-turk.sh"
set -u
VERSION="2.1.0"
[[ $EUID -ne 0 ]] && { echo "Run as root"; exit 1; }

# ───────── colors ─────────
C_H=$'\e[1;91m'; C_N=$'\e[0;91m'; C_W=$'\e[1;97m'; C_D=$'\e[38;5;246m'
C_OK=$'\e[1;92m'; C_ER=$'\e[1;31m'; C_B=$'\e[1;95m'; C_0=$'\e[0m'

CONF=/etc/tunnel; BIN=/usr/local/bin; TDIR=$CONF/t
mkdir -p "$TDIR" "$CONF/dl"
NAME=""; TD=""; SVC=""; SEL=""; TUNS=()
IPV6=0; BH_OPTS=""; CRON_D=/etc/cron.d; UDP_OK=0; MODE="";
[[ -f "$0" ]] && cp -f "$0" "$CONF/tunnel.sh" 2>/dev/null

ok(){ printf '%s✔ %s%s\n' "$C_OK" "$1" "$C_0"; }
err(){ printf '%s✘ %s%s\n' "$C_ER" "$1" "$C_0"; }
title(){ printf '\n%s%s%s\n\n' "$C_H" "$1" "$C_0"; }
opt(){ printf '    %s%s)%s %s%-12s%s %s%s%s\n' "$C_N" "$1" "$C_0" "$C_W" "$2" "$C_0" "$C_D" "${3:-}" "$C_0"; }
pick(){ local m=$1; while true; do
  printf '\n%sEnter your choice%s (0 to go back): ' "$C_D" "$C_0"; read -r CH
  [[ $CH =~ ^[0-9]+$ ]] && (( CH <= m )) && return; done; }
ask(){ local d="${2:-}"; printf '%s%s%s' "$C_W" "$1" "$C_0"
  [[ -n $d ]] && printf ' %s[%s]%s' "$C_D" "$d" "$C_0"; printf ': '
  read -r REPLY; REPLY=${REPLY:-$d}; }

W=52
grad(){ local s="$1" n=${#1} i t
  for ((i=0;i<n;i++)); do t=$(( n>1 ? i*100/(n-1) : 0 ))
    printf '\e[1;38;2;%d;%d;%dm%s' $((150*t/100)) $((170-110*t/100)) $((255-25*t/100)) "${s:i:1}"; done
  printf '\e[0m'; }
dashes(){ printf '─%.0s' $(seq 1 "$1"); }
hline(){ grad "$(dashes $W)"; echo; }
pad(){ printf '%*s' "$1" ''; }
banner(){ printf '\033[2J\033[3J\033[H'; echo
  local t="T  U  N  N  E  L    T  U  R  K"
  grad "$(dashes 10)"; printf ' '; grad "$t"; printf ' '; grad "$(dashes 10)"; echo; echo
  local sub="Stable  •  Fast  •  Exclusive" ver="Version $VERSION"
  pad $(( (W-${#sub})/2 )); printf '\e[38;2;130;140;255m%s\e[0m\n' "$sub"
  pad $(( (W-${#ver})/2 )); printf '\e[38;2;110;110;150m%s\e[0m\n' "$ver"
  echo; hline; echo
}
row(){ printf '  \e[1;97m[%s]\e[0m \e[1;38;2;%d;%d;%dm%s %s\e[0m\n' "$1" "$3" "$4" "$5" "$2" "$6"; }
main_menu(){ banner
  row 1 "⚙" 255 190 40  "Setup Tunnel"
  row 2 "❐" 0 210 230   "Manage Tunnels"
  row 3 "⚡" 235 90 170  "Speed & Ping Test"
  row 4 "▣" 40 220 120  "Tunnel Status"
  row 5 "↻" 60 150 255  "Restart Tunnel"
  row 6 "✖" 240 70 90   "Uninstall Script"
  row 7 "✚" 255 150 60  "Diagnose"
  row 0 "⏻" 140 120 255 "Exit"
  echo; hline
  printf '\n\e[1;38;2;40;220;120m➜ Please select an option : \e[0m'; read -r CH; }
pause(){ printf '\n%sPress Enter to return...%s' "$C_D" "$C_0"; read -r _; }
use_tunnel(){ NAME=$1; TD=$TDIR/$1; SVC=tunnel-$1; }
getm(){ grep -m1 "^$1=" $TD/meta 2>/dev/null | cut -d= -f2-; }
meta_of(){ grep -m1 "^$2=" "$TDIR/$1/meta" 2>/dev/null | cut -d= -f2-; }
tun_names(){ local d; TUNS=(); for d in "$TDIR"/*/; do [[ -f ${d}meta ]] && TUNS+=("$(basename "$d")"); done; }
need_tunnel(){ tun_names; (( ${#TUNS[@]} )) && return 0
  err "No tunnel installed yet"
  [[ -f $CONF/meta ]] && printf '%sAn old single-tunnel install was found: use Uninstall Script (option 6) to remove it, then set up again.%s\n' "$C_D" "$C_0"
  pause; return 1; }
tun_list(){ local i=0 n st
  for n in "${TUNS[@]}"; do i=$((i+1))
    if systemctl is-active --quiet "tunnel-$n"; then st="${C_OK}● active${C_0}"; else st="${C_ER}● down${C_0}"; fi
    printf '  %s[%d]%s %s%-16s%s %s%-7s %-8s ports:%s%s  %s\n' \
      "$C_N" "$i" "$C_0" "$C_W" "$n" "$C_0" "$C_D" "$(meta_of "$n" ROLE)" "$(meta_of "$n" PROTO)" "$(meta_of "$n" PORTS)" "$C_0" "$st"
  done; }
choose_tunnel(){ local allow=${1:-} a
  tun_names; tun_list
  [[ -n $allow ]] && printf '\n  %s[A]%s %sDelete ALL tunnels%s\n' "$C_ER" "$C_0" "$C_W" "$C_0"
  while true; do
    printf '\n%sEnter tunnel number%s (0 to go back): ' "$C_D" "$C_0"; read -r a
    [[ $a == 0 ]] && return 1
    [[ -n $allow && $a =~ ^[Aa]$ ]] && { SEL=all; return 0; }
    [[ $a =~ ^[0-9]+$ ]] && (( a >= 1 && a <= ${#TUNS[@]} )) && { SEL=${TUNS[a-1]}; return 0; }
  done; }

# Show link: print again the command to paste on the FOREIGN server (Iran-side tunnels only). Nothing is changed or restarted.
show_link(){ banner; title "Link · $NAME"
  if [[ $(getm ROLE) != iran ]]; then
    err "The link is created on the Iran server. Open this menu there."; pause; return; fi
  load_state || { err "Saved link not found for this tunnel"; pause; return; }
  # keep the auto-restart choice in the link in sync with the current cron setting
  local cl i; cl=$(cron_label "$NAME"); AR=0
  local -a LB=("" "every 30 minutes" "every hour" "every 3 hours" "every 6 hours" "every 12 hours" "every 24 hours")
  for i in 1 2 3 4 5 6; do [[ $cl == "${LB[$i]}" ]] && AR=$i; done
  local LINK; LINK=$(make_link peer)
  printf '%sRun this on the FOREIGN server:%s\n%sbash <(curl -Ls %s) %s%s\n\n' "$C_W" "$C_0" "$C_OK" "$REPO_RAW" "$LINK" "$C_0"
  printf '%sThis command contains your secrets — keep it private.%s\n' "$C_D" "$C_0"
  pause; }

manage(){ banner; need_tunnel || return; title "Manage Tunnels"
  choose_tunnel || return; use_tunnel "$SEL"
  banner
  printf '  %sName:%s %s   %sRole:%s %s   %sType:%s %s   %sPorts:%s %s\n' "$C_D" "$C_W" "$NAME" "$C_D" "$C_W" "$(getm ROLE)" "$C_D" "$C_W" "$(getm PROTO)" "$C_D" "$C_W" "$(getm PORTS)"
  title "Manage · $NAME"; opt 1 "Logs"; opt 2 "Stop"; opt 3 "Start"; opt 4 "Edit" "name, token, ports, tunnel port"
  local cl; cl=$(cron_label "$NAME"); opt 5 "Config" "view the config files"; opt 6 "Auto-restart" "${cl:-off}"; opt 7 "Guard" "firewall: only the other server may connect"; opt 8 "Delete" "remove this tunnel and its config"; opt 9 "Show link" "print the foreign-server command again"; pick 9
  case $CH in
    1) journalctl -u "$SVC" -n 30 --no-pager; pause;;
    2) systemctl stop "$SVC"; ok "Stopped"; sleep 1;;
    3) systemctl start "$SVC"; ok "Started"; sleep 1;;
    4) tun_edit;;
    5) view_conf;;
    6) tun_cron;;
    7) guard_menu;;
    8) ask "Delete tunnel '$NAME' and its config? (y/N)" "N"
       [[ $REPLY =~ ^[Yy]$ ]] || return
       del_one "$NAME"; systemctl daemon-reload; ok "Tunnel '$NAME' deleted"; pause;;
    9) show_link;;
  esac; }
tcp_ping(){ local s e; s=$(date +%s%N)
  timeout 4 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null || return 1
  e=$(date +%s%N); echo $(( (e-s)/1000000 )); }
tun_speed(){ banner; need_tunnel || return; title "Speed & Ping Test"
  choose_tunnel || return; use_tunnel "$SEL"; echo
  PROTO=$(getm PROTO); TPORT=$(getm TPORT); load_state
  local role peer thost="" i ms n=0 out
  role=$(getm ROLE); peer=$(getm PEER)
  [[ -z $peer ]] && { ask "Other server IP"; peer=$REPLY; }

  printf '%s1) ICMP ping → %s%s\n' "$C_W" "$peer" "$C_0"
  if out=$(ping -c 4 -W 2 "$peer" 2>&1); then printf '%s\n' "$out" | tail -2
  else err "No ICMP reply (many servers block ping; this alone does not mean the tunnel is down)"; fi

  case $PROTO in
    grpc) [[ $role == iran ]] && thost=$peer || thost=127.0.0.1;;
    tcp|tcpmux|ws|wsmux|wss|wssmux) [[ $role == foreign ]] && thost=$peer;;
  esac
  if is_wg; then
    wg_vars; local inner=$WG_S; [[ $role == foreign ]] && inner=$WG_C
    printf '\n%s2) Ping THROUGH the tunnel → %s (%s)%s\n' "$C_W" "$inner" "$WG_IF" "$C_0"
    if out=$(ping -c 4 -W 2 -I "$WG_IF" "$inner" 2>&1); then printf '%s\n' "$out" | tail -2; ok "The tunnel carries traffic"
    else err "No reply through the tunnel: run Diagnose on both servers (handshake / udp2raw / firewall)"; fi
  elif [[ $PROTO == gre || $PROTO == ipip ]]; then
    local inner=$TUN_REMOTE; [[ $role == foreign ]] && inner=$TUN_LOCAL
    printf '\n%s2) Ping THROUGH the tunnel → %s (%s)%s\n' "$C_W" "$inner" "$TUN_IF" "$C_0"
    ip link show "$TUN_IF" >/dev/null 2>&1 || err "Interface $TUN_IF does not exist (service not started? kernel module missing?) → journalctl -u $SVC -n 30"
    if out=$(ping -c 4 -W 2 -I "$TUN_IF" "$inner" 2>&1); then printf '%s\n' "$out" | tail -2; ok "The tunnel carries traffic"
    else err "No reply through the tunnel. Check: the other side is running; the provider/cloud firewall allows $([[ ${ENCAP:-raw} == fou ]] && echo "UDP port $TPORT" || echo "IP protocol $([[ $PROTO == gre ]] && echo 47 || echo 4) (not TCP/UDP)"); the path does not filter it"; fi
  elif [[ -n $thost ]]; then
    printf '\n%s2) TCP connect → %s:%s%s\n' "$C_W" "$thost" "$TPORT" "$C_0"
    for i in 1 2 3 4; do
      if ms=$(tcp_ping "$thost" "$TPORT"); then n=$((n+1)); printf '   %s ms\n' "$ms"; else printf '   timeout\n'; fi; done
    (( n )) && ok "Tunnel port is reachable ($n/4)" || err "Tunnel port $TPORT is NOT reachable: check the firewall (ufw / cloud panel) and that the other side is running"
  else
    printf '\n%s2) Is the tunnel port listening here?%s\n' "$C_W" "$C_0"
    ss -lntu 2>/dev/null | grep -q ":$TPORT " && ok "Port $TPORT is listening" || err "Nothing listens on $TPORT (or it is a UDP/reverse tunnel waiting for the other side)"
  fi

  printf '\n%sInternet download speed of this server:%s ' "$C_W" "$C_0"
  curl -s -o /dev/null -m 20 -w '%{speed_download}' "https://speed.cloudflare.com/__down?bytes=25000000" | awk '{printf "%.1f Mbit/s\n",$1*8/1e6}'
  pause; }
tun_status(){ banner; need_tunnel || return; title "Tunnel Status"
  choose_tunnel || return; use_tunnel "$SEL"; echo
  systemctl is-active --quiet "$SVC" && ok "Active" || err "Not running"
  printf '\n%sName:%s %s  %sRole:%s %s  %sType:%s %s  %sTunnel port:%s %s\n\n' "$C_D" "$C_W" "$NAME" "$C_D" "$C_W" "$(getm ROLE)" "$C_D" "$C_W" "$(getm PROTO)" "$C_D" "$C_W" "$(getm TPORT)"
  systemctl status "$SVC" --no-pager -l 2>/dev/null | head -12; pause; }
tun_restart(){ banner; need_tunnel || return; title "Restart Tunnel"
  choose_tunnel || return; use_tunnel "$SEL"
  systemctl restart "$SVC"; sleep 2
  systemctl is-active --quiet "$SVC" && ok "Restarted" || err "Failed → journalctl -u $SVC -n 30"; pause; }
del_one(){ systemctl disable --now "tunnel-$1" >/dev/null 2>&1; rm -f "/etc/systemd/system/tunnel-$1.service" "/etc/letsencrypt/renewal-hooks/deploy/tunnel-$1.sh"
  use_tunnel "$1"; clean_links; rm -f "$(cron_file "$1")"; rm -rf "$TDIR/$1"; guard_apply; }
del_legacy(){ systemctl disable --now tunnel >/dev/null 2>&1; rm -f /etc/systemd/system/tunnel.service
  find $CONF -mindepth 1 -maxdepth 1 ! -name tunnel.sh ! -name t -delete 2>/dev/null; }
tun_delete(){ banner; title "Delete Tunnel"; tun_names
  if (( ${#TUNS[@]} == 0 )) && [[ -f $CONF/meta ]]; then
    ask "Remove the old single-tunnel install? (y/N)" "N"
    [[ $REPLY =~ ^[Yy]$ ]] && { del_legacy; systemctl daemon-reload; ok "Old tunnel removed"; pause; }
    return
  fi
  need_tunnel || return
  choose_tunnel all || return
  if [[ $SEL == all ]]; then
    ask "Delete ALL ${#TUNS[@]} tunnels and their configs? (y/N)" "N"
    [[ $REPLY =~ ^[Yy]$ ]] || return
    local n; for n in "${TUNS[@]}"; do del_one "$n"; done
    [[ -f $CONF/meta ]] && del_legacy
    systemctl daemon-reload; ok "All tunnels deleted"
  else
    ask "Delete tunnel '$SEL' and its config? (y/N)" "N"
    [[ $REPLY =~ ^[Yy]$ ]] || return
    del_one "$SEL"; systemctl daemon-reload; ok "Tunnel '$SEL' deleted"
  fi; pause; }

tun_uninstall(){ banner; title "Uninstall Script"; tun_names
  printf '%sThis removes ALL tunnels and their configs, the tools this script installed\n(backhaul, speederv2, udp2raw, xray), the guard firewall rules and the script itself.%s\n\n' "$C_D" "$C_0"
  ask "Type YES to uninstall everything" ""
  [[ $REPLY == YES ]] || { err "Cancelled"; sleep 1; return; }
  local n IPT
  for n in "${TUNS[@]}"; do del_one "$n"; done
  [[ -f $CONF/meta ]] && del_legacy
  clean_links
  # guard firewall chain + its boot unit
  systemctl disable --now tunnel-guard >/dev/null 2>&1; rm -f /etc/systemd/system/tunnel-guard.service
  for IPT in iptables ip6tables; do command -v $IPT >/dev/null || continue
    $IPT -w -D INPUT -j TUNNEL-GUARD 2>/dev/null; $IPT -w -F TUNNEL-GUARD 2>/dev/null; $IPT -w -X TUNNEL-GUARD 2>/dev/null; done
  rm -f /etc/systemd/system/tunnel-*.service "$CRON_D"/tunnel-* 2>/dev/null
  rm -f "$BIN/backhaul" "$BIN/speederv2" "$BIN/tunnel-udp2raw" "$BIN/tunnel-xray"
  systemctl daemon-reload
  local self; self=$(readlink -f "$0" 2>/dev/null)
  rm -rf "$CONF"
  [[ -n $self && -f $self && $self != /dev/* && $self != /proc/* ]] && rm -f "$self"
  ok "Tunnel Turk is completely removed"; echo; exit 0; }

# ───────── helpers ─────────
rand_tok(){ openssl rand -base64 192 | tr -dc 'A-Za-z0-9' | head -c 64; }
rand_port(){ shuf -i 20000-59999 -n1; }
clean_name(){ local n; n=$(printf '%s' "$1" | tr -cd 'A-Za-z0-9._-' | head -c 24)
  echo "${n:-tunnel-$(openssl rand -hex 2)}"; }
mask(){ local s=$1; (( ${#s} > 10 )) && printf '%s…%s' "${s:0:6}" "${s: -4}" || printf '%s' "$s"; }
ports_arr(){ local o="" p; for p in ${1//,/ }; do o+="\"$p\","; done; echo "[${o%,}]"; }
arch(){ case $(uname -m) in x86_64) echo amd64;; aarch64|arm64) echo arm64;; *) echo unsupported;; esac; }
valid_port(){ [[ $1 =~ ^[0-9]+$ ]] && (( $1 >= 1 && $1 <= 65535 )); }
valid_ports(){ local p; [[ $1 =~ ^[0-9]+(,[0-9]+)*$ ]] || return 1
  for p in ${1//,/ }; do valid_port "$p" || return 1; done; }

# ───────── address helpers (IPv4 / IPv6) ─────────
fmt_hp(){ local h=$1 p=$2; [[ $h == *:* && $h != \[* ]] && printf '[%s]:%s' "$h" "$p" || printf '%s:%s' "$h" "$p"; }
has_v6(){ [[ -s /proc/net/if_inet6 ]] && [[ $(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null || echo 1) != 1 ]]; }
# "host" part of host:port for Backhaul (falls back to IPv4 when this server has no IPv6)
baddr(){ [[ ${IPV6:-0} == 1 ]] && has_v6 && echo "[::]" || echo "0.0.0.0"; }
# Xray's "listen" field must NOT have brackets
xaddr(){ [[ ${IPV6:-0} == 1 ]] && has_v6 && echo "::" || echo "0.0.0.0"; }
valid_ip4(){ local IFS=. a x; read -ra a <<<"$1"; [[ ${#a[@]} == 4 ]] || return 1
  for x in "${a[@]}"; do [[ $x =~ ^[0-9]{1,3}$ ]] && (( 10#$x <= 255 )) || return 1; done; }
valid_ip6(){ [[ $1 == *:* && $1 =~ ^[0-9A-Fa-f:.]+$ ]]; }
valid_ip(){ valid_ip4 "$1" || valid_ip6 "$1"; }
valid_ip_list(){ local x; [[ -n $1 ]] || return 1
  for x in ${1//,/ }; do x=${x%%/*}; valid_ip "$x" || return 1; done; }
ask_ip(){ local d=${2:-}
  while true; do ask "$1" "$d"; valid_ip "$REPLY" && return; err "Enter a valid IPv4 or IPv6 address"; done; }

# ───────── local ports ─────────
port_users(){ local f=-ltnpH; [[ $1 == udp ]] && f=-lunpH
  ss $f "( sport = :$2 )" 2>/dev/null | head -3; }
free_lport(){ local p i; for i in 1 2 3 4 5 6 7 8; do p=$(rand_port)
    [[ -z $(port_users tcp "$p") && -z $(port_users udp "$p") ]] && { echo "$p"; return; }; done; echo "$p"; }
# let the forwarded ports through ufw (only when ufw is active)
open_ports(){ local p l
  command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q active || return 0
  for p in ${1//,/ }; do l=${p%%=*}; [[ $l == *.*:* ]] && continue; l=${l%%:*}
    if [[ $l == *-* ]]; then l=${l/-/:}; ufw allow "$l/tcp" >/dev/null 2>&1; ufw allow "$l/udp" >/dev/null 2>&1
    else ufw allow "$l" >/dev/null 2>&1; fi
  done; }

# self-signed ECDSA certificate WITH a subjectAltName (modern TLS stacks reject CN-only certs)
mk_cert(){ local cn=$1 key=$2 crt=$3 c r; c=$(mktemp /tmp/tun.cnf.XXXXXX)
  printf '[req]\ndistinguished_name=dn\nx509_extensions=v3\nprompt=no\n[dn]\nCN=%s\n[v3]\nsubjectAltName=DNS:%s\nbasicConstraints=CA:FALSE\n' "$cn" "$cn" >"$c"
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 3650 -config "$c" -keyout "$key" -out "$crt" >/dev/null 2>&1; r=$?
  rm -f "$c"; (( r == 0 )) && [[ -s $crt && -s $key ]]; }

# ───────── downloads (verified: local file → GitHub → mirrors) ─────────
DLDIR=$CONF/dl; MIRRORS_FILE=$CONF/mirrors.txt; MIRRORS=()
export GIT_TERMINAL_PROMPT=0
load_mirrors(){ local m; MIRRORS=()
  if [[ -f $MIRRORS_FILE ]]; then
    while IFS= read -r m; do [[ $m =~ ^https?:// ]] && MIRRORS+=("$m"); done <"$MIRRORS_FILE"
  fi
  MIRRORS+=("https://ghfast.top/" "https://gh-proxy.com/" "https://ghproxy.net/" "https://mirror.ghproxy.com/"); }
need_arch(){ [[ $(arch) != unsupported ]] || { err "Unsupported CPU: $(uname -m) (only x86_64 and arm64)"; return 1; }; }
is_elf(){ [[ -s ${1:-} ]] && [[ $(head -c4 "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n') == 7f454c46 ]]; }
find_elf(){ local x
  while IFS= read -r x; do is_elf "$x" && { echo "$x"; return 0; }; done \
    < <(find "$1" -type f -name "$2" ! -name "${3:-__none__}" 2>/dev/null)
  return 1; }
# a file is only accepted if it really is what we expect (no HTML error pages, no truncated archives)
dl_check(){ case $1 in
  elf) is_elf "$2" && (( $(stat -c%s "$2") > 100000 ));;
  tgz) tar -tzf "$2" >/dev/null 2>&1;;
  zip) unzip -tqq "$2" >/dev/null 2>&1;;
  *)   [[ -s $2 ]];;
esac; }
dl_hint(){ printf '%s  GitHub looks blocked/throttled from this server. Options:\n   1) upload the file to %s/ (scp / WinSCP) and run again: it is picked up automatically\n   2) GH_PROXY=https://your-mirror/ bash tunnel.sh\n   3) add working mirrors (one per line, ending with /) to %s%s\n' "$C_D" "$DLDIR" "$MIRRORS_FILE" "$C_0"; }

# dl <github-url> <dest-file> <elf|tgz|zip>   (returns 1 on failure, never exits the script)
dl(){ local url=$1 out=$2 kind=${3:-elf} base=${1##*/} d m tmp; local -a list
  for d in "$DLDIR" /root; do
    if [[ -s $d/$base ]] && dl_check "$kind" "$d/$base"; then
      printf '  %susing local file %s/%s%s\n' "$C_D" "$d" "$base" "$C_0"; cp -f "$d/$base" "$out"; return 0
    fi
  done
  load_mirrors; list=("")
  [[ -n ${GH_PROXY:-} ]] && list=("$GH_PROXY" "")
  list+=("${MIRRORS[@]}")
  tmp=$(mktemp /tmp/tun.dl.XXXXXX) || return 1
  for m in "${list[@]}"; do
    printf '  %s↓ %s ...%s ' "$C_D" "${m:-github.com}" "$C_0"
    rm -f "$tmp"
    if curl -fsSL --retry 2 --retry-delay 2 --connect-timeout 8 --max-time 600 \
         --speed-time 25 --speed-limit 2048 -o "$tmp" "${m}${url}" 2>/dev/null; then
      if dl_check "$kind" "$tmp"; then
        printf '%sok%s\n' "$C_OK" "$C_0"; cp -f "$tmp" "$out"; rm -f "$tmp"; return 0
      fi
      printf '%sinvalid/corrupt file%s\n' "$C_ER" "$C_0"
    else
      printf '%sfailed%s\n' "$C_ER" "$C_0"
    fi
  done
  rm -f "$tmp"; err "Could not download $base"; dl_hint; return 1; }

# ───────── packages ─────────
# Only the small basics are installed here. (The old version asked apt for "go"/"rustc"/"cargo" on EVERY run:
# "go" is not an apt package, so apt refused the whole list and unzip/curl were never installed. That is why
# xray could not be unpacked and the foreign side reported an Xray error.)
deps(){ local c a=() r=()
  for c in curl openssl unzip tar python3; do command -v "$c" >/dev/null || { a+=("$c"); r+=("$c"); }; done
  command -v ss       >/dev/null || { a+=(iproute2);     r+=(iproute); }
  command -v ping     >/dev/null || { a+=(iputils-ping); r+=(iputils); }
  command -v iptables >/dev/null || { a+=(iptables);     r+=(iptables); }
  if (( ${#a[@]} )); then
    printf '%s  installing: %s%s\n' "$C_D" "${a[*]}" "$C_0"
    if command -v apt-get >/dev/null; then
      export DEBIAN_FRONTEND=noninteractive
      apt-get install -y -qq "${a[@]}" >/dev/null 2>&1 || { apt-get update -qq >/dev/null 2>&1; apt-get install -y -qq "${a[@]}" >/dev/null 2>&1; }
    elif command -v dnf >/dev/null; then dnf install -y -q "${r[@]}" >/dev/null 2>&1
    elif command -v yum >/dev/null; then yum install -y -q "${r[@]}" >/dev/null 2>&1
    fi
  fi
  for c in curl openssl unzip tar; do
    command -v "$c" >/dev/null || { err "'$c' is missing and could not be installed. Run: apt install $c   then start again"; return 1; }
  done
  command -v python3  >/dev/null || printf '%s  python3 missing: the one-line foreign command will not work (the pasted link still does)%s\n' "$C_D" "$C_0"
  command -v iptables >/dev/null || printf '%s  iptables missing: the firewall guard cannot be enabled%s\n' "$C_D" "$C_0"
  return 0; }

# ───────── binaries ─────────
# have_bin <name> [version-arg]: installed, is a real executable, and (optionally) actually runs
have_bin(){ [[ -x $BIN/$1 ]] && is_elf "$BIN/$1" && { [[ -z ${2:-} ]] || timeout 5 "$BIN/$1" $2 >/dev/null 2>&1; }; }
get_elf(){ local name=$1 url=$2 vt=${3:-} t
  have_bin "$name" "$vt" && return 0; need_arch || return 1
  t=$(mktemp -d /tmp/tun.XXXXXX)
  dl "$url" "$t/$name" elf || { rm -rf "$t"; return 1; }
  install -m755 "$t/$name" "$BIN/$name"; rm -rf "$t"
  have_bin "$name" "$vt" || { err "$name was downloaded but does not run on this server"; rm -f "$BIN/$name"; return 1; }; }

get_backhaul(){ have_bin backhaul && return 0; need_arch || return 1
  local a t f; a=$(arch); t=$(mktemp -d /tmp/tun.XXXXXX)
  dl "https://github.com/Musixal/Backhaul/releases/latest/download/backhaul_linux_${a}.tar.gz" "$t/bh.tgz" tgz || { rm -rf "$t"; return 1; }
  tar -xzf "$t/bh.tgz" -C "$t" 2>/dev/null
  f=$(find_elf "$t" backhaul) || { err "backhaul binary not found inside the archive"; rm -rf "$t"; return 1; }
  install -m755 "$f" "$BIN/backhaul"; rm -rf "$t"; }


get_speeder(){ have_bin speederv2 && return 0
  [[ $(arch) == amd64 ]] || { err "UDP + FEC needs an x86_64 server"; return 1; }
  local t f; t=$(mktemp -d /tmp/tun.XXXXXX)
  dl "https://github.com/wangyu-/UDPspeeder/releases/download/20230206.0/speederv2_binaries.tar.gz" "$t/sp.tgz" tgz || { rm -rf "$t"; return 1; }
  tar -xzf "$t/sp.tgz" -C "$t" 2>/dev/null
  f=$(find_elf "$t" speederv2_amd64) || { err "speederv2_amd64 not found inside the archive"; rm -rf "$t"; return 1; }
  install -m755 "$f" "$BIN/speederv2"; rm -rf "$t"; }

# Xray gets its OWN file name: a panel / another Xray on the same server (usually /usr/local/bin/xray)
# is never replaced or deleted by this script.
XRAY=$BIN/tunnel-xray
xray_ver(){ "$XRAY" version 2>/dev/null | awk 'NR==1{print $2}'; }
ver_ge(){ [[ -n $1 && $(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1) == "$2" ]]; }
get_xray(){ have_bin tunnel-xray version && return 0; need_arch || return 1
  local z=Xray-linux-64.zip t; [[ $(arch) == arm64 ]] && z=Xray-linux-arm64-v8a.zip
  t=$(mktemp -d /tmp/tun.XXXXXX)
  if dl "https://github.com/XTLS/Xray-core/releases/latest/download/$z" "$t/x.zip" zip; then
    unzip -oq "$t/x.zip" xray -d "$t/o" 2>/dev/null
    if is_elf "$t/o/xray"; then
      install -m755 "$t/o/xray" "$XRAY"; rm -rf "$t"
      have_bin tunnel-xray version && return 0
      err "xray was downloaded but does not run on this server"; rm -f "$XRAY"; return 1
    fi
    err "xray binary not found inside the archive"
  fi
  rm -rf "$t"
  # last resort: an Xray that is already on this server, if it is recent enough
  if have_bin xray version && ver_ge "$("$BIN/xray" version 2>/dev/null | awk 'NR==1{print $2}')" 24.12.31; then
    install -m755 "$BIN/xray" "$XRAY"; printf '%s  using the xray already installed on this server%s\n' "$C_D" "$C_0"; return 0
  fi
  return 1; }
xray_test(){ XRAY_ERR=$("$XRAY" run -test -c "$TD/xray.json" 2>&1); }
xray_hint(){ printf '%s  xray %s at %s%s\n  Read the message above. A very old/odd build is the usual cause: delete %s and run this again to fetch a fresh one.%s\n' \
  "$C_D" "$(xray_ver)" "$XRAY" "" "$XRAY" "$C_0"; }

# ───────── systemd unit ─────────
SVC_EXTRA=""

svc(){ cat >/etc/systemd/system/$SVC.service <<EOF
[Unit]
Description=Tunnel $NAME
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=0
[Service]
ExecStart=$1
${SVC_EXTRA}Restart=always
RestartSec=3
TimeoutStopSec=10
LimitNOFILE=1048576
[Install]
WantedBy=multi-user.target
EOF
  SVC_EXTRA=""
  systemctl daemon-reload; systemctl enable "$SVC" >/dev/null 2>&1; systemctl restart "$SVC"; sleep 2
  if systemctl is-active --quiet "$SVC"; then ok "Tunnel '$NAME' is running"; return 0; fi
  err "Service failed → journalctl -u $SVC -n 30"
  journalctl -u "$SVC" -n 8 --no-pager 2>/dev/null | cut -c1-200 | sed 's/^/    /'
  return 1; }

open_fw(){ command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q active && ufw allow "$1" >/dev/null 2>&1; true; }


# ───────── L3 tunnels: WireGuard interface (kernel) + udp2raw FakeTCP ─────────
# Iran side = client (dials out, "direct"), foreign side = server. Layer-3 interface tw<hash> with 10.77.N.1 (foreign) / 10.77.N.2 (Iran).
# Iran DNATs the forwarded ports into the tunnel, the foreign side DNATs them to 127.0.0.1:<same port>.
# interface name is local (from the tunnel name); the 10.77.N.0/30 subnet comes from the shared token so BOTH sides always agree, even after a rename
wg_vars(){ local h; h=$(printf '%s' "$NAME" | md5sum | cut -c1-8)
  WG_IF=tw$h; WG_NET="10.77.$(( 0x$(printf '%s' "$TOKEN" | md5sum | cut -c1-2) % 200 + 20 ))"; WG_S="$WG_NET.1"; WG_C="$WG_NET.2"; WG_LP=$(( 41000 + TPORT % 20000 )); }
get_wgtools(){
  if ! command -v wg >/dev/null; then
    printf '%s  installing: wireguard-tools%s\n' "$C_D" "$C_0"
    if command -v apt-get >/dev/null; then export DEBIAN_FRONTEND=noninteractive
      apt-get install -y -qq wireguard-tools >/dev/null 2>&1 || { apt-get update -qq >/dev/null 2>&1; apt-get install -y -qq wireguard-tools >/dev/null 2>&1; }
    elif command -v dnf >/dev/null; then dnf install -y -q wireguard-tools >/dev/null 2>&1
    elif command -v yum >/dev/null; then yum install -y -q wireguard-tools >/dev/null 2>&1; fi
  fi
  command -v wg >/dev/null || { err "'wg' is missing and could not be installed. Run: apt install wireguard-tools   (offline: copy the .deb files, dpkg -i) then start again"; return 1; }
  modprobe wireguard >/dev/null 2>&1
  if ip link add dev twprobe type wireguard >/dev/null 2>&1; then ip link del dev twprobe >/dev/null 2>&1
  else err "This server has no WireGuard in its kernel (OpenVZ/LXC container?). Use a KVM VPS, or ask the provider to enable WireGuard"; return 1; fi; }
get_udp2raw(){ have_bin tunnel-udp2raw && return 0
  [[ $(arch) == amd64 ]] || { err "FakeTCP (udp2raw) needs an x86_64 server"; return 1; }
  local t f; t=$(mktemp -d /tmp/tun.XXXXXX)
  dl "https://github.com/wangyu-/udp2raw/releases/download/20230206.0/udp2raw_binaries.tar.gz" "$t/u.tgz" tgz || { rm -rf "$t"; return 1; }
  tar -xzf "$t/u.tgz" -C "$t" 2>/dev/null
  f=$(find_elf "$t" udp2raw_amd64) || { err "udp2raw_amd64 not found inside the archive"; rm -rf "$t"; return 1; }
  install -m755 "$f" "$BIN/tunnel-udp2raw"; rm -rf "$t"; }
is_wg(){ [[ $PROTO == wgfake || $PROTO == wgauto ]]; }
# wg_write <iran|foreign>: writes wg.conf, rules, run.sh, down.sh into the tunnel folder
wg_write(){ local role=$1 p ep ua; wg_vars
  mkdir -p "$TD"; : >"$TD/rules"
  if [[ $role == foreign ]]; then
    printf '[Interface]\nPrivateKey = %s\nListenPort = %s\n\n[Peer]\nPublicKey = %s\nAllowedIPs = %s/32\n' "$WG_SPRIV" "$TPORT" "$WG_CPUB" "$WG_C" >"$TD/wg.conf"
    printf 'filter I INPUT -i %s -j ACCEPT\n' "$WG_IF" >>"$TD/rules"
    [[ $PROTO == wgfake ]] && printf 'filter I INPUT -p udp --dport %s ! -i lo -j DROP\n' "$TPORT" >>"$TD/rules"
    for p in ${PORTS//,/ }; do
      printf 'nat A PREROUTING -i %s -p tcp --dport %s -j DNAT --to-destination 127.0.0.1:%s\n' "$WG_IF" "$p" "$p" >>"$TD/rules"
      printf 'nat A PREROUTING -i %s -p udp --dport %s -j DNAT --to-destination 127.0.0.1:%s\n' "$WG_IF" "$p" "$p" >>"$TD/rules"
    done
    ua="-s -l0.0.0.0:$TPORT -r127.0.0.1:$TPORT"
  else
    ep="127.0.0.1:$WG_LP"; [[ $PROTO == wgauto ]] && ep="$FIP:$TPORT"
    printf '[Interface]\nPrivateKey = %s\n\n[Peer]\nPublicKey = %s\nAllowedIPs = %s/32\nEndpoint = %s\nPersistentKeepalive = %s\n' "$WG_CPRIV" "$WG_SPUB" "$WG_S" "$ep" "${WG_KEEPALIVE:-15}" >"$TD/wg.conf"
    printf 'filter I FORWARD -i %s -j ACCEPT\nfilter I FORWARD -o %s -j ACCEPT\nnat A POSTROUTING -o %s -j MASQUERADE\n' "$WG_IF" "$WG_IF" "$WG_IF" >>"$TD/rules"
    printf 'mangle I FORWARD -o %s -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu\nmangle I FORWARD -i %s -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu\n' "$WG_IF" "$WG_IF" >>"$TD/rules"
    for p in ${PORTS//,/ }; do
      printf 'nat A PREROUTING -p tcp --dport %s -j DNAT --to-destination %s:%s\n' "$p" "$WG_S" "$p" >>"$TD/rules"
      printf 'nat A PREROUTING -p udp --dport %s -j DNAT --to-destination %s:%s\n' "$p" "$WG_S" "$p" >>"$TD/rules"
    done
    ua="-c -l127.0.0.1:$WG_LP -r$FIP:$TPORT"
  fi
  chmod 600 "$TD/wg.conf" "$TD/rules"
  {
    printf '#!/bin/bash\n# generated for tunnel %s (%s, %s) — do not edit, use the menu\nIF=%s\n' "$NAME" "$role" "$PROTO" "$WG_IF"
    printf 'modprobe wireguard 2>/dev/null\nip link del $IF 2>/dev/null\nip link add $IF type wireguard || exit 1\n'
    printf 'wg setconf $IF %s/wg.conf || exit 1\n' "$TD"
    printf 'ip addr add %s/30 dev $IF\nip link set $IF mtu %s up\nsysctl -qw net.ipv4.ip_forward=1 >/dev/null\n' "$([[ $role == foreign ]] && echo "$WG_S" || echo "$WG_C")" "${WG_MTU:-1280}"
    [[ $role == foreign ]] && printf 'sysctl -qw net.ipv4.conf.$IF.route_localnet=1 >/dev/null\n'
    printf 'while read -r t o c s; do [[ -n $t ]] || continue\n  iptables -w -t $t -C $c $s 2>/dev/null && continue\n  if [[ $o == I ]]; then iptables -w -t $t -I $c 1 $s; else iptables -w -t $t -A $c $s; fi\ndone <%s/rules\n' "$TD"
    if [[ $role == iran && $PROTO == wgauto ]]; then
      # watchdog: UDP first; when nothing comes back through the tunnel, flip the endpoint to FakeTCP (and back if that dies too)
      printf '( mode=udp; fails=0; sleep 25\n  while sleep 8; do\n    if ping -c1 -W2 -I $IF %s >/dev/null 2>&1; then fails=0; continue; fi\n    fails=$((fails+1))\n    if (( fails >= 3 )); then\n      if [[ $mode == udp ]]; then mode=tcp; ep=127.0.0.1:%s; else mode=udp; ep=%s:%s; fi\n      echo "[watchdog] no reply through the tunnel -> switching to $mode"\n      wg set $IF peer %s endpoint $ep; fails=0; sleep 20\n    fi\n  done ) &\n' "$WG_S" "$WG_LP" "$FIP" "$TPORT" "$WG_SPUB"
    fi
    local cm=xor am=simple
    [[ ${U2R:-fast} == aes ]] && { cm=aes128cfb; am=crc32; }
    printf 'exec %s/tunnel-udp2raw %s -k %s --raw-mode faketcp --cipher-mode %s --auth-mode %s --sock-buf 10240 -a\n' "$BIN" "$ua" "$TOKEN" "$cm" "$am"
  } >"$TD/run.sh"
  {
    printf '#!/bin/bash\nwhile read -r t o c s; do [[ -n $t ]] || continue; iptables -w -t $t -D $c $s 2>/dev/null; done <%s/rules\n' "$TD"
    printf 'ip link del %s 2>/dev/null\ntrue\n' "$WG_IF"
  } >"$TD/down.sh"
  chmod 700 "$TD/run.sh" "$TD/down.sh"
  EXECCMD="/bin/bash $TD/run.sh"; SVC_EXTRA="ExecStopPost=/bin/bash $TD/down.sh"$'\n'; }
wg_keys(){ WG_SPRIV=$(wg genkey); WG_SPUB=$(printf '%s' "$WG_SPRIV" | wg pubkey)
  WG_CPRIV=$(wg genkey); WG_CPUB=$(printf '%s' "$WG_CPRIV" | wg pubkey); [[ -n $WG_SPUB && -n $WG_CPUB ]]; }

# ───────── link (payload) + saved state ─────────
LINK_KEYS="NAME PROTO TPORT IRANIP FIP PORTS TOKEN UUID CERT KEY IPV6 UDP_OK BH_OPTS WG_SPRIV WG_CPRIV WG_SPUB WG_CPUB WG_MTU WG_KEEPALIVE U2R DOMAIN GSERVICE TUN_IF TUN_LOCAL TUN_REMOTE ENCAP AR"
# make_link [peer]: the copy for the foreign server never carries the client's private WireGuard key
# and drops empty fields; cert/key travel as raw DER (≈30% shorter than PEM-in-Base64)
pem2d(){ local o; o=$(printf '%s' "$1" | base64 -d 2>/dev/null | openssl "$2" -outform DER 2>/dev/null | base64 -w0)
  [[ -n $o ]] && printf 'D:%s' "$o" || printf '%s' "$1"; }
d2pem(){ local t=${1#D:} o
  o=$(printf '%s' "$t" | base64 -d 2>/dev/null | openssl "$2" -inform DER 2>/dev/null | base64 -w0)
  [[ -n $o ]] && printf '%s' "$o" || printf '%s' "$1"; }
make_link(){ local k v
  { for k in $LINK_KEYS; do v=${!k:-}
      if [[ ${1:-} == peer ]]; then
        [[ -z $v || $k == WG_CPRIV || $k == WG_SPUB ]] && continue
        [[ $k == CERT ]] && v=$(pem2d "$v" x509)
        [[ $k == KEY  ]] && v=$(pem2d "$v" pkey)
      fi
      printf '%s=%s\n' "$k" "$v"; done; } |
    { if command -v gzip >/dev/null 2>&1; then gzip -9 -n -c; else cat; fi; } | base64 -w0; }
parse_link(){ local dec line k v tmp
  for k in $LINK_KEYS; do printf -v "$k" '%s' ""; done   # links from older versions may lack newer keys
  tmp=$(mktemp) || return 1
  if ! printf '%s' "$1" | tr -d ' \r\n' | base64 -d >"$tmp" 2>/dev/null; then rm -f "$tmp"; return 1; fi
  # Accept both compressed links and legacy plain-Base64 links.
  if command -v gzip >/dev/null 2>&1 && gzip -t "$tmp" >/dev/null 2>&1; then
    dec=$(gzip -dc "$tmp" 2>/dev/null) || { rm -f "$tmp"; return 1; }
  else
    dec=$(cat "$tmp")
  fi
  rm -f "$tmp"
  while IFS= read -r line; do k=${line%%=*}; v=${line#*=}
    [[ " $LINK_KEYS " == *" $k "* ]] && printf -v "$k" '%s' "$v"
  done <<<"$dec"
  [[ $CERT == D:* ]] && CERT=$(d2pem "$CERT" x509)
  [[ $KEY  == D:* ]] && KEY=$(d2pem "$KEY" pkey)
  [[ -n ${PROTO:-} && -n ${TPORT:-} ]]; }
save_meta(){ mkdir -p "$TD"
  printf 'ROLE=%s\nNAME=%s\nPROTO=%s\nPEER=%s\nPORTS=%s\nTPORT=%s\nWG_MTU=%s\nWG_KEEPALIVE=%s\n' "$1" "$NAME" "$PROTO" "$2" "${PORTS:-}" "$TPORT" "${WG_MTU:-1280}" "${WG_KEEPALIVE:-15}" >$TD/meta
  make_link >$TD/link; chmod 600 $TD/link $TD/meta; }
load_state(){ local k
  [[ -f $TD/link ]] || return 1
  for k in $LINK_KEYS; do printf -v "$k" '%s' ""; done
  parse_link "$(cat $TD/link)" || return 1
  NAME=${TD##*/}; }

ask_name(){ local d="${1:-tunnel-$(openssl rand -hex 2)}" n
  while true; do ask "Tunnel name" "$d"; n=$(clean_name "$REPLY")
    [[ -f $TDIR/$n/meta && $n != "${2:-}" ]] && { err "A tunnel named '$n' already exists"; continue; }
    NAME=$n; return; done; }
used_ports(){ local n; for n in "${TUNS[@]}"; do [[ $n == "${2:-}" ]] && continue; meta_of "$n" "$1"; done | tr ',' '\n' | sed 's/[=:-].*//' | sort -u; }
port_conflict(){ local p used; tun_names; used=$(used_ports "$2" "${3:-}")
  for p in ${1//,/ }; do p=${p%%[=:-]*}; grep -qx "$p" <<<"$used" && { echo "$p"; return 0; }; done; return 1; }
ask_ports(){ local c
  if is_bh; then
    printf '\n%s  443           forward port 443\n  443-600       forward a port range\n  4000=5000     listen 4000, forward to 5000\n  443=1.1.1.1:443  forward to a remote IP\n  443-600:5201  range to one port%s\n\n' "$C_D" "$C_0"
  fi
  while true; do ask "Ports to forward (e.g. 443,2053)" "${1:-}"
    if is_bh; then valid_ports_bh "$REPLY" || { err "Invalid ports format"; continue; }
    else valid_ports "$REPLY" || continue; fi
    c=$(port_conflict "$REPLY" PORTS "$NAME") && { err "Port $c is already forwarded by another tunnel"; continue; }
    PORTS=$REPLY; return; done; }
ask_tport(){ local c
  while true; do ask "$1" "$2"; valid_port "$REPLY" || { err "Invalid port"; continue; }
    c=$(port_conflict "$REPLY" TPORT "$NAME") && { err "Port $c is already used by another tunnel"; continue; }
    TPORT=$REPLY; return; done; }
ask_ipv6(){ IPV6=0
  has_v6 || { printf '%s  (this server has no usable IPv6: IPv4 only)%s\n' "$C_D" "$C_0"; return; }
  ask "Use IPv6 for this tunnel? (y/N)" "N"
  [[ $REPLY =~ ^[Yy]$ ]] && IPV6=1 || IPV6=0; }
ask_token(){ local t; t=$(rand_tok)
  while true; do ask "Security token (Enter = auto)" "$t"
    [[ $REPLY =~ ^[A-Za-z0-9]{16,}$ ]] && { TOKEN=$REPLY; return; }
    err "Token must be 16+ letters/numbers"; done; }
ask_wg_tuning(){
  local v
  ask "WireGuard MTU (1280-1420)" "${WG_MTU:-1280}"
  while [[ ! $REPLY =~ ^[0-9]+$ ]] || (( REPLY < 1280 || REPLY > 1420 )); do
    err "Enter an MTU from 1280 to 1420"; ask "WireGuard MTU" "${WG_MTU:-1280}"
  done
  WG_MTU=$REPLY
  ask "WireGuard PersistentKeepalive seconds (0=off)" "${WG_KEEPALIVE:-15}"
  while [[ ! $REPLY =~ ^[0-9]+$ ]] || (( REPLY > 120 )); do
    err "Enter 0 to 120 seconds"; ask "PersistentKeepalive seconds" "${WG_KEEPALIVE:-15}"
  done
  WG_KEEPALIVE=$REPLY
  local d=1; [[ ${U2R:-fast} == aes ]] && d=2
  printf '\n%s  udp2raw layer (WireGuard already encrypts everything; this only hides the pattern):%s\n' "$C_D" "$C_0"
  printf '    1) Fast  xor + simple      (light stealth, almost no CPU)\n    2) AES   aes128cfb + crc32  (stronger stealth, more CPU)\n'
  ask "udp2raw mode" "$d"
  while [[ ! $REPLY =~ ^[1-2]$ ]]; do err "Enter 1 or 2"; ask "udp2raw mode" "$d"; done
  case $REPLY in 1) U2R=fast;; 2) U2R=aes;; esac
}
show_secret(){
  printf '\n  %sName  :%s %s\n' "$C_D" "$C_W" "$NAME"
  if [[ $PROTO == grpc ]]; then
    printf '  %sDomain:%s %s  %sService:%s %s  %sUUID:%s %s\n' "$C_D" "$C_W" "$DOMAIN" "$C_D" "$C_W" "$GSERVICE" "$C_D" "$C_W" "$UUID"
  elif is_wg; then
    printf '  %sKey   :%s %s %s(FakeTCP key; WireGuard keys were generated automatically)%s\n' "$C_D" "$C_OK" "$(mask "$TOKEN")" "$C_D" "$C_0"
  elif [[ $PROTO == gre || $PROTO == ipip ]]; then
    printf '  %sL3 link:%s %s ↔ %s  %sInterface:%s %s\n' "$C_D" "$C_W" "$TUN_LOCAL" "$TUN_REMOTE" "$C_D" "$C_W" "$TUN_IF"
    printf '  %sMode  :%s %s   %sPorts:%s %s\n' "$C_D" "$C_W" "$([[ ${ENCAP:-raw} == fou ]] && echo "$PROTO over UDP $TPORT" || echo "raw $PROTO")" "$C_D" "$C_W" "${PORTS:-—}"
    [[ $PROTO == gre ]] && printf '  %sKey   :%s %s %s(GRE key, derived from this token)%s\n' "$C_D" "$C_OK" "$(mask "$TOKEN")" "$C_D" "$C_0"
    printf '  %sWarning:%s GRE/IPIP do not encrypt traffic; for encryption use L3-FakeTCP (WireGuard).%s\n' "$C_ER" "$C_W" "$C_0"
  else
    printf '  %sToken :%s %s %s(%d chars)%s\n' "$C_D" "$C_OK" "$TOKEN" "$C_D" "${#TOKEN}" "$C_0"
  fi; }

# ───────── Backhaul (reverse) options ─────────
is_bh(){ [[ $PROTO == tcp || $PROTO == tcpmux || $PROTO == udp || $PROTO == ws || $PROTO == wsmux || $PROTO == wss || $PROTO == wssmux ]]; }
valid_ports_bh(){ local p re='^[0-9]+(-[0-9]+(:[0-9]+)?|=([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:)?[0-9]+)?$'
  [[ -n $1 ]] || return 1
  for p in ${1//,/ }; do [[ $p =~ $re ]] || return 1; done; }
bh_get(){ tr ',' '\n' <<<"$BH_OPTS" | grep -m1 "^$1=" | cut -d= -f2-; }
bh_set(){ local r; r=$(tr ',' '\n' <<<"$BH_OPTS" | grep -v "^$1=" | grep -v '^$' | paste -sd, -); BH_OPTS="${r:+$r,}$1=$2"; }
bh_defaults(){
  local base="keepalive_period=75,nodelay=true,heartbeat=40,channel_size=2048,connection_pool=8,aggressive_pool=false,dial_timeout=10,retry_interval=3"
  local mux="mux_con=8,mux_version=1,mux_framesize=32768,mux_recievebuffer=4194304,mux_streambuffer=65536"
  local tl="sniffer=false,web_port=0,log_level=warn"
  case $PROTO in
    tcp)    echo "accept_udp=false,$base,$tl";;
    tcpmux) echo "$base,$mux,$tl";;
    udp)    echo "heartbeat=20,channel_size=2048,connection_pool=8,aggressive_pool=false,retry_interval=3,$tl";;
    ws)     echo "$base,edge_ip=,$tl";;
    wss)    echo "keepalive_period=75,nodelay=true,channel_size=2048,connection_pool=8,aggressive_pool=false,dial_timeout=10,retry_interval=3,edge_ip=,$tl";;
    wsmux|wssmux) echo "$base,$mux,edge_ip=,$tl";;
  esac; }
bh_valid(){ case $1 in
    accept_udp|nodelay|aggressive_pool|sniffer) [[ $2 == true || $2 == false ]];;
    mux_version) [[ $2 == 1 || $2 == 2 ]];;
    log_level) [[ $2 =~ ^(panic|fatal|error|warn|info|debug|trace)$ ]];;
    edge_ip) [[ -z $2 || $2 =~ ^[A-Za-z0-9.:-]+$ ]];;
    *) [[ $2 =~ ^[0-9]+$ ]];;
  esac; }
bh_edit(){ local item k label cur
  printf '\n%s  Enter = keep the value in [brackets]%s\n\n' "$C_D" "$C_0"
  for item in \
    "accept_udp|Accept UDP over TCP, true/false (Iran)" \
    "keepalive_period|Keepalive period, seconds (both)" \
    "nodelay|TCP nodelay, true/false (both)" \
    "heartbeat|Heartbeat interval, seconds (Iran)" \
    "channel_size|Channel size (Iran)" \
    "connection_pool|Connection pool (foreign)" \
    "aggressive_pool|Aggressive pool, true/false (foreign)" \
    "dial_timeout|Dial timeout, seconds (foreign)" \
    "retry_interval|Retry interval, seconds (foreign)" \
    "mux_con|Mux concurrency (Iran)" \
    "mux_version|Mux version, 1 or 2 (both)" \
    "mux_framesize|Mux frame size (both)" \
    "mux_recievebuffer|Mux receive buffer (both)" \
    "mux_streambuffer|Mux stream buffer (both)" \
    "edge_ip|Edge IP for CDN, - = none (foreign)" \
    "sniffer|Enable sniffer, true/false (both)" \
    "web_port|Web monitor port, 0 = off (both)" \
    "log_level|Log level: panic fatal error warn info debug trace (both)"; do
    k=${item%%|*}; label=${item#*|}
    [[ ",$BH_OPTS," == *",$k="* ]] || continue
    cur=$(bh_get "$k")
    while true; do
      ask "$label" "$cur"
      [[ $k == edge_ip && $REPLY == - ]] && REPLY=""
      bh_valid "$k" "$REPLY" && break; err "Invalid value"; done
    bh_set "$k" "$REPLY"
  done; }
bh_emit(){ local role=$1 k v keys
  if [[ $role == server ]]; then
    keys="accept_udp keepalive_period nodelay heartbeat channel_size mux_con mux_version mux_framesize mux_recievebuffer mux_streambuffer"
  else
    keys="connection_pool aggressive_pool keepalive_period nodelay dial_timeout retry_interval mux_version mux_framesize mux_recievebuffer mux_streambuffer edge_ip"
  fi
  for k in $keys; do v=$(bh_get "$k")
    [[ -z $v ]] && continue
    if [[ $k == edge_ip ]]; then printf '%s = "%s"\n' "$k" "$v"; else printf '%s = %s\n' "$k" "$v"; fi
  done
  if [[ $(bh_get sniffer) == true ]]; then printf 'sniffer = true\nsniffer_log = "%s/sniffer.json"\n' "$TD"; else echo 'sniffer = false'; fi
  v=$(bh_get web_port); [[ -n $v ]] && printf 'web_port = %s\n' "$v"; true; }
bh_server_conf(){ local ll; ll=$(bh_get log_level)
  { printf '[server]\nbind_addr = "%s:%s"\ntransport = "%s"\ntoken = "%s"\nlog_level = "%s"\n' "$(baddr)" "$TPORT" "$PROTO" "$TOKEN" "${ll:-warn}"
    bh_emit server
    [[ $PROTO == wss || $PROTO == wssmux ]] && printf 'tls_cert = "%s/tls.crt"\ntls_key = "%s/tls.key"\n' "$TD" "$TD"
    printf 'ports = %s\n' "$(ports_arr "$PORTS")"
  } >$TD/config.toml; }
bh_client_conf(){ local ll; ll=$(bh_get log_level)
  { printf '[client]\nremote_addr = "%s"\ntransport = "%s"\ntoken = "%s"\nlog_level = "%s"\n' "$(fmt_hp "$IRANIP" "$TPORT")" "$PROTO" "$TOKEN" "${ll:-warn}"
    bh_emit client
  } >$TD/config.toml; }

# ───────── auto-restart (cron) + view config ─────────
cron_file(){ echo "$CRON_D/tunnel-${1//./_}"; }
cron_label(){ sed -n '1s/^# //p' "$(cron_file "$1")" 2>/dev/null; }
tun_cron(){ banner; title "Auto-restart · $NAME"
  [[ -d $CRON_D ]] || { err "cron is not installed (apt install cron)"; pause; return; }
  local f cur; f=$(cron_file "$NAME"); cur=$(cron_label "$NAME")
  local -a LB=("" "every 30 minutes" "every hour" "every 3 hours" "every 6 hours" "every 12 hours" "every 24 hours")
  local -a CR=("" "*/30 * * * *" "0 * * * *" "0 */3 * * *" "0 */6 * * *" "0 */12 * * *" "0 4 * * *")
  printf '  %sCurrent:%s %s\n\n' "$C_D" "$C_W" "${cur:-off}"
  opt 1 "30 min"; opt 2 "1 hour"; opt 3 "3 hours"; opt 4 "6 hours"; opt 5 "12 hours"; opt 6 "24 hours"; opt 7 "Off"
  pick 7
  case $CH in
    0) return;;
    7) rm -f "$f"; ok "Auto-restart disabled";;
    *) printf '# %s\n%s root %s restart %s\n' "${LB[$CH]}" "${CR[$CH]}" "$(command -v systemctl)" "$SVC" >"$f"
       chmod 644 "$f"; ok "Auto-restart: ${LB[$CH]}";;
  esac; sleep 1; }
# asked at the end of every Setup (Iran + Foreign, direct + reverse): skip or pick an interval. No screen clear, so the link stays visible.
ask_autorestart(){
  [[ -d $CRON_D ]] || { printf '%s  (auto-restart skipped: cron is not installed)%s\n' "$C_D" "$C_0"; AR=0; return 0; }
  title "Auto-restart (optional)"
  opt 1 "30 min"; opt 2 "1 hour"; opt 3 "3 hours"; opt 4 "6 hours"; opt 5 "12 hours"; opt 6 "24 hours"; opt 0 "Skip" "no auto-restart"
  ask "Restart this tunnel automatically every..." "0"
  while [[ ! $REPLY =~ ^[0-6]$ ]]; do err "Enter a number from 0 to 6"; ask "Restart this tunnel automatically every..." "0"; done
  AR=$REPLY   # saved in the link, so the foreign server applies the same choice without asking
  apply_autorestart "$AR"; }
# apply_autorestart <0-6>: write (or skip) the cron entry for $NAME. Never asks anything.
apply_autorestart(){
  local n=${1:-0} f; f=$(cron_file "$NAME")
  [[ $n =~ ^[1-6]$ ]] || { [[ $n == 0 ]] && printf '%s  Auto-restart: off (set it later: Manage → this tunnel → Auto-restart)%s\n' "$C_D" "$C_0"; return 0; }
  [[ -d $CRON_D ]] || { printf '%s  (auto-restart skipped: cron is not installed)%s\n' "$C_D" "$C_0"; return 0; }
  local -a LB=("" "every 30 minutes" "every hour" "every 3 hours" "every 6 hours" "every 12 hours" "every 24 hours")
  local -a CR=("" "*/30 * * * *" "0 * * * *" "0 */3 * * *" "0 */6 * * *" "0 */12 * * *" "0 4 * * *")
  printf '# %s\n%s root %s restart %s\n' "${LB[$n]}" "${CR[$n]}" "$(command -v systemctl)" "$SVC" >"$f"
  chmod 644 "$f"; ok "Auto-restart: ${LB[$n]}"; }
view_conf(){ local f
  for f in config.toml xray.json run.sh guard.allow; do
    [[ -f $TD/$f ]] && { printf '\n%s── %s ──%s\n' "$C_D" "$f" "$C_0"; cat "$TD/$f"; }
  done; pause; }

# ───────── guard: only the other server may touch the tunnel port ─────────
# Everybody else gets a silent DROP, so scanners / active probes see a closed port and the IP is not fingerprinted.
guard_rules_for(){ local role=$1 p i=0
  case $role/$PROTO in
    iran/tcp|iran/tcpmux|iran/ws|iran/wsmux|iran/wss|iran/wssmux) echo "tcp $TPORT";;
    iran/udp) echo "udp $TPORT";;
    foreign/grpc) echo "tcp $TPORT";;
    iran/gre|iran/ipip|foreign/gre|foreign/ipip) [[ ${ENCAP:-raw} == fou ]] && echo "udp $TPORT";;
    foreign/wgfake) echo "tcp $TPORT";;
    foreign/wgauto) echo "tcp $TPORT"; echo "udp $TPORT";;
    foreign/udpfec) for p in ${PORTS//,/ }; do echo "udp $((TPORT+i))"; i=$((i+1)); done;;
  esac; }
guard_script(){ cat >"$CONF/guard.sh" <<'GEOF'
#!/usr/bin/env bash
# rebuilt from /etc/tunnel/t/*/guard.{rules,allow}; safe to run any time
TDIR=/etc/tunnel/t; CH=TUNNEL-GUARD
for IPT in iptables ip6tables; do
  command -v $IPT >/dev/null || continue
  $IPT -w -N $CH 2>/dev/null; $IPT -w -F $CH
  $IPT -w -D INPUT -j $CH 2>/dev/null; $IPT -w -I INPUT 1 -j $CH
  for d in "$TDIR"/*/; do
    [[ -f ${d}guard.rules && -f ${d}guard.allow && ! -e ${d}guard.off ]] || continue
    while read -r pr po; do
      [[ -n $pr && -n $po ]] || continue
      dp=(--dport $po); [[ $po == - ]] && dp=()
      while read -r ip; do
        [[ -n $ip ]] || continue
        if [[ $ip == *:* ]]; then [[ $IPT == ip6tables ]] || continue; else [[ $IPT == iptables ]] || continue; fi
        $IPT -w -A $CH -p $pr "${dp[@]}" -s "$ip" -j ACCEPT
      done <"${d}guard.allow"
      $IPT -w -A $CH -p $pr "${dp[@]}" -j DROP
    done <"${d}guard.rules"
  done
done
exit 0
GEOF
  chmod 700 "$CONF/guard.sh"; }
guard_boot(){ cat >/etc/systemd/system/tunnel-guard.service <<EOF
[Unit]
Description=Tunnel guard (firewall allowlist)
After=network.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/bash $CONF/guard.sh
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload; systemctl enable tunnel-guard >/dev/null 2>&1
  # ufw/other tools can push their own rules above ours: re-assert the order every 5 minutes
  [[ -d $CRON_D ]] && printf '*/5 * * * * root /bin/bash %s/guard.sh >/dev/null 2>&1\n' "$CONF" >"$CRON_D/tunnel-guard"; true; }
guard_desc(){ awk '{ if ($2=="-") printf "ip-protocol-%s ", $1; else printf "%s/%s ", $2, $1 }'; }
guard_apply(){ [[ -f $CONF/guard.sh ]] && bash "$CONF/guard.sh" >/dev/null 2>&1; true; }
# guard_enable <role> <comma separated IPs>
guard_enable(){ local role=$1 allow=${2// /} r
  command -v iptables >/dev/null || { err "iptables is not installed: guard skipped"; return 1; }
  valid_ip_list "$allow" || { err "Guard: invalid IP list '$allow'"; return 1; }
  r=$(guard_rules_for "$role"); [[ -n $r ]] || return 0
  printf '%s\n' "$r" >"$TD/guard.rules"; tr ',' '\n' <<<"$allow" >"$TD/guard.allow"; rm -f "$TD/guard.off"
  guard_script; guard_boot; guard_apply
  ok "Guard ON: $(guard_desc <"$TD/guard.rules")reachable only from ${allow//,/, }"; }
guard_disable(){ touch "$TD/guard.off"; guard_apply; ok "Guard OFF for '$NAME' (port is open to everyone again)"; }
guard_default(){ getm PEER; }
guard_state(){ [[ -f $TD/guard.rules && -f $TD/guard.allow && ! -e $TD/guard.off ]] && echo ON || echo off; }
guard_menu(){ banner; use_tunnel "$NAME"; local role st ips def
  load_state || { err "No saved state for this tunnel"; pause; return; }
  role=$(getm ROLE); title "Guard · $NAME"
  if [[ -z $(guard_rules_for "$role") ]]; then
    printf '%sNothing to guard on this side (%s / %s has no inbound tunnel port here).%s\n' "$C_D" "$role" "$PROTO" "$C_0"; pause; return; fi
  st=$(guard_state); ips=$(paste -sd, "$TD/guard.allow" 2>/dev/null)
  printf '  %sGuard:%s %s   %sport(s):%s %s   %sallowed:%s %s\n\n' "$C_D" "$C_W" "$st" "$C_D" "$C_W" "$(guard_rules_for "$role" | guard_desc)" "$C_D" "$C_W" "${ips:-—}"
  opt 1 "Toggle" "turn the guard ON / OFF"; opt 2 "Allowed IPs" "set the list (comma separated)"; opt 3 "Counters" "packets dropped so far"; pick 3
  case $CH in
    1) if [[ $st == ON ]]; then guard_disable; else
         def=${ips:-$(guard_default)}; ask_ips "IP(s) allowed to reach the tunnel port" "$def"; guard_enable "$role" "$REPLY"; fi; sleep 1;;
    2) def=${ips:-$(guard_default)}; ask_ips "IP(s) allowed to reach the tunnel port" "$def"; guard_enable "$role" "$REPLY"; sleep 1;;
    3) iptables -w -L TUNNEL-GUARD -nv 2>/dev/null | head -20; ip6tables -w -L TUNNEL-GUARD -nv 2>/dev/null | sed -n '3,12p'
       printf '\n%sDROP counters rising while the tunnel is down = the other side connects from an IP that is not on the list.%s\n' "$C_D" "$C_0"; pause;;
  esac; }
ask_ips(){ local d=${2:-}
  while true; do ask "$1" "$d"; REPLY=${REPLY// /}; valid_ip_list "$REPLY" && return; err "Enter IPv4/IPv6 addresses separated by commas"; done; }

# ───────── kernel L3 tunnels: GRE / IP-in-IP ─────────
l3_key(){ echo $(( 0x$(printf '%s' "$TOKEN" | md5sum | cut -c1-7) )); }
# kernel support check (GRE / IPIP / FOU) before anything is written
get_l3tools(){
  command -v ip >/dev/null 2>&1 || { err "iproute2 is required"; return 1; }
  local m=ip_gre t=gre pp=47; [[ $PROTO == ipip ]] && { m=ipip; t=ipip; pp=4; }
  modprobe "$m" >/dev/null 2>&1
  if ip link add dev ttprobe type "$t" remote 192.0.2.1 ttl 64 >/dev/null 2>&1; then ip link del dev ttprobe >/dev/null 2>&1
  else err "This kernel has no '$t' tunnel support (OpenVZ/LXC container?). Use a KVM VPS or ask the provider"; return 1; fi
  if [[ ${ENCAP:-raw} == fou ]]; then
    modprobe fou >/dev/null 2>&1
    if ip fou add port 59999 ipproto "$pp" >/dev/null 2>&1; then ip fou del port 59999 >/dev/null 2>&1
    else err "This kernel has no FOU (tunnel-over-UDP) support: pick 'raw' encapsulation, or use L3-FakeTCP"; return 1; fi
  fi
  return 0; }
# GRE / IPIP: kernel L3 interface + port forwarding through it (same model as the WireGuard tunnels)
#  Iran    : DNAT <port> -> foreign tunnel IP (MASQUERADE out of the tunnel so replies come back through it)
#  foreign : DNAT arriving packets -> 127.0.0.1:<port>
#  ENCAP=raw → bare IP protocol 47 / 4;  ENCAP=fou → the same tunnel wrapped in UDP <TPORT> (passes where raw protocols are filtered)
l3_tunnel_conf(){
  local role=$1 remote localtun remotetun kind=gre pp=47 p lnk encap=${ENCAP:-raw}
  [[ $PROTO == ipip ]] && { kind=ipip; pp=4; }
  if [[ $role == iran ]]; then remote=$FIP; localtun=$TUN_LOCAL; remotetun=$TUN_REMOTE
  else remote=$IRANIP; localtun=$TUN_REMOTE; remotetun=$TUN_LOCAL; fi
  TUN_IF=${TUN_IF:-tt$(printf '%s' "$NAME" | tr -cd 'a-zA-Z0-9' | cut -c1-8)}
  lnk="ip link add name $TUN_IF type $kind remote $remote ttl 255"
  [[ $PROTO == gre ]] && lnk+=" key $(l3_key)"
  [[ $encap == fou ]] && lnk+=" encap fou encap-sport auto encap-dport $TPORT"
  : >"$TD/rules"
  if [[ $encap == fou ]]; then printf 'filter I INPUT -p udp --dport %s -s %s -j ACCEPT\n' "$TPORT" "$remote" >>"$TD/rules"
  else printf 'filter I INPUT -p %s -s %s -j ACCEPT\n' "$pp" "$remote" >>"$TD/rules"; fi
  if [[ $role == iran ]]; then
    printf 'filter I INPUT -i %s -p icmp -j ACCEPT\nfilter I FORWARD -i %s -j ACCEPT\nfilter I FORWARD -o %s -j ACCEPT\nnat A POSTROUTING -o %s -j MASQUERADE\n' "$TUN_IF" "$TUN_IF" "$TUN_IF" "$TUN_IF" >>"$TD/rules"
    printf 'mangle I FORWARD -o %s -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu\nmangle I FORWARD -i %s -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu\n' "$TUN_IF" "$TUN_IF" >>"$TD/rules"
    for p in ${PORTS//,/ }; do
      printf 'nat A PREROUTING -p tcp --dport %s -j DNAT --to-destination %s:%s\n' "$p" "$remotetun" "$p" >>"$TD/rules"
      printf 'nat A PREROUTING -p udp --dport %s -j DNAT --to-destination %s:%s\n' "$p" "$remotetun" "$p" >>"$TD/rules"
    done
  else
    printf 'filter I INPUT -i %s -j ACCEPT\n' "$TUN_IF" >>"$TD/rules"
    for p in ${PORTS//,/ }; do
      printf 'nat A PREROUTING -i %s -p tcp --dport %s -j DNAT --to-destination 127.0.0.1:%s\n' "$TUN_IF" "$p" "$p" >>"$TD/rules"
      printf 'nat A PREROUTING -i %s -p udp --dport %s -j DNAT --to-destination 127.0.0.1:%s\n' "$TUN_IF" "$p" "$p" >>"$TD/rules"
    done
  fi
  chmod 600 "$TD/rules"
  {
    printf '#!/bin/bash\n# generated for tunnel %s (%s, %s/%s) — do not edit, use the menu\nIF=%s\n' "$NAME" "$role" "$PROTO" "$encap" "$TUN_IF"
    printf 'modprobe %s 2>/dev/null\n' "$([[ $kind == gre ]] && echo ip_gre || echo ipip)"
    if [[ $encap == fou ]]; then printf 'modprobe fou 2>/dev/null\nip fou del port %s 2>/dev/null\nip fou add port %s ipproto %s || exit 1\n' "$TPORT" "$TPORT" "$pp"; fi
    printf 'ip link del $IF 2>/dev/null\n%s || exit 1\n' "$lnk"
    printf 'ip addr add %s/30 dev $IF\nip link set dev $IF mtu 1400 up || exit 1\nsysctl -qw net.ipv4.ip_forward=1 >/dev/null\n' "$localtun"
    [[ $role == foreign ]] && printf 'sysctl -qw net.ipv4.conf.$IF.route_localnet=1 >/dev/null\n'
    printf 'while read -r t o c s; do [[ -n $t ]] || continue\n  iptables -w -t $t -C $c $s 2>/dev/null && continue\n  if [[ $o == I ]]; then iptables -w -t $t -I $c 1 $s; else iptables -w -t $t -A $c $s; fi\ndone <%s/rules\n' "$TD"
    # keep-alive + watchdog: traffic through the tunnel keeps NAT/conntrack entries warm; if the interface vanishes, exit so systemd rebuilds it
    printf 'while sleep 10; do\n  ip link show $IF >/dev/null 2>&1 || exit 1\n  ping -c1 -W2 -I $IF %s >/dev/null 2>&1\ndone\n' "$remotetun"
  } >"$TD/run.sh"
  {
    printf '#!/bin/bash\nwhile read -r t o c s; do [[ -n $t ]] || continue; iptables -w -t $t -D $c $s 2>/dev/null; done <%s/rules\n' "$TD"
    printf 'ip link del %s 2>/dev/null\n' "$TUN_IF"
    [[ $encap == fou ]] && printf 'ip fou del port %s 2>/dev/null\n' "$TPORT"
    printf 'true\n'
  } >"$TD/down.sh"
  chmod 700 "$TD/run.sh" "$TD/down.sh"
  EXECCMD="/bin/bash $TD/run.sh"; SVC_EXTRA="ExecStopPost=/bin/bash $TD/down.sh"$'\n'
  printf '%s  L3 interface: %s (%s ↔ %s) · %s · ports: %s%s\n' "$C_D" "$TUN_IF" "$localtun" "$remotetun" \
    "$([[ $encap == fou ]] && echo "$kind over UDP $TPORT (cloud firewall: allow UDP $TPORT from $remote)" || echo "raw $kind (cloud firewall: allow IP protocol $pp from $remote)")" "${PORTS:-—}" "$C_0"
}

install_certbot(){
  command -v certbot >/dev/null 2>&1 && return 0
  if command -v apt-get >/dev/null 2>&1; then apt-get update -qq >/dev/null 2>&1; apt-get install -y -qq certbot >/dev/null 2>&1
  elif command -v dnf >/dev/null 2>&1; then dnf install -y -q certbot >/dev/null 2>&1
  elif command -v yum >/dev/null 2>&1; then yum install -y -q certbot >/dev/null 2>&1; fi
  command -v certbot >/dev/null 2>&1
}

# ───────── config writers ─────────
iran_conf(){
  local p i=0 sp
  SVC_EXTRA=""
  case $PROTO in
   tcp|tcpmux|udp|ws|wsmux|wss|wssmux)
     bh_server_conf; chmod 600 $TD/config.toml; open_fw "$TPORT"; open_ports "$PORTS"
     EXECCMD="$BIN/backhaul -c $TD/config.toml";;

   wgfake|wgauto)
     wg_write iran || return 1; open_ports "$PORTS";;

   udpfec)
     { echo '#!/usr/bin/env bash'
       for p in ${PORTS//,/ }; do
         echo "$BIN/speederv2 -c -l0.0.0.0:$p -r$FIP:$((TPORT+i)) -f10:5 --timeout 4 --mode 0 -k '$TOKEN' >/dev/null 2>&1 &"
         i=$((i+1)); done; echo 'wait -n'; echo 'exit 1'; } >$TD/run.sh
     chmod 700 $TD/run.sh; open_ports "$PORTS"
     EXECCMD="/bin/bash $TD/run.sh";;

   grpc)
     local xlisten xnet=tcp inb="" inb2=""; xlisten=$(xaddr); (( ${UDP_OK:-0} )) && xnet="tcp,udp"
     for p in ${PORTS//,/ }; do
       inb+="{\"tag\":\"in$p\",\"listen\":\"$xlisten\",\"port\":$p,\"protocol\":\"tunnel\",\"settings\":{\"rewriteAddress\":\"127.0.0.1\",\"rewritePort\":$p,\"allowedNetwork\":\"$xnet\"}},"
       inb2+="{\"tag\":\"in$p\",\"listen\":\"$xlisten\",\"port\":$p,\"protocol\":\"dokodemo-door\",\"settings\":{\"address\":\"127.0.0.1\",\"port\":$p,\"network\":\"$xnet\"}},"
     done
     cat >$TD/xray.json <<EOF
{"log":{"loglevel":"warning"},"inbounds":[${inb%,}],"outbounds":[{"protocol":"vless","settings":{"vnext":[{"address":"${FIP:-$DOMAIN}","port":$TPORT,"users":[{"id":"$UUID","encryption":"none"}]}]},"streamSettings":{"network":"grpc","security":"tls","tlsSettings":{"serverName":"$DOMAIN","allowInsecure":false,"fingerprint":"chrome","alpn":["h2"]},"grpcSettings":{"serviceName":"$GSERVICE","multiMode":false,"idle_timeout":60,"health_check_timeout":20,"permit_without_stream":true}}}]}
EOF
     if ! xray_test; then
       cat >$TD/xray.json <<EOF
{"log":{"loglevel":"warning"},"inbounds":[${inb2%,}],"outbounds":[{"protocol":"vless","settings":{"vnext":[{"address":"${FIP:-$DOMAIN}","port":$TPORT,"users":[{"id":"$UUID","encryption":"none"}]}]},"streamSettings":{"network":"grpc","security":"tls","tlsSettings":{"serverName":"$DOMAIN","allowInsecure":false,"fingerprint":"chrome","alpn":["h2"]},"grpcSettings":{"serviceName":"$GSERVICE","multiMode":false,"idle_timeout":60,"health_check_timeout":20,"permit_without_stream":true}}}]}
EOF
       if ! xray_test; then err "xray rejected the gRPC client config:"; printf '%s\n' "$XRAY_ERR" | tail -8 | sed 's/^/    /'; xray_hint; return 1; fi
     fi
     chmod 600 $TD/xray.json; open_ports "$PORTS"
     EXECCMD="$XRAY run -c $TD/xray.json";;

   gre|ipip)
     l3_tunnel_conf iran; [[ ${ENCAP:-raw} == fou ]] && open_fw "$TPORT/udp"; open_ports "$PORTS";;

  esac
  return 0
}

foreign_conf(){
  local p i=0
  SVC_EXTRA=""
  case $PROTO in
   tcp|tcpmux|udp|ws|wsmux|wss|wssmux)
     bh_client_conf; chmod 600 $TD/config.toml
     EXECCMD="$BIN/backhaul -c $TD/config.toml";;
   wgfake|wgauto)
     wg_write foreign || return 1; open_fw "$TPORT";;
   udpfec)
     { echo '#!/usr/bin/env bash'
       for p in ${PORTS//,/ }; do
         echo "$BIN/speederv2 -s -l0.0.0.0:$((TPORT+i)) -r127.0.0.1:$p -f10:5 --timeout 4 --mode 0 -k '$TOKEN' >/dev/null 2>&1 &"
         open_fw "$((TPORT+i))"; i=$((i+1)); done; echo 'wait -n'; echo 'exit 1'; } >$TD/run.sh
     chmod 700 $TD/run.sh
     EXECCMD="/bin/bash $TD/run.sh";;
   grpc)
     local used; used=$(port_users tcp "$TPORT")
     [[ -n $used ]] && { err "TCP port $TPORT is already in use:"; printf '%s\n' "$used" | sed 's/^/    /'; return 1; }
     install_certbot || { err "certbot could not be installed"; return 1; }
     open_fw 80; open_fw "$TPORT"
     if [[ ! -s /etc/letsencrypt/live/$DOMAIN/fullchain.pem || ! -s /etc/letsencrypt/live/$DOMAIN/privkey.pem ]]; then
       certbot certonly --standalone --non-interactive --agree-tos --register-unsafely-without-email -d "$DOMAIN" || { err "Let's Encrypt failed. Point $DOMAIN to this server and make TCP port 80 reachable, then retry."; return 1; }
     fi
     local xlisten; xlisten=$(xaddr)
     cat >$TD/xray.json <<EOF
{"log":{"loglevel":"warning"},"inbounds":[{"listen":"$xlisten","port":$TPORT,"protocol":"vless","settings":{"clients":[{"id":"$UUID","email":"$NAME"}],"decryption":"none"},"streamSettings":{"network":"grpc","security":"tls","tlsSettings":{"alpn":["h2"],"certificates":[{"certificateFile":"/etc/letsencrypt/live/$DOMAIN/fullchain.pem","keyFile":"/etc/letsencrypt/live/$DOMAIN/privkey.pem"}]},"grpcSettings":{"serviceName":"$GSERVICE","multiMode":false}}}],"outbounds":[{"protocol":"freedom"}]}
EOF
     chmod 600 $TD/xray.json
     if ! xray_test; then err "xray rejected the gRPC server config:"; printf '%s\n' "$XRAY_ERR" | tail -8 | sed 's/^/    /'; xray_hint; return 1; fi
     EXECCMD="$XRAY run -c $TD/xray.json"
     mkdir -p /etc/letsencrypt/renewal-hooks/deploy
     cat >"/etc/letsencrypt/renewal-hooks/deploy/tunnel-$NAME.sh" <<EOF
#!/usr/bin/env bash
systemctl restart "$SVC" >/dev/null 2>&1 || true
EOF
     chmod 700 "/etc/letsencrypt/renewal-hooks/deploy/tunnel-$NAME.sh"
     SVC_EXTRA="ExecStartPre=/bin/bash -c 'systemctl enable --now certbot.timer >/dev/null 2>&1 || true'
"
     ;;

   gre|ipip)
     l3_tunnel_conf foreign; [[ ${ENCAP:-raw} == fou ]] && open_fw "$TPORT/udp";;

  esac
  return 0
}

# ───────── hand the config to the foreign server ─────────
clean_links(){
  find "$TD" -maxdepth 1 -type f -regex '.*/[0-9a-f]\{8\}\.sh' -delete 2>/dev/null
  pkill -f "python3 - [0-9]+ [0-9a-f]{8} $TD/" 2>/dev/null; true; }
publish_link(){
  local LINK name wp allow="-" started=0 i
  clean_links
  LINK=$(make_link peer); name=$(openssl rand -hex 4)
  for i in 1 2 3 4 5; do wp=$(shuf -i 30000-39999 -n1); [[ -z $(port_users tcp "$wp") ]] && break; done
  # the short helper only answers the foreign server's IP (when known), serves once, and dies after 15 minutes
  [[ -n ${FIP:-} && $FIP != *:* ]] && allow=$FIP
  # make sure a copy of this script exists to serve (it is missing when we were started through curl)
  [[ -f $CONF/tunnel.sh ]] || curl -fsSL --max-time 10 "$REPO_RAW" -o "$CONF/tunnel.sh" 2>/dev/null
  # An IPv6 Iran address skips the helper (it listens on IPv4 only)
  if [[ $IRANIP != *:* && -s $CONF/tunnel.sh ]] && command -v python3 >/dev/null; then
    sed "2i EMBED_LINK='$LINK'" $CONF/tunnel.sh >$TD/$name.sh
    open_fw "$wp"
    nohup python3 - "$wp" "$name" "$TD/$name.sh" "$allow" >/dev/null 2>&1 <<'PY' &
import sys, os, threading, http.server
port, name, path, allow = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        ip = self.client_address[0]
        if ip.startswith("::ffff:"): ip = ip[7:]
        if self.path != "/" + name or (allow != "-" and ip != allow):
            self.send_response(404); self.end_headers(); return
        d = open(path, "rb").read()
        self.send_response(200); self.send_header("Content-Length", str(len(d))); self.end_headers()
        self.wfile.write(d); self.wfile.flush()
        os.remove(path); threading.Thread(target=lambda: os._exit(0)).start()
    def log_message(self, *a): pass
threading.Timer(900, lambda: os._exit(0)).start()
http.server.HTTPServer(("0.0.0.0", port), H).serve_forever()
PY
    sleep 1
    [[ -n $(port_users tcp "$wp") ]] && started=1
  fi
  echo
  title "Done — now run this on the FOREIGN server"
  printf '%s① Auto-run on the foreign server (via GitHub):%s\n%sbash <(curl -Ls %s) %s%s\n\n' "$C_W" "$C_0" "$C_OK" "$REPO_RAW" "$LINK" "$C_0"
  if (( started )); then
    printf '%s② Direct install — use this if GitHub is blocked (short, 15 min, single use%s):%s\n' "$C_W" "$([[ $allow != - ]] && echo ", only from $allow")" "$C_0"
    printf '%sbash <(curl -Ls %s:%s/%s)%s\n\n' "$C_OK" "$IRANIP" "$wp" "$name" "$C_0"
  fi
  printf '%sThese commands contain your secrets — keep them private.%s\n' "$C_D" "$C_0"
}

# ───────── IRAN side ─────────
ask_udp(){ ask "Carry UDP as well as TCP on those ports? (y/N)" "N"; [[ $REPLY =~ ^[Yy]$ ]] && UDP_OK=1 || UDP_OK=0; }
# a literal IPv6 peer address turns IPv6 on by itself; otherwise ask
ask_v6_for_peer(){ if [[ $1 == *:* ]]; then IPV6=1; has_v6 || err "This server has no IPv6: the tunnel cannot reach $1"; else ask_ipv6; fi; }
warn_busy(){ local p l
  for p in ${1//,/ }; do l=${p%%=*}; [[ $l == *[.-]* ]] && continue; l=${l%%:*}
    [[ -n $(port_users tcp "$l") || -n $(port_users udp "$l") ]] && printf '%s  note: port %s is already in use on this server by another program%s\n' "$C_ER" "$l" "$C_0"
  done; true; }

setup_iran(){
  deps || return 1
  local u p GUARD_ALLOW=""
  IPV6=0; BH_OPTS=""; UDP_OK=0
  ask_name; use_tunnel "$NAME"; mkdir -p "$TD"
  IRANIP=""
  for u in ifconfig.me api.ipify.org icanhazip.com; do
    IRANIP=$(curl -s4 --max-time 4 $u | tr -d '\n'); valid_ip4 "$IRANIP" && break; IRANIP=""; done
  [[ -z $IRANIP ]] && { ask_ip "This server's public IP"; IRANIP=$REPLY; }

  ask_ports ""; warn_busy "$PORTS"
  TOKEN=$(rand_tok); UUID=""; CERT=""; KEY=""; DOMAIN=""; GSERVICE=""; TUN_IF=""; TUN_LOCAL=""; TUN_REMOTE=""; FIP=""
  WG_SPRIV=""; WG_CPRIV=""; WG_SPUB=""; WG_CPUB=""; WG_MTU=1280; WG_KEEPALIVE=15; U2R=fast; ENCAP=raw

  # direct tunnels: the foreign server will accept only THIS server's IP (see guard) → make sure it is right
  case $PROTO in grpc|udpfec|wgfake|wgauto|gre|ipip)
    ask_ip "This server's public IP (the foreign server will accept only this IP)" "$IRANIP"; IRANIP=$REPLY;; esac

  case $PROTO in
   tcp|tcpmux|udp|ws|wsmux|wss|wssmux)
     ask_tport "Tunnel port" "$(rand_port)"
     ask_ipv6
     if (( IPV6 )); then
       while true; do ask "This server's public IPv6"; [[ $REPLY == *:* ]] && valid_ip6 "$REPLY" && break; err "Enter a valid IPv6 address"; done
       IRANIP=$REPLY
     fi
     ask_token
     BH_OPTS=$(bh_defaults)
     if [[ $PROTO == tcp ]]; then
       ask "Carry UDP as well as TCP on those ports? (y/N)" "N"
       [[ $REPLY =~ ^[Yy]$ ]] && bh_set accept_udp true
     else
       printf '%s  (UDP forwarding is available on the plain TCP transport only)%s\n' "$C_D" "$C_0"
     fi
     ask "Customize advanced settings? (y/N)" "N"
     [[ $REPLY =~ ^[Yy]$ ]] && bh_edit
     get_backhaul || return 1
     if [[ $PROTO == wss || $PROTO == wssmux ]]; then
       mk_cert www.bing.com $TD/tls.key $TD/tls.crt || { err "Could not create the TLS certificate"; return 1; }
     fi
     ask "Foreign server IP (optional: lock the tunnel port to it, Enter = skip)" ""
     [[ -n $REPLY ]] && { valid_ip_list "$REPLY" && GUARD_ALLOW=${REPLY// /} || err "Not a valid IP: guard skipped"; };;
   wgfake|wgauto)
     while true; do ask_ip "Foreign server IP (IPv4)"; valid_ip4 "$REPLY" && break; err "IPv4 only"; done; FIP=$REPLY
     ask_tport "Tunnel port (TCP for FakeTCP; in AUTO mode the same number is also used for UDP)" "$(rand_port)"
     ask_token
     ask_wg_tuning
     get_wgtools || return 1; get_udp2raw || return 1
     wg_keys || { err "Could not generate WireGuard keys"; return 1; };;
   udpfec)
     # speederv2 here is IPv4-only
     while true; do ask_ip "Foreign server IP (IPv4)"; valid_ip4 "$REPLY" && break; err "UDP + FEC supports IPv4 only"; done; FIP=$REPLY
     ask_tport "Base tunnel port (UDP)" "$(rand_port)"
     ask_token
     get_speeder || return 1;;
   grpc)
     ask_ip "Foreign server IP"; FIP=$REPLY
     ask_v6_for_peer "$FIP"
     while true; do ask "Domain pointing to the FOREIGN server (e.g. tunnel.example.com)"; DOMAIN=${REPLY,,}; [[ $DOMAIN =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$ ]] && break; err "Enter a valid public domain name"; done
     ask_tport "gRPC TLS port" "443"
     ask_udp
     local du dg; du=$(cat /proc/sys/kernel/random/uuid); dg=$(openssl rand -hex 8)
     while true; do ask "VLESS UUID (Enter = auto)" "$du"; [[ $REPLY =~ ^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$ ]] && { UUID=${REPLY,,}; break; }; err "Not a valid UUID"; done
     while true; do ask "gRPC service name (Enter = auto)" "$dg"; [[ $REPLY =~ ^[A-Za-z0-9_-]{4,40}$ ]] && { GSERVICE=$REPLY; break; }; err "4-40 letters/numbers/_/-"; done
     get_xray || return 1;;
   gre|ipip)
     while true; do ask_ip "Foreign server public IPv4"; valid_ip4 "$REPLY" && break; err "GRE/IPIP currently support IPv4 endpoints only"; done; FIP=$REPLY
     printf '\n%s  1) Raw   IP protocol %s: smallest overhead, but many Iran links/providers drop it\n  2) UDP   (FOU) the same tunnel wrapped in UDP: passes where raw protocol %s is filtered%s\n' "$C_D" "$([[ $PROTO == gre ]] && echo 47 || echo 4)" "$([[ $PROTO == gre ]] && echo 47 || echo 4)" "$C_0"
     ask "Encapsulation (1/2)" "2"
     while [[ ! $REPLY =~ ^[12]$ ]]; do err "Enter 1 or 2"; ask "Encapsulation (1/2)" "2"; done
     if [[ $REPLY == 2 ]]; then ENCAP=fou; ask_tport "UDP tunnel port (same on both servers)" "$(rand_port)"; GUARD_ALLOW=$FIP
     else ENCAP=raw; TPORT=0; fi
     [[ $PROTO == gre ]] && ask_token     # becomes the GRE key (both sides must match; IPIP has no key field)
     get_l3tools || return 1
     local oct=$((RANDOM%250+1)); TUN_LOCAL="10.78.$oct.1"; TUN_REMOTE="10.78.$oct.2"
     TUN_IF="tt$(printf '%s' "$NAME" | tr -cd 'a-zA-Z0-9' | cut -c1-8)"
     printf '  Point-to-point addresses: Iran %s / Foreign %s\n' "$TUN_LOCAL" "$TUN_REMOTE"
     ;;
  esac

  iran_conf || { err "Config was not written, nothing started"; return 1; }
  svc "$EXECCMD"
  save_meta iran "${FIP:-}"
  show_secret
  [[ -n $GUARD_ALLOW ]] && guard_enable iran "$GUARD_ALLOW"
  ask_autorestart
  publish_link
}

# ───────── FOREIGN side ─────────
foreign_port_check(){ local pr po r bad=0
  while read -r pr po; do [[ -n $po && $po != - ]] || continue
    r=$(port_users "$pr" "$po")
    [[ -n $r ]] && { err "$pr port $po is already in use on this server:"; printf '    %s\n' "$r" | cut -c1-140; bad=1; }
  done < <(guard_rules_for foreign)
  if (( bad )); then
    printf '%sFree that port (stop the other program), or change the tunnel port on the Iran server (Manage → Edit → Tunnel port) and use the new link.%s\n' "$C_D" "$C_0"
    return 1
  fi
  return 0; }

setup_foreign(){
  deps || return 1
  NAME=$(clean_name "${NAME:-}"); use_tunnel "$NAME"; mkdir -p "$TD"
  systemctl stop "$SVC" >/dev/null 2>&1      # re-sync: free our own port before checking it
  case $PROTO in
   tcp|tcpmux|udp|ws|wsmux|wss|wssmux) get_backhaul || return 1;;
   udpfec)  get_speeder || return 1;;
   grpc) get_xray || return 1;;
   gre|ipip) ENCAP=${ENCAP:-raw}; get_l3tools || return 1;;
   wgfake|wgauto) get_wgtools || return 1; get_udp2raw || return 1;;
   *) err "Unknown tunnel type in the link: '$PROTO'"; return 1;;
  esac
  foreign_port_check || return 1
  foreign_conf || return 1
  svc "$EXECCMD" || { [[ $PROTO == grpc ]] && xray_hint; return 1; }
  save_meta foreign "$IRANIP"
  ok "Foreign side configured from the link  ($NAME)"
  if [[ -n $(guard_rules_for foreign) ]]; then
    guard_enable foreign "$IRANIP"
    printf '%s  If the tunnel does not come up, the Iran server may leave through a different IP: Manage → this tunnel → Guard → Allowed IPs (or turn the guard off).%s\n' "$C_D" "$C_0"
  fi
  if [[ -n ${AR:-} ]]; then apply_autorestart "$AR"
  else printf '%s  (this link has no auto-restart setting: set it in Manage → this tunnel → Auto-restart)%s\n' "$C_D" "$C_0"; fi
}

# ───────── EDIT ─────────
rename_tunnel(){ local old=$NAME role=$1 peer=$2 new
  ask_name "$old" "$old"; new=$NAME; [[ $new == "$old" ]] && return
  clean_links
  local cl cs of; of=$(cron_file "$old"); cl=$(cron_label "$old"); cs=$(awk 'NR==2{print $1,$2,$3,$4,$5}' "$of" 2>/dev/null)
  systemctl disable --now "tunnel-$old" >/dev/null 2>&1; rm -f "/etc/systemd/system/tunnel-$old.service"
  mv "$TDIR/$old" "$TDIR/$new"; use_tunnel "$new"
  if [[ -n $cs ]]; then rm -f "$of"
    printf '# %s\n%s root %s restart %s\n' "$cl" "$cs" "$(command -v systemctl)" "$SVC" >"$(cron_file "$new")"; chmod 644 "$(cron_file "$new")"; fi
  if [[ $role == iran ]]; then iran_conf || return; else foreign_conf || return; fi
  svc "$EXECCMD"; save_meta "$role" "$peer"; guard_apply; ok "Renamed $old → $new"; }

tun_edit(){
  load_state || { err "This tunnel was created by an older version (no saved state) — delete it and run Setup again to use Edit"; pause; return; }
  local role c sync=0 mx=4 g; role=$(getm ROLE)
  banner; title "Edit Tunnel · $NAME"
  printf '  %sType:%s %s  %sPorts:%s %s  %sTunnel port:%s %s\n\n' "$C_D" "$C_W" "$PROTO" "$C_D" "$C_W" "${PORTS:-—}" "$C_D" "$C_W" "$TPORT"

  if [[ $role == foreign ]]; then
    opt 1 "Name"; opt 2 "Sync" "paste a new link from the Iran server"; pick 2
    case $CH in
      1) rename_tunnel foreign "$IRANIP"; sleep 1;;
      2) local cur=$NAME; ask "Link"
         if parse_link "$REPLY"; then NAME=$cur; setup_foreign; else err "Invalid link"; fi; pause;;
    esac
    return
  fi

  [[ $PROTO == grpc ]] && { get_xray || { pause; return; }; }
  opt 1 "Name" "$NAME"
  if [[ $PROTO == grpc ]]; then opt 2 "Credentials" "Generate a new VLESS UUID"
  elif [[ $PROTO != ipip ]]; then opt 2 "Token" "$(mask "$TOKEN")"; fi
  opt 3 "Ports" "${PORTS:-}"
  if [[ $PROTO != gre && $PROTO != ipip ]] || [[ ${ENCAP:-raw} == fou ]]; then opt 4 "Tunnel port" "$TPORT"; fi
  if is_bh;  then opt 5 "Advanced" "keepalive, mux, pool, heartbeat, ..."; mx=5; fi
  if is_wg;  then opt 5 "Link tuning" "MTU + PersistentKeepalive"; mx=5; fi
  if [[ $PROTO == grpc ]]; then opt 5 "Domain" "$DOMAIN"; mx=5; fi
  pick $mx; c=$CH
  case $c in
    0) return;;
    1) rename_tunnel iran "${FIP:-}"; sleep 1; return;;
    2) echo
       [[ $PROTO == ipip ]] && return
       if [[ $PROTO == grpc ]]; then
         UUID=$(cat /proc/sys/kernel/random/uuid)
       else
         opt 1 "Auto" "generate a new strong token (recommended)"
         opt 2 "Custom" "your own token (24+ letters/numbers)"
         pick 2
         case $CH in
           1) TOKEN=$(rand_tok);;
           2) ask "Custom token"
              [[ $REPLY =~ ^[A-Za-z0-9]{24,}$ ]] || { err "Token must be 24+ characters, letters and numbers only"; pause; return; }
              TOKEN=$REPLY;;
           *) return;;
         esac
       fi
       sync=1;;
    3) ask_ports "$PORTS"; [[ $PROTO == udpfec || $PROTO == wgfake || $PROTO == wgauto || $PROTO == gre || $PROTO == ipip ]] && sync=1;;
    4) [[ $PROTO == gre || $PROTO == ipip ]] && [[ ${ENCAP:-raw} != fou ]] && return
       ask_tport "Tunnel port" "$TPORT"
       sync=1;;
    5) if is_bh; then [[ -z $BH_OPTS ]] && BH_OPTS=$(bh_defaults); bh_edit; sync=1
       elif [[ $PROTO == grpc ]]; then
         while true; do ask "Domain pointing to the FOREIGN server" "$DOMAIN"; DOMAIN=${REPLY,,}; [[ $DOMAIN =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$ ]] && break; err "Enter a valid public domain"; done
         sync=1
       elif is_wg; then ask_wg_tuning; sync=1
       fi;;
  esac

  iran_conf || { pause; return; }
  svc "$EXECCMD"
  save_meta iran "${FIP:-}"
  # the tunnel port may have changed: keep the guard rules in step
  if [[ -f $TD/guard.allow && ! -e $TD/guard.off ]]; then g=$(paste -sd, "$TD/guard.allow"); guard_enable iran "$g" >/dev/null; fi
  show_secret
  if (( sync )); then
    printf '\n%sThe foreign server must be updated too, otherwise the tunnel stays down.%s\n' "$C_ER" "$C_0"
    publish_link
  fi
  pause; }

# ───────── DIAGNOSE ─────────
tun_diag(){ banner; need_tunnel || return; title "Diagnose"
  choose_tunnel || return; use_tunnel "$SEL"; echo
  load_state || { err "No saved state for this tunnel (created by an older version)"; pause; return; }
  local role exe bin pr po r n=0 i peer thost=""; role=$(getm ROLE); peer=$(getm PEER)
  exe=$(grep -m1 '^ExecStart=' "/etc/systemd/system/$SVC.service" 2>/dev/null | cut -d= -f2-); bin=${exe%% *}
  printf '%sTunnel:%s %s  %s%s / %s%s\n\n' "$C_D" "$C_W" "$NAME" "$C_D" "$role" "$PROTO" "$C_0"

  if systemctl is-active --quiet "$SVC"; then ok "Service is running"
  else err "Service is NOT running"; journalctl -u "$SVC" -n 8 --no-pager 2>/dev/null | cut -c1-180 | sed 's/^/    /'; fi
  if [[ $bin == /bin/bash || $bin == /bin/sh ]]; then bin=""; fi
  [[ -n $bin ]] && { [[ -x $bin ]] && ok "Binary present: $bin" || err "Binary missing: $bin"; }

  if is_wg; then
    printf '\n%sWireGuard / FakeTCP checks:%s\n' "$C_W" "$C_0"
    if ip link show "$(wg_vars; echo "$WG_IF")" >/dev/null 2>&1; then
      ok "WireGuard interface exists"
      wg show "$WG_IF" 2>/dev/null | sed 's/^/    /'
      if wg show "$WG_IF" latest-handshakes 2>/dev/null | awk '$2 > 0 {ok=1} END {exit !ok}'; then
        ok "A WireGuard handshake has been recorded"
      else
        err "No WireGuard handshake recorded yet"
      fi
    else
      err "WireGuard interface is missing"
    fi
    pgrep -x tunnel-udp2raw >/dev/null 2>&1 && ok "udp2raw process is present" || err "udp2raw process not found"
    [[ -x $BIN/tunnel-udp2raw ]] && ok "udp2raw binary is executable" || err "udp2raw binary is missing"
    printf '    Configured MTU: %s | Keepalive: %s seconds\n' "$(getm WG_MTU)" "$(grep -m1 '^PersistentKeepalive' "$TD/wg.conf" 2>/dev/null | awk '{print $3}')"
  fi

  if [[ $PROTO == grpc ]] && [[ -f $TD/xray.json && -x ${bin:-/nonexistent} ]]; then
    r=$("$bin" run -test -c "$TD/xray.json" 2>&1) && ok "Xray accepts the config" || { err "Xray rejects the config:"; printf '%s\n' "$r" | tail -6 | sed 's/^/    /'; }
  fi

  if [[ $role == foreign ]]; then
    while read -r pr po; do [[ -n $po && $po != - ]] || continue
      is_wg && continue   # FakeTCP has no listening socket: checked below
      [[ $PROTO == gre || $PROTO == ipip ]] && continue   # FOU sockets are kernel-side: checked below
      [[ -n $(port_users "$pr" "$po") ]] && ok "$pr port $po is listening" || err "Nothing listens on $pr $po"
    done < <(guard_rules_for foreign)
  else
    case $PROTO in grpc) thost=$peer;; esac
    if [[ -n $thost ]]; then
      for i in 1 2 3; do tcp_ping "$thost" "$TPORT" >/dev/null && n=$((n+1)); done
      (( n )) && ok "Foreign tunnel port $TPORT answers ($n/3)" || err "Foreign tunnel port $TPORT does not answer: tunnel not started there yet, cloud firewall, or the guard does not list this server's IP"
    fi
    while read -r pr po; do [[ -n $po && $po != - ]] || continue
      [[ $PROTO == gre || $PROTO == ipip ]] && continue
      [[ -n $(port_users "$pr" "$po") ]] && ok "$pr port $po is listening (waiting for the foreign side)" || err "Nothing listens on $pr $po"
    done < <(guard_rules_for iran)
  fi

  if [[ -n $(guard_rules_for "$role") ]]; then
    if [[ $(guard_state) == ON ]]; then
      ok "Guard ON → allowed: $(paste -sd, "$TD/guard.allow")"
      iptables -w -L TUNNEL-GUARD -nv 2>/dev/null | awk '/DROP/ && $1+0>0 {printf "    dropped %s packets on rule: %s\n",$1,$0}' | head -3
    else printf '%s  Guard is off for this tunnel%s\n' "$C_D" "$C_0"; fi
  fi
  if is_wg; then
    wg_vars; local hs now inner=$WG_S; [[ $role == foreign ]] && inner=$WG_C; now=$(date +%s)
    ip link show "$WG_IF" >/dev/null 2>&1 && ok "WireGuard interface $WG_IF is up" || err "WireGuard interface $WG_IF is missing (service not started?)"
    pgrep -f tunnel-udp2raw >/dev/null && ok "udp2raw (FakeTCP) is running" || err "udp2raw is not running → journalctl -u $SVC -n 30"
    hs=$(wg show "$WG_IF" latest-handshakes 2>/dev/null | awk 'NR==1{print $2}')
    if [[ ${hs:-0} -gt 0 ]]; then ok "Last WireGuard handshake $(( now - hs ))s ago"
    else err "No WireGuard handshake yet → the two servers cannot reach each other: check the keys/link, the tunnel port ($TPORT) in the provider firewall, and that BOTH sides run the same link"; fi
    ping -c2 -W2 -I "$WG_IF" "$inner" >/dev/null 2>&1 && ok "Ping through the tunnel to $inner works" || err "No ping through the tunnel to $inner"
    journalctl -u "$SVC" -n 3 --no-pager 2>/dev/null | cut -c1-160 | sed 's/^/    /'
  fi
  if [[ $PROTO == gre || $PROTO == ipip ]]; then
    local inner=$TUN_REMOTE pp=47; [[ $role == foreign ]] && inner=$TUN_LOCAL; [[ $PROTO == ipip ]] && pp=4
    printf '\n%s%s checks (%s):%s\n' "$C_W" "${PROTO^^}" "$([[ ${ENCAP:-raw} == fou ]] && echo "over UDP $TPORT" || echo "raw protocol $pp")" "$C_0"
    ip link show "$TUN_IF" >/dev/null 2>&1 && ok "Interface $TUN_IF exists" || err "Interface $TUN_IF is missing (service not started? kernel module?)"
    if [[ ${ENCAP:-raw} == fou ]]; then
      ip fou show 2>/dev/null | grep -q "port $TPORT" && ok "FOU receive port UDP $TPORT is open" || err "FOU port $TPORT is not set up"
    fi
    iptables -w -C INPUT -s "$peer" -j ACCEPT >/dev/null 2>&1 || true
    ping -c2 -W2 -I "$TUN_IF" "$inner" >/dev/null 2>&1 && ok "Ping through the tunnel to $inner works" \
      || err "No ping through the tunnel to $inner → on BOTH servers: cloud firewall must allow $([[ ${ENCAP:-raw} == fou ]] && echo "UDP $TPORT" || echo "IP protocol $pp") from the other server; the path must not filter it"
    journalctl -u "$SVC" -n 3 --no-pager 2>/dev/null | cut -c1-160 | sed 's/^/    /'
  fi
  pause; }

# ───────── main ─────────
if [[ -n $EMBED_LINK ]]; then
  banner
  parse_link "$EMBED_LINK" || { err "Invalid link"; exit 1; }
  setup_foreign || exit 1
  echo
  if systemctl is-active --quiet "$SVC"; then printf '%s●  Running%s\n\n' "$C_OK" "$C_0"
  else err "Not running → journalctl -u $SVC -n 30"; fi
  exit 0
fi

setup_flow(){
step=1
while true; do
  case $step in
  1) banner; title "Where Is This Server?"
     opt 1 "Iran"; opt 2 "Foreign"; pick 2
     case $CH in 0) return;; 1) step=2;; 2) step=9;; esac;;
  2) banner; title "How Should The Packets Travel?"
     opt 1 "Direct"; opt 2 "Reverse"; pick 2
     case $CH in 0) step=1;; 1) MODE=direct; step=3;; 2) MODE=reverse; step=3;; esac;;
  3) banner; title "Choose The Tunnel Type"
     if [[ $MODE == direct ]]; then
       opt 1 "L3-FakeTCP" "WireGuard via udp2raw FakeTCP"
       opt 2 "L3-AUTO" "WireGuard over UDP with FakeTCP fallback"
       opt 3 "gRPC + TLS" "VLESS gRPC with a valid Let's Encrypt certificate"
       opt 4 "GRE" "Kernel L3 tunnel (raw proto 47 or over UDP) + port forwarding"
       opt 5 "IPIP" "Kernel IPv4-in-IPv4 tunnel (raw proto 4 or over UDP) + port forwarding"
       pick 5
       case $CH in
         0) step=2;;
         1) PROTO=wgfake; break;;
         2) PROTO=wgauto; break;;
         3) PROTO=grpc; break;;
         4) PROTO=gre; break;;
         5) PROTO=ipip; break;;
       esac
     else
       opt 1 "TCP"; opt 2 "TCPMux"; opt 3 "UDP"; opt 4 "WS"; opt 5 "WSMux"; opt 6 "WSS"; opt 7 "WSSMux"
       pick 7
       case $CH in
         0) step=2;;
         3) # UDP submenu
            banner; title "UDP Type"
            opt 1 "UDP"      "plain UDP tunnel"
            opt 2 "UDP + FEC" "UDP with forward error correction (gaming-friendly, low latency)"
            pick 2
            case $CH in
              0) continue;;
              1) PROTO=udp;;
              2) PROTO=udpfec;;
            esac
            break;;
         1) PROTO=tcp; break;;
         2) PROTO=tcpmux; break;;
         4) PROTO=ws; break;;
         5) PROTO=wsmux; break;;
         6) PROTO=wss; break;;
         7) PROTO=wssmux; break;;
       esac
     fi;;
  9) banner; title "Paste The Link From The Iran Server"
     ask "Link"; [[ $REPLY == 0 ]] && { step=1; continue; }
     parse_link "$REPLY" && { setup_foreign; return; } || err "Invalid link"; sleep 2;;
  esac
done
setup_iran
}

while true; do
  main_menu
  case $CH in
    0) echo; exit 0;;
    1) setup_flow; pause;;
    2) manage;;
    3) tun_speed;;
    4) tun_status;;
    5) tun_restart;;
    6) tun_uninstall;;
    7) tun_diag;;
  esac
done

