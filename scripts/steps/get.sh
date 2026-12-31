#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Gets everything the phone needs into files/, each file checked against the sum below, and makes a key for
# Denial's rescue. boot.img, the kernel, comes with this folder, and its sum in boot.sum. It needs 11 GB of room
# and touches no phone. Run it again after a broken download: the files that are complete stay.
set -Eeuo pipefail
export LC_ALL=C
D=$(cd "$(dirname "$0")/.." && pwd -P)
GRAPHENE=https://releases.grapheneos.org/komodo-install-2026122600.zip
DENIAL=https://packages.denialwm.org/images/denial-mobile-2026.12.20.zip
stock_sums='31347816ecd96da282bded9d8bd75439e7d9d4271fda1114e79a49184d7c3b6c dtbo.img
464e65f9f4499d9d1c99e7b173ee8fe936118783eef4eeceb2210d9f908ffc8d vendor_boot.img
93bcadb90ab81f161fd814ddd1504bfc97ab72a9aaa81f8a0556261c8ce0785a vendor_kernel_boot.img'
init_boot_sum=0ddacba4928ccb7b0d6cfd12dd2b625e1975f86a3e2758effd6ec0572068df70
userdata_sum=e61bfbfef5e4caf778d7dc6c3a1614851079cbc64a78743bc37773fb57ce10eb
r=$'\e[1;31m' g=$'\e[1;32m' b=$'\e[1;36m' y=$'\e[1;33m' n=$'\e[0m'
stop() { trap - ERR; printf '\n%sGET-STOPPED: %s%s\n' "$r" "$*" "$n"; exit 1; }
trap 'stop "error in line $LINENO"' ERR
say() { printf '\n%s>>> %s%s\n' "$b" "$*" "$n"; }
ok() { printf '%s    OK  %s%s\n' "$g" "$*" "$n"; }
is() { [[ -f $1 && $(sha256sum < "$1" | cut -d' ' -f1) == "$2" ]]; }

say '1/4 Tools'
need=()
for tool in fastboot python3 curl unzip ssh ssh-keygen ip sha256sum; do command -v $tool > /dev/null || need+=("$tool"); done
(( ! ${#need[@]} )) || stop "these are not installed on this PC: ${need[*]}. On Arch: sudo pacman -S --needed android-tools python curl unzip openssh iproute2. On Debian, Ubuntu: sudo apt install fastboot python3 curl unzip openssh-client iproute2"
ok 'all there'
mkdir -p "$D/files" "$D/key" "$D/look"; chmod 700 "$D/key" "$D/look"; cd "$D/files"

say '2/4 The kernel, and three files of the tested Android'
[[ -s boot.sum ]] && is boot.img "$(cut -d' ' -f1 boot.sum)" || stop 'files/boot.img is not the one that belongs to these steps. Unpack the download again'
ok 'boot.img'
have=1; while read -r sum name; do is "$name" "$sum" || have=0; done <<< "$stock_sums"
if (( ! have )); then
    mapfile -t names < <(awk '{print $2}' <<< "$stock_sums")
    python3 -I "$D/steps/zip-part" "$GRAPHENE" "${names[@]}" || stop 'the download broke off. Run the same step again'
    while read -r sum name; do is "$name" "$sum" || stop "$name is not the file that was tested"; done <<< "$stock_sums"
fi
ok "GrapheneOS 2026122600: $(awk '{printf "%s ", $2}' <<< "$stock_sums")"

say '3/4 Denial Mobile'
if ! is denial-init_boot.img "$init_boot_sum" || ! is userdata.img "$userdata_sum"; then
    free=$(df -Pm . | awk 'NR == 2 {print $4}'); (( free > 11000 )) || stop "Denial needs 11 GB of room here, only $free MB are free"
    printf '%s    2.4 GB, this takes a while%s\n' "$y" "$n"
    curl -fL --retry 3 -# -o denial.zip.part "$DENIAL" || stop 'the download broke off. Run the same step again'
    mkdir -p unpack
    unzip -qoj denial.zip.part '*init_boot.img' '*userdata.img' -d unpack || { rm -f denial.zip.part; stop 'the download is damaged and was thrown away. Run the same step again'; }
    mv unpack/init_boot.img denial-init_boot.img; mv unpack/userdata.img userdata.img; rmdir unpack
    is denial-init_boot.img "$init_boot_sum" && is userdata.img "$userdata_sum" || { rm -f denial.zip.part; stop 'these are not the files that were tested'; }
    rm -f denial.zip.part
fi
ok 'Denial Mobile 2026.12.20'

say '4/4 A key for the rescue, for this PC only'
[[ -f $D/key/phone ]] || ssh-keygen -q -t ed25519 -N '' -C denial-rescue -f "$D/key/phone"
cp "$D/key/phone.pub" phone.pub
python3 -B "$D/steps/with-key" denial-init_boot.img phone.pub init_boot.img || stop 'the startup file with the key was not made'
sha256sum boot.img init_boot.img dtbo.img vendor_boot.img vendor_kernel_boot.img userdata.img > SHA256SUMS
ok "init_boot.img: Denial's own, plus the key"
printf '\n%sGET-DONE. Everything is on this PC. No phone was touched.%s\n' "$g" "$n"
