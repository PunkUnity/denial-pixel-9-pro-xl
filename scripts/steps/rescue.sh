#!/usr/bin/env bash
# Talks to Denial's rescue mode on the phone over USB. log and backup only read from the phone.
#
#   rescue.sh log      what the kernel says about the phone's parts, and what a failed start left behind
#   rescue.sh backup   a copy of every partition but super, userdata and denial, into ~/komodo-backup
#   rescue.sh split    gives Denial storage of its own beside Android's: 60 GiB stay with Android,
#                           or as many as you say (split 80). It changes the phone's partition table
#   rescue.sh unsplit  puts the table from before the split back
#   rescue.sh status NAME   not the rescue: asks the running Denial, as the account NAME made in its
#                           setup, whether everything started and side B is marked good
#
# The copies hold the phone's own numbers, keys and calibration, which nobody can download again.
# They stay on this PC: never on GitHub, never in a chat.
set -Eeuo pipefail
export LC_ALL=C
umask 077
here=$(cd "$(dirname "$0")" && pwd -P)
W=${KOMODO_WORK:-${here%/*}}
store=${KOMODO_BACKUP:-$HOME/komodo-backup}
host=${KOMODO_HOST:-10.77.71.2} port=${KOMODO_PORT:-22}
first=(efs efs_backup modem_userdata persist devinfo mfg_data)
r=$'\e[1;31m' g=$'\e[1;32m' b=$'\e[1;36m' y=$'\e[1;33m' n=$'\e[0m'
stop() { trap - ERR; printf '\n%sRESCUE-STOPPED: %s%s\n' "$r" "$*" "$n"; exit 1; }
trap 'stop "error in line $LINENO"' ERR
say() { printf '\n%s>>> %s%s\n' "$b" "$*" "$n"; }
ok() { printf '%s    OK  %s%s\n' "$g" "$*" "$n"; }
step=${1:-}
[[ $step =~ ^(log|backup|split|unsplit|status)$ ]] || stop 'usage: rescue.sh log|backup|split|unsplit|status'
[[ -f $W/key/phone ]] || stop 'there is no key for the phone yet. Run the step get first'
via=(ssh -F none -i "$W/key/phone" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
    -o LogLevel=ERROR -o ConnectTimeout=8 -o ServerAliveInterval=10 -p "$port")
phone() { "${via[@]}" -n "root@$host" "$@"; }

say 'The phone'
if [[ $host == 10.77.71.2 ]]; then
    # The rescue gives the PC no address, so the PC takes 10.77.71.1. The cable's network card has a
    # number made from the first name in our device tree, google,zumapro-komodo
    mac=$(printf zumapro-komodo | md5sum | sed 's/^\(..\)\(..\)\(..\)\(..\).*/02:\1:\2:\3:\4:01/')
    card=$(ip -o link 2>/dev/null | awk -v m="$mac" 'index($0, m) {sub(":", "", $2); print $2; exit}' || true)
    [[ -n $card ]] || stop "the phone is not on USB, or $([[ $step == status ]] && echo 'Denial is not running yet' || echo 'not in the rescue')"
    if ! ip -o address show dev "$card" | grep -q '10\.77\.71\.1/'; then
        printf '%s    One network setting for the cable, it may ask for your PC password%s\n' "$y" "$n"
        ! command -v nmcli > /dev/null || sudo nmcli device set "$card" managed no || true
        sudo ip address add 10.77.71.1/30 dev "$card"; sudo ip link set "$card" up; sleep 1
    fi
fi
if [[ $step == status ]]; then
    name=${2:-}; [[ -n $name ]] || read -rp 'The account name you made in the setup of Denial: ' name
    [[ $name =~ ^[a-z_][a-z0-9_-]*$ ]] || stop 'an account name has only small letters, digits, _ and -'
    printf '%s    It asks for the password you made in the setup of Denial%s\n' "$y" "$n"
    "${via[@]}" -t "$name@$host" 'uname -r; echo; systemctl --failed --no-pager --no-legend | cut -c1-120; echo "Services that failed: $(systemctl --failed --no-legend --plain | wc -l)"; sudo slot-success status' ||
        stop 'side B is not marked good yet, or the phone did not let this PC in. The lines above say which'
    printf '\n%sSTATUS-DONE. Side B is marked good, it starts by itself until you choose the other side.%s\n' "$g" "$n"; exit 0
fi
phone true || stop 'the phone does not let this PC in'
[[ $(phone 'cat /etc/init-boot-release') == *id=* ]] || stop "this is not Denial's rescue"
ok "in Denial's rescue"

if [[ $step == log ]]; then
    say 'What the kernel says'
    mkdir -p "$W/look"; out=$W/look/phone-$(date +%Y%m%d-%H%M%S).log
    phone 'uname -r; dmesg; echo ==waiting; mkdir -p /tmp/d; mount -t debugfs d /tmp/d 2>/dev/null; cat /tmp/d/devices_deferred; echo ==inputs; grep Name /proc/bus/input/devices; echo ==disks; cat /proc/partitions' > "$out" || true
    ok "$(wc -l < "$out") lines in $out"
    # A crash leaves its last lines in memory, the installed system its journal in the data area
    left=${out%.log}; mkdir -p "$left"
    phone 'cd /; for d in sys/fs/pstore newroot/var/log/journal; do [ -z "$(ls -A $d 2>/dev/null)" ] || echo $d; done | xargs -r tar -c 2>/dev/null' > "$left/left.tar" || true
    if [[ -s $left/left.tar ]] && tar -tf "$left/left.tar" > /dev/null 2>&1; then tar -xf "$left/left.tar" -C "$left" --no-same-owner --no-same-permissions; fi
    # Half of a terminal code, cut off, would hide everything that is printed after it
    clean() { LC_ALL=C sed -E 's/\x1b[]P^_X][^\x07\x1b]*(\x07|\x1b\\)//g; s/\x1b\[[0-?]*[ -/]*[@-~]//g; s/\x1b.?//g' | tr -d '\000-\010\013-\037\177'; }
    hide() { clean | grep -aviE 'serial|imei|mac addr|bootconfig|command line|([0-9a-f]{2}:){5}[0-9a-f]{2}' | cut -c1-160 || true; }
    printf '\n%sIf you ask for help, send this:%s\n' "$y" "$n"
    crash=$(find "$left/sys/fs/pstore" -type f 2>/dev/null | sort | head -n 1 || true)
    [[ -z $crash ]] || { echo '==crash'; tail -n 40 "$crash" | hide; }
    if [[ -d $left/newroot/var/log/journal ]] && command -v journalctl > /dev/null; then
        echo '==journal of the last start of Denial'
        journalctl -q -D "$left/newroot/var/log/journal" -b -p 3 --no-pager -o short-monotonic --no-hostname 2>/dev/null | hide | tail -n 40 || true
        journalctl -q -D "$left/newroot/var/log/journal" -b --no-pager -o short-monotonic --no-hostname 2>/dev/null | hide | tail -n 8 || true
    fi
    sed -n '/^==waiting/,$p' "$out" | clean | sed -n 1,60p
    grep -aiE 'error|fail|timed? ?out|warn|oops|panic|unable' "$out" | hide | head -n 50 || true
    printf '\n%sLOG-DONE%s\n' "$g" "$n"; exit 0
fi

if [[ $step == split || $step == unsplit ]]; then
    kept=$(find "$store" -mindepth 2 -maxdepth 2 -name SHA256SUMS 2>/dev/null | sort | tail -n 1 || true)
    [[ -n $kept ]] || stop 'there is no backup of this phone yet. Run the step backup first'
    # The file done comes last, so with it the backup ran to its end
    (cd "$(dirname "$kept")" && [[ -f "done" ]] || exit 1; for p in "${first[@]}"; do grep -q "  $p.img$" SHA256SUMS || exit 1; done; sha256sum -c --quiet SHA256SUMS) ||
        stop 'the last backup is not complete. Run the step backup again'
    if [[ $step == split ]]; then # copied from this phone, and not from before Android ran again
        now=$(phone 'for b in /sys/class/block/sd*; do ! grep -qx PARTNAME=efs $b/uevent || sha256sum < /dev/${b##*/}; done' | cut -d' ' -f1)
        [[ -n $now && $now == "$(sha256sum < "${kept%SHA256SUMS}efs.img" | cut -d' ' -f1)" ]] || stop 'the last backup is not from this phone as it is now. Run the step backup again'
    fi
    ok "the backup ${kept%/SHA256SUMS} is complete"
    [[ $(phone 'cat /proc/mounts') != *' /newroot '* ]] || printf '%s    Denial is installed on this phone. The next step erases it.%s\n' "$y" "$n"
    tables=$store/tables; ssh=$(LC_ALL=C.UTF-8 printf '%q ' "${via[@]}")
    if [[ $step == split ]]; then
        say 'The split'; what=(write "${2:-60}")
    else
        # The oldest one is Google's own table, from before the first split
        old=$(find "$tables" -mindepth 2 -maxdepth 2 -name before-head.bin 2>/dev/null | sort | head -n 1 || true)
        [[ -n $old ]] || stop 'there is no table from before a split on this PC'
        say 'Back to one storage'; what=(restore "$(dirname "$old")")
    fi
    python3 -B "$here/repartition" "root@$host" "${what[@]}" --save "$tables" --ssh "$ssh" ${KOMODO_YES:+--yes} || {
        # 1: before anything was written
        (( $? == 1 )) || stop 'something on the phone may be different now. Leave it on and in the rescue, and read "The split went wrong" in the guide'
        stop 'nothing on the phone was changed. The line above says why'
    }
    printf '\n%s%s-DONE. Now hold Power + Volume Down until the bootloader shows.%s\n' "$g" "${step^^}" "$n"
    [[ $step == split ]] || printf 'The storage is one piece again and Denial is gone. The step whole starts Android in it.\n'
    exit 0
fi

say 'What is on the phone'
# shellcheck disable=SC2016 # the phone fills these in
list=$(phone 'for d in /sys/class/block/sd*; do p=$(sed -n s/^PARTNAME=//p $d/uevent); echo "${d##*/} $(( $(cat $d/size) * 512 )) ${p:--}"; done')
for p in "${first[@]}"; do awk -v p="$p" '$3 == p {f = 1} END {exit !f}' <<< "$list" || stop "the phone shows no $p"; done
jobs=$(for p in "${first[@]}"; do awk -v p="$p" '$3 == p' <<< "$list"; done
    awk -v f=" ${first[*]} super userdata denial " '$3 != "-" && !index(f, " " $3 " ")' <<< "$list")
total=$(awk '{s += $2} END {print int(s / 1048576) + 1}' <<< "$jobs")
mkdir -p "$store"; free=$(df -Pm "$store" | awk 'NR == 2 {print $4}')
(( total < 16384 )) || stop "$total MB is more than it should be"
(( free > total + 1024 )) || stop "$total MB are needed, only $free MB are free"
ok "$(wc -l <<< "$jobs") partitions, $total MB"

say 'Copy, each one compared with the phone'
to=$store/$(date +%Y-%m-%d-%H%M%S); mkdir "$to"
copy() { # device file command
    local want got
    for _ in 1 2 3; do
        want=$(phone "$3 | sha256sum" | cut -d' ' -f1) || continue
        phone "$3" > "$to/$2.part" || continue
        got=$(sha256sum < "$to/$2.part" | cut -d' ' -f1)
        if [[ -n $want && $want == "$got" ]]; then
            mv "$to/$2.part" "$to/$2"; printf '%s  %s\n' "$got" "$2" >> "$to/SHA256SUMS"; return 0
        fi
    done
    stop "$2 did not arrive the way it is on the phone"
}
count=0
while read -r dev size name; do
    [[ $dev =~ ^sd[a-z]+[0-9]+$ && $name =~ ^[A-Za-z0-9_.-]+$ ]] || stop "odd partition name: $name"
    [[ ! -e $to/$name.img ]] || name=$name-$dev
    copy "$dev" "$name.img" "cat /dev/$dev"
    [[ $(stat -c %s "$to/$name.img") == "$size" ]] || stop "$name.img has the wrong size"
    count=$((count + 1)); case " ${first[*]} " in *" $name "*) ok "$name" ;; *) (( count % 10 )) || printf '    %s done\n' "$count" ;; esac
done <<< "$jobs"
while read -r dev _ name; do
    [[ $name == - && $dev =~ ^sd[a-z]+$ ]] || continue
    copy "$dev" "table-$dev.img" "dd if=/dev/$dev bs=4096 count=6 2>/dev/null"
    copy "$dev" "table-$dev-end.img" "dd if=/dev/$dev bs=4096 skip=\$(( \$(cat /sys/block/$dev/size) / 8 - 5 )) count=5 2>/dev/null"
done <<< "$list"
(cd "$to" && sha256sum -c --quiet SHA256SUMS) || stop 'a copy changed on this PC'
: > "$to/done"
ok "$count partitions and the partition tables, all the same as on the phone"
printf '\n%sBACKUP-DONE. It is in ~/komodo-backup/%s. Keep it, and keep it private.%s\n' "$g" "${to##*/}" "$n"
