#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Puts Denial on side B of a Pixel 9 Pro XL (komodo). Side A keeps Android.
# The checks follow flash-slot-b.sh of github.com/luisyr1/komodo-postmarketos.
# `go` in the folder above calls it, one step at a time.
#
#   flash.sh FOLDER check    look only, writes nothing (default)
#   flash.sh FOLDER unlock   unlock the bootloader. This erases the phone
#   flash.sh FOLDER write    boot_b and init_boot_b, plus Android's own
#                            dtbo_b, vendor_boot_b and vendor_kernel_boot_b.
#                            Also newer ones, once Denial is on side B
#   flash.sh FOLDER start    switch to side B and start it
#   flash.sh FOLDER room     after the split (rescue.sh split): empties
#                            Android's part and starts Android in it
#   flash.sh FOLDER whole    the same after rescue.sh unsplit, in the whole storage
#   flash.sh FOLDER system   from Denial's rescue: the system to its own
#                            partition, or to userdata when it has none
#   flash.sh FOLDER android  switch back to side A and start it
#
# Side B gets three starts each time `start` is run, until Denial marks itself
# as good. When they are used up the phone starts Android on side A. Without the
# split Android may then erase the data area, and Denial with it, without asking.
#
# FOLDER holds boot.img, init_boot.img, dtbo.img, vendor_boot.img,
# vendor_kernel_boot.img, userdata.img, SHA256SUMS and phone.pub.
set -euo pipefail

BOOTLOADER=ripcurrentpro-17.0-16433847
SIDE_B=(dtbo vendor_boot vendor_kernel_boot init_boot boot)
declare -A SIZE=([boot]=67108864 [init_boot]=8388608 [vendor_boot]=67108864
                 [vendor_kernel_boot]=67108864 [dtbo]=16777216)

green=$'\e[1;32m' red=$'\e[1;31m' blue=$'\e[1;36m' yellow=$'\e[1;33m' off=$'\e[0m'
ok()   { printf '%s  OK%s    %s\n' "$green" "$off" "$*"; }
title() { printf '\n%s== %s ==%s\n' "$blue" "$*" "$off"; }
stop() { printf '\n%sSTOP%s  %s\n      Nothing more is written.\n' "$red" "$off" "$*" >&2; exit 1; }

folder=${1:-}; step=${2:-check}
[[ -n $folder && -d $folder ]] || stop "usage: bash flash.sh FOLDER [check|unlock|write|start|room|whole|system|android]"
folder=$(cd "$folder" && pwd -P)
[[ $step =~ ^(check|unlock|write|start|room|whole|system|android)$ ]] || stop "unknown step: $step"
for tool in fastboot sha256sum; do command -v $tool >/dev/null || stop "$tool is not installed"; done

# The firmware updater of many desktops takes phones in fastboot for itself
if command -v systemctl >/dev/null && systemctl is-active --quiet fwupd.service 2>/dev/null; then
  printf '%sStopping fwupd until the next restart of the PC, it can block the phone. It may ask for your PC password%s\n' "$yellow" "$off"
  sudo systemctl stop fwupd.service || true
fi

# Over ssh nobody sits at the PC, and then Linux may keep the USB port from us.
as=()
seen=$(timeout 15 fastboot devices 2>&1 || true)
if [[ $seen != *fastboot* || $seen == *'no permissions'* ]] && command -v sudo >/dev/null; then
  printf '%sLooking for the phone with sudo, it may ask for your PC password%s\n' "$yellow" "$off"
  if sudo -v && [[ $(timeout --foreground 15 sudo fastboot devices 2>&1 || true) == *fastboot* ]]; then as=(sudo); fi
fi

# The only way to fastboot: reading a variable, writing one of the five side B
# partitions or the system, choosing the side, restarting, emptying Android's
# storage in the steps room and whole, and unlocking in the step unlock. Anything else stops.
fb() {
  case "$*" in
    devices | reboot | "set_active a" | "set_active b" | "flashing get_unlock_ability") ;;
    "flashing unlock") [[ $step == unlock ]] || stop "not allowed: $*" ;;
    "getvar "[a-z]*) [[ $2 =~ ^[a-z0-9_:-]+$ && $# == 2 ]] || stop "not allowed: $*" ;;
    "flash "*_b" $folder/"*.img)
      [[ $# == 3 && -n ${SIZE[${2%_b}]:-} && $3 == "$folder/${2%_b}.img" ]] || stop "not allowed: $*" ;;
    "flash userdata $folder/userdata.img" | "flash denial $folder/userdata.img" | "flash ssh-key $folder/phone.pub")
      [[ $step == system ]] || stop "not allowed: $*" ;;
    "erase userdata" | "erase metadata") [[ $step == room || $step == whole ]] || stop "not allowed: $*" ;;
    *) stop "not allowed: $*" ;;
  esac
  timeout --foreground "${wait:-900}" ${as[@]+"${as[@]}"} fastboot "$@"
}
must() { fb "$@" || stop "'fastboot $1 ${2:-}' did not work. Leave the phone as it is and run this step again"; }

value() { # the bootloader's answer, empty when it does not know the name
  local out
  out=$(wait=15 fb getvar "$1" 2>&1) || true
  sed -n "s/\r//; s/^\((bootloader) \)\{0,1\}$1: *//p" <<<"$out" | sed -n 1p
}
want() {
  local got; got=$(value "$1")
  [[ $got == "$2" ]] || stop "This is not so: $3. The phone says '${got:-nothing}', it has to be '$2'"
  ok "$3"
}
ask() {
  printf '\n%s%s%s\nType %s and press Enter to go on: ' "$yellow" "$1" "$off" "$2"
  local answer; read -r answer
  [[ $answer == "$2" ]] || stop "you did not type $2"
}

one_phone() {
  local n; n=$(wait=15 fb devices | grep -c . || true)
  [[ $n == 1 ]] || stop "$n phones in fastboot, it must be exactly one"
  ok "one phone in fastboot"
}

images() {
  title "Files"
  local p want got
  for p in "$@"; do
    [[ -f $folder/$p.img ]] || stop "$p.img is missing"
    want=$(awk -v n="$p.img" '$2 == n || $2 == "*" n {print $1}' "$folder/SHA256SUMS")
    got=$(sha256sum <"$folder/$p.img" | cut -d' ' -f1)
    [[ -n $want && $got == "$want" ]] || stop "$p.img is not the file it should be"
    [[ -z ${SIZE[$p]:-} || $(stat -c %s "$folder/$p.img") == "${SIZE[$p]}" ]] || stop "$p.img has the wrong size"
    ok "$p.img"
  done
}

not_rescue() {
  [[ $(value denial-install) != yes ]] || stop "this is Denial's rescue. Hold Power + Volume Down until the bootloader shows, then run this step again"
}
phone() {
  title "Phone"
  one_phone
  not_rescue
  want product komodo "it is a Pixel 9 Pro XL"
  want is-userspace no "in Google's bootloader"
  want unlocked yes "unlocked"
  want version-bootloader "$BOOTLOADER" "the bootloader has the tested version"
  local board; board=$(value hw-revision)
  [[ $board == MP1.0 || $board == PVT1.0 ]] || stop "board '${board:-unknown}': the kernel knows MP1.0 and PVT1.0 only"
  ok "board: $board"
}
no_update() { # an Android update that is not finished writes to side B
  local state; state=$(value snapshot-update-status)
  if [[ -z $state ]]; then
    ask "The phone does not say whether an Android update is under way. Go on only if Android has no update waiting for a restart." NO-UPDATE
  elif [[ $state == none ]]; then ok "no Android update is under way"
  else stop "an Android update is not finished ($state). Start Android and let it finish"; fi
}
gib() { # the size of a partition in whole GiB, 0 when the phone has none
  local size; size=$(value "partition-size:$1")
  [[ $size =~ ^(0x)?[0-9a-fA-F]+$ ]] && echo $((16#${size#0x} >> 30)) || echo 0
}
own() { # sets denial: the GiB of Denial's own partition, 0 when there is none. No answer is not "none"
  denial=$(gib denial)
  ((denial == 0)) || return 0
  (($(gib userdata) > 0)) || stop "the phone does not say how its storage is divided. Plug the cable in again and run this step again"
  denial=$(gib denial)
}
side_a() { # choosing a side clears its mark, and the system sets it again once it is up
  [[ $(value slot-successful:a) == yes ]] ||
    stop "Android on side A has not come up since it was chosen. Run the step android, wait for Android's screen, and come back"
  ok "Android on side A has started before"
  want slot-unbootable:a no "side A can start"
}
mine() { # this phone, for the note that this PC has put Denial's files on its side B
  local serial; serial=$(value serialno)
  [[ -n $serial ]] && sha256sum <<<"$serial" | cut -d' ' -f1
}
empty_android() {
  ask "This empties Android's storage, like a factory reset, and starts Android. It sets itself up again${1:-}." ERASE-ANDROID
  must erase userdata
  must erase metadata
  must set_active a
  want current-slot a "side A is the active one"
  must reboot
  title "Starting Android. The first start takes a few minutes"
}

case $step in
unlock)
  title "Phone"
  one_phone
  want product komodo "it is a Pixel 9 Pro XL"
  want is-userspace no "in Google's bootloader"
  [[ $(value unlocked) != yes ]] || stop "it is unlocked already, there is nothing to do here"
  want unlocked no "still locked"
  side=$(value current-slot) version=$(value version-bootloader)
  [[ $(wait=15 fb flashing get_unlock_ability 2>&1 || true) =~ get_unlock_ability:\ *1 ]] ||
    stop "OEM unlocking is off. Start Android, turn it on in the developer options, and come back"
  ok "OEM unlocking is on"
  no_update
  ask "This erases EVERYTHING on the phone. Unlocking cannot keep any data." UNLOCK
  printf '\n%sNow look at the phone:%s\n  1. Press a Volume button until it says  Unlock the bootloader\n  2. Press the Power button\n\n' "$yellow" "$off"
  must flashing unlock
  # The bootloader says OKAY first and asks then. While it asks it answers nothing
  sleep "${KOMODO_PAUSE:-5}"; no=0 until=$((SECONDS + 600)) state=
  while ((SECONDS < until && no < 2)); do
    state=$(value unlocked)
    case $state in yes) break ;; no) no=$((no + 1)) ;; *) no=0 ;; esac
    sleep "${KOMODO_PAUSE:-5}"
  done
  [[ $state != no ]] || stop "the phone is still locked. If you chose 'Do not unlock' nothing happened, run this step again"
  [[ $state == yes ]] || stop "the phone does not answer. If its screen says 'Device state: unlocked', press Power on 'Start' and go on with the guide"
  ok "the phone is unlocked and empty"
  # The update that comes next writes side A. Side B keeps the bootloader it has now
  if [[ $side == b && $version == "$BOOTLOADER" ]]; then ok "side B has the tested bootloader: if GrapheneOS is on this phone, it can stay"
  else printf '%s      Next, put GrapheneOS on it with the web installer, also when it has GrapheneOS already%s\n' "$yellow" "$off"; fi
  must reboot
  title "Starting Android. The first start takes a few minutes"
  ;;
check | write)
  images "${SIDE_B[@]}"
  [[ -s $folder/phone.pub ]] || stop "phone.pub is missing: run the step get first, without it nobody gets into the rescue"
  ok "the key of this PC"
  phone
  no_update
  side_a
  me=$(mine || true) again=
  if [[ $(value current-slot) == b && -n $me && -f $folder/side-b && $(<"$folder/side-b") == "$me" ]]; then
    again=1; ok "side B is the active one, and this PC has put Denial's files there before"
  else want current-slot a "side A is the active one"; fi
  for p in "${SIDE_B[@]}"; do
    size=$(value "partition-size:${p}_b")
    [[ $size =~ ^(0x)?[0-9a-fA-F]+$ ]] || stop "${p}_b has size '$size'"
    ((16#${size#0x} == SIZE[$p])) || stop "${p}_b has size $size"
  done
  ok "the five side B partitions have the right size"
  if [[ $step == check ]]; then
    title "All good, nothing was written"; exit 0
  fi
  if [[ -n $again ]]; then
    ask "This writes newer files over Denial's five on side B. Denial, side A and your data are not touched.
Go on only if this phone last started Denial or its rescue. If it last started Android, an update
has put Android on side B, and this would break it." DENIAL-RAN
  else ask "This writes five partitions on side B. Side A and your data are not touched." SIDE-B; fi
  [[ -z $me ]] || printf '%s\n' "$me" >"$folder/side-b"
  for p in "${SIDE_B[@]}"; do
    title "${p}_b"; must flash "${p}_b" "$folder/$p.img"
  done
  if [[ -n $again ]]; then title "Side B is written. Run the step start next"
  else title "Side B is written. The phone still starts from side A"; fi
  ;;
start)
  phone
  no_update
  if [[ $(value slot-successful:a) == yes && $(value slot-unbootable:a) == no ]]; then ok "side A can start"
  else
    ask "Android on side A is not marked as working. If Denial does not start, there may be no Android to go back to without installing it again." NO-ANDROID
  fi
  own
  if ((denial > 0)); then
    ok "Denial has $denial GiB of its own, Android $(gib userdata)"
    ask "This starts side B with three fresh tries. When they are used up the phone starts Android." START-B
  else
    ask "This starts side B with three fresh tries. When they are used up the phone starts Android, which may erase a Denial that is installed." START-B
  fi
  must set_active b
  want current-slot b "side B is the active one"
  must reboot
  title "Starting. Denial comes up, or its rescue while it is not installed yet"
  ;;
room)
  phone
  no_update
  want slot-unbootable:a no "side A can start"
  android=$(gib userdata) denial=$(gib denial)
  ((denial >= 32 && android >= 32)) || stop "the bootloader sees $android GiB for Android and $denial GiB for Denial. The split is not there"
  ok "the bootloader sees the split: Android $android GiB, Denial $denial GiB"
  empty_android " in its smaller part"
  ;;
whole)
  phone
  no_update
  want slot-unbootable:a no "side A can start"
  own
  ((denial == 0)) || stop "Denial still has its own storage. Run the step unsplit first, in Denial's rescue"
  ok "the storage is one piece, $(gib userdata) GiB"
  empty_android
  ;;
system)
  images userdata
  title "Phone"
  one_phone
  want denial-install yes "in Denial's rescue"
  want product "Google Pixel 9 Pro XL" "it is a Pixel 9 Pro XL"
  want current-slot b "started from side B"
  own
  if ((denial > 0)); then
    ok "Denial has $denial GiB of its own"
    ask "This puts Denial into its own partition and erases what is there. Android's storage is not touched." DENIAL
    wait=3600 must flash denial "$folder/userdata.img"
  else
    ask "The storage is NOT split: Denial has no partition of its own. This erases Android's data and apps and puts Denial in their place. To keep Android, stop here and do the step split first." ERASE-DATA
    wait=3600 must flash userdata "$folder/userdata.img"
  fi
  [[ ! -s $folder/phone.pub ]] || must flash ssh-key "$folder/phone.pub"
  title "The system is in"
  printf 'Now hold Power + Volume Down until the bootloader shows, and run the step start again:\nthat gives side B three fresh tries.\n'
  ;;
android)
  title "Phone"
  one_phone
  not_rescue
  want product komodo "it is a Pixel 9 Pro XL"
  want is-userspace no "in Google's bootloader"
  own
  if ((denial > 0)); then
    ask "This goes back to Android on side A. Denial stays in its own partition." SIDE-A
  else
    ask "This goes back to Android on side A. Once Denial is in the data area, Android erases it or asks for a factory reset. Copy off what you need first." SIDE-A
  fi
  must set_active a
  want current-slot a "side A is the active one"
  must reboot
  title "Starting Android"
  ;;
esac
