# Google Pixel 9 Pro XL (komodo)

[Denial Mobile](https://denialwm.org) on the Google Pixel 9 Pro XL: Google
Tensor G4 (zumapro), Mali-G715, 16 GB RAM, UFS. The kernel is
[linux-perpetua](https://github.com/PunkUnity/linux-perpetua/tree/komodo) 7.4.
Android stays on slot A, Denial runs from slot B.

## Hardware status

| Component | Status |
| --- | --- |
| Boot | Works, from slot B |
| Display | Works |
| Touch | Works |
| Storage, USB | Works |
| Battery level | Works |
| Charging | Untested, limited to 4.2 V and about 1.1 A |
| GPU | Untested |
| Flashlight | Untested |
| Wi-Fi, Bluetooth | Not working yet |
| Audio | Not working yet |
| Calls, mobile data | Not working yet |
| Cameras | Not working yet |
| Fingerprint | Not working yet |
| Vibration | Not working yet |
| Suspend | Not working yet |

## Downloads

| File | Holds |
| --- | --- |
| [komodo-boot-4.zip](https://github.com/PunkUnity/denial-pixel-9-pro-xl/releases/download/komodo-boot-4/komodo-boot-4.zip) | `boot.img`, the kernel; `SHA256SUMS` |
| [denial-mobile-2026.12.20.zip](https://packages.denialwm.org/images/denial-mobile-2026.12.20.zip) (2.4 GB) | `init_boot.img` and `userdata.img`, from Denial |
| [komodo-install-2026122600.zip](https://releases.grapheneos.org/komodo-install-2026122600.zip) | `dtbo.img`, `vendor_boot.img` and `vendor_kernel_boot.img`, from GrapheneOS |

Unpack them and put the six images into one folder. You also need `fastboot`,
from Android's platform tools.

## Before you start

**Installing erases all data on the phone.** Back up what you want to keep.

- Unlock the bootloader.
- Install [GrapheneOS](https://grapheneos.org/install/web) 2026122600, the tested
  release, start it once, and do not lock the bootloader. Both slots need the
  same bootloader version: if the phone came from another system, let GrapheneOS
  install one update as well.
- Turn off *System Updater* in Android. An Android update writes slot B.
- Charge the phone to 60 % or more.

Turn the phone off, then hold Power and Volume Down until the bootloader appears.
Connect it to the computer and check it:

```sh
fastboot getvar product
fastboot getvar unlocked
fastboot getvar current-slot
fastboot getvar hw-revision
```

It has to say `komodo`, `yes` and `a`. The hardware revision has to be `MP1.0` or
`PVT1.0`.

## Install

From the bootloader:

```sh
fastboot flash dtbo_b dtbo.img
fastboot flash vendor_boot_b vendor_boot.img
fastboot flash vendor_kernel_boot_b vendor_kernel_boot.img
fastboot flash boot_b boot.img
fastboot flash init_boot_b init_boot.img
fastboot set_active b
fastboot reboot
```

Leave the cable in. The phone stops at Denial's install screen, which says "Waiting
for fastboot". This erases Android's data:

```sh
fastboot flash userdata userdata.img
fastboot reboot
```

For SSH, flash your public key before the last `fastboot reboot`:

```sh
fastboot flash ssh-key ~/.ssh/id_ed25519.pub
```

After setup, `ssh YOU@10.77.71.2` reaches the phone over USB.

On a phone that has a partition named `denial`, use
`fastboot flash denial userdata.img` instead. Android then keeps its data.

## First start

The phone starts in setup. Skip Wi-Fi. After a minute at the home screen, check in
the terminal that the start was marked successful:

```sh
sudo slot-success status
```

The bootloader tries slot B three times and then starts Android, which may erase
Denial. `fastboot set_active b` gives it three new tries.

## Updating

- Denial: `sudo pacman -Syu`, once the phone is online.
- Kernel: hold a volume key while the phone starts, until the install screen
  appears. Then `fastboot flash boot boot.img` and `fastboot reboot`.

## Back to Android

```sh
fastboot set_active a
fastboot reboot
```

Android asks for a factory reset. **Never lock the bootloader while Denial is
installed.** Install an official system first.

## Source

- Kernel: [linux-perpetua](https://github.com/PunkUnity/linux-perpetua/tree/komodo), branch `komodo`
- Device: [phonewave](https://github.com/PunkUnity/phonewave/tree/komodo/devices/komodo), branch `komodo`

The kernel is GPL-2.0.

## Credits

- [Denial](https://github.com/denialwm): Denial Mobile, Perpetua and Phonewave
- W4HO, marksikorsky and the other authors of
  [linux-omamobile](https://github.com/omamobile/linux-omamobile): Tensor G4 support
- [luisyr1](https://github.com/luisyr1/komodo-postmarketos): the first Linux on this phone

By PunkUnity. Made with a lot of help from Claude.
