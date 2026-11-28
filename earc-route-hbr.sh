#!/bin/sh
# earc-route-hbr.sh: turn on HBR eARC audio for apps on a rooted LG webOS 6 TV.
#
#   install [APP_ID...]  copy the module, its loader and this script to /var/lib/webosbrew/earc-route-hbr,
#                        remember APP_ID... (apps that get the lease node in their sandbox), hook this
#                        script into Homebrew Channel's boot scripts, then run `boot`
#   boot                 load the module (earc-route-load.sh checks the kernel first), set its HBR
#                        parameters, and create the lease node /dev/earc_route: on the host, and in the
#                        sandbox of each APP_ID that has one
#   refresh              create the nodes again (after installing or first opening an app)
#   remove               undo `install`; the module stays loaded, switched off, until the next reboot
#   status               key=value lines
#
# The module, earc-route-load.sh and this script must sit in one directory (or the module in ./out).
# Runs as root. install, boot, refresh and remove end with one line: `hbr: active`, `hbr: removed` or
# `hbr: REFUSED: <why>`.
D=/var/lib/webosbrew/earc-route-hbr
HOOK=/var/lib/webosbrew/init.d/30-earc-route-hbr
P=/sys/module/earc_route/parameters
KO=earc_route-4.4.ko

nodes() {
    minor=$(cut -d: -f2 /sys/class/misc/earc_route/dev 2>/dev/null)
    [ -n "$minor" ] || return 1
    dirs=/dev
    for app in $(cat "$D/apps" 2>/dev/null); do
        [ -d "/var/palm/jail/$app/dev" ] && dirs="$dirs /var/palm/jail/$app/dev"
    done
    for dir in $dirs; do
        rm -f "$dir/earc_route"
        mknod "$dir/earc_route" c 10 "$minor" && chmod 666 "$dir/earc_route" || return 1
    done
}

case "$1" in
install)
    [ "$(id -u)" = 0 ] || { echo "hbr: REFUSED: not root"; exit 1; }
    HERE=$(cd "$(dirname "$0")" && pwd)
    SRC=$HERE; [ -f "$SRC/$KO" ] || SRC=$HERE/out
    [ -f "$SRC/$KO" ] && [ -f "$HERE/earc-route-load.sh" ] || { echo "hbr: REFUSED: no module or loader beside $0"; exit 1; }
    shift
    for app in "$@"; do
        case "$app" in ""|*[!A-Za-z0-9._-]*|.*) echo "hbr: REFUSED: bad app id: $app"; exit 1 ;; esac
    done
    mkdir -p "$D" /var/lib/webosbrew/init.d || exit 1
    cp "$SRC/$KO" "$HERE/earc-route-load.sh" "$HERE/earc-route-hbr.sh" "$D/" || exit 1
    echo "$*" > "$D/apps"
    printf '#!/bin/sh\nexec sh %s/earc-route-hbr.sh boot\n' "$D" > "$HOOK" && chmod 755 "$HOOK" || exit 1
    exec sh "$D/earc-route-hbr.sh" boot
    ;;
boot)
    if [ ! -e /sys/module/earc_route ]; then
        out=$(sh "$D/earc-route-load.sh" --dts-hd </dev/null 2>&1) || { echo "hbr: REFUSED: $(echo "$out" | tail -n 1)"; exit 1; }
    fi
    [ -w "$P/es_ch" ] || { echo "hbr: REFUSED: another earc_route build is loaded (dts_restore_plus?); reboot without it"; exit 1; }
    echo 8 > "$P/es_ch"; echo 192000 > "$P/es_rate"; echo 1 > "$P/es_out"; echo 6 > "$P/arc_type"
    echo 1 > "$P/enabled"
    nodes || { echo "hbr: REFUSED: no /dev/earc_route"; exit 1; }
    echo "hbr: active"
    ;;
refresh)
    [ "$(cat "$P/enabled" 2>/dev/null)" = 1 ] || { echo "hbr: REFUSED: not active"; exit 1; }
    nodes || { echo "hbr: REFUSED: no /dev/earc_route"; exit 1; }
    echo "hbr: active"
    ;;
remove)
    rm -f /dev/earc_route
    for app in $(cat "$D/apps" 2>/dev/null); do rm -f "/var/palm/jail/$app/dev/earc_route"; done
    rm -f "$HOOK"; rm -rf "$D"
    [ -w "$P/enabled" ] && echo 0 > "$P/enabled"
    echo "hbr: removed"
    ;;
status)
    echo "root=$([ "$(id -u)" = 0 ] && echo 1 || echo 0)"
    echo "kernel=$(uname -r)"
    echo "installed=$([ -x "$HOOK" ] && echo 1 || echo 0)"
    echo "loaded=$([ -e /sys/module/earc_route ] && echo 1 || echo 0)"
    echo "ours=$([ -w "$P/es_ch" ] && echo 1 || echo 0)"
    echo "enabled=$(cat "$P/enabled" 2>/dev/null || echo 0)"
    echo "node.host=$([ -c /dev/earc_route ] && echo 1 || echo 0)"
    for app in $(cat "$D/apps" 2>/dev/null); do
        jail=/var/palm/jail/$app
        if [ -c "$jail/dev/earc_route" ]; then s=node
        elif [ -d "$jail/dev" ]; then s=no-node
        else s=not-opened; fi
        echo "app.$app=$s"
    done
    ;;
*)
    echo "usage: $0 install [APP_ID...] | boot | refresh | remove | status"; exit 2
    ;;
esac
