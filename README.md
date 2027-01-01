# Google Pixel 9 Pro XL (komodo)

[Denial Mobile](https://denialwm.org) on the Google Pixel 9 Pro XL: Google
Tensor G4 (zumapro), Mali-G715, 16 GB RAM, UFS. The kernel is
[linux-perpetua](https://github.com/PunkUnity/linux-perpetua/tree/komodo) 7.4.
The phone's own files and services are in
[phonewave](https://github.com/PunkUnity/phonewave/tree/komodo/devices/komodo).
Android stays on slot A, Denial runs from slot B.

## Hardware status

| Component | Status |
| --- | --- |
| Boot | Works, also beside Android |
| Display, brightness | Works, 60 Hz |
| Touch, double tap to wake | Work |
| Storage, USB | Works |
| Battery, charging | Works |
| Wi-Fi | Works |
| Vibration | Works |
| Bluetooth | Starts, pairing not tested yet |
| Updates with `pacman` | Work |
| GPU, flashlight | Work |
| Cameras | All four work, after [one extra step](#cameras) |
| Speakers, volume | Work, after [one extra step](#sound-and-rotation) |
| Rotation, light sensor | Work, after the same step |
| Modem | Starts and reads the SIM, [not in a network yet](https://github.com/PunkUnity/phonewave/tree/komodo/devices/komodo#modem) |
| Calls, GPS | Not working yet |
| Fingerprint | Not working yet |
| Suspend | Not working yet |

Tested on one phone, board `MP1.0`, since 31 December 2026. This list changes as
parts start to work.

## Install

**Everything here erases the phone.** Pick one of these:

1. [Denial only, by hand](#1-denial-only-by-hand)
2. [Denial beside Android, by hand](#2-denial-beside-android-by-hand)
3. [Denial only, with the script](#3-denial-only-with-the-script)
4. [Denial beside Android, with the script](#4-denial-beside-android-with-the-script)

By hand you type ordinary `fastboot` commands. For Denial only, that is all there is
to it. Beside Android the storage has to be split, which by hand is long and easy to
get wrong, so the script is recommended there. It is optional: a download that runs
the same steps and checks the phone before each one.

## Prepare the phone

For all four ways:

1. Back up what you want to keep.
2. Unlock the bootloader. **This erases the phone.** In Android open *Settings*,
   *About phone* and tap *Build number* seven times. Then turn on *OEM unlocking* in
   *System*, *Developer options*. Enter the bootloader as described below, run
   `fastboot flashing unlock`, choose *Unlock the bootloader* on the phone with a
   volume key and confirm with Power.
3. Install [GrapheneOS](https://grapheneos.org/install/web) 2026122600, the tested
   release. **Do not lock the bootloader** at the end. If the phone ran another
   system before, let GrapheneOS install one update too, so that both slots have
   the same bootloader.
4. Start Android once, and turn off *System Updater* in its settings (*Apps*, *See
   all apps*, menu, *Show system*). An Android update would overwrite Denial's slot.
5. Charge the phone to 60 % or more.

The computer needs `fastboot`, from Android's platform tools. For splitting the
storage and for the script it has to run Linux.

**To enter the bootloader,** hold Power and Volume Down until "Fastboot Mode"
appears. This can take half a minute. Then connect the phone to the computer.

## 1. Denial only, by hand

All commands are typed in a terminal on the computer.

**Download** these and put the six images into one folder:

| File | Take from it |
| --- | --- |
| [komodo-boot-14.zip](https://github.com/PunkUnity/denial-pixel-9-pro-xl/releases/download/komodo-boot-14/komodo-boot-14.zip) | `boot.img` |
| [denial-mobile-2026.12.20.zip](https://packages.denialwm.org/images/denial-mobile-2026.12.20.zip) (2.4 GB) | `init_boot.img`, `userdata.img` |
| [komodo-install-2026122600.zip](https://releases.grapheneos.org/komodo-install-2026122600.zip) | `dtbo.img`, `vendor_boot.img`, `vendor_kernel_boot.img` |

**Check the phone.** Enter the bootloader. These have to answer `komodo`, `yes`, `a`,
`MP1.0` or `PVT1.0`, and `ripcurrentpro-17.0-16433847`. If one does not, stop here:

```sh
fastboot getvar product
fastboot getvar unlocked
fastboot getvar current-slot
fastboot getvar hw-revision
fastboot getvar version-bootloader
```

**Write Denial's startup files** to slot B, from the folder with the images. Go on
only if every line ends with `OKAY`:

```sh
fastboot flash dtbo_b dtbo.img
fastboot flash vendor_boot_b vendor_boot.img
fastboot flash vendor_kernel_boot_b vendor_kernel_boot.img
fastboot flash boot_b boot.img
fastboot flash init_boot_b init_boot.img
fastboot set_active b
fastboot reboot
```

Leave the cable in. After up to a minute the phone shows the install screen: "Denial
OS" and "Waiting for fastboot".

**Write Denial.** This erases Android's data:

```sh
fastboot flash userdata userdata.img
fastboot reboot
```

Go on with [First start](#first-start).

## 2. Denial beside Android, by hand

Android keeps 60 GB and Denial gets the rest.

> [!WARNING]
> This writes the partition table. With a wrong one the phone starts nothing but its
> bootloader until GrapheneOS is installed again. These commands were tested in an
> emulator, the script's split on a real phone. If any command prints an error, or a
> result differs from what is written here, stop.

**Get to the install screen.** Do section 1 up to "Leave the cable in", and do not
write Denial yet.

**Open SSH.** The install screen has a root shell on the USB cable. Open it with
`sudo screen /dev/ttyACM0`, press Enter, and type this with your own public key, from
`~/.ssh/id_ed25519.pub`, between the quotes:

```sh
mkdir -p /root/.ssh
echo 'YOUR PUBLIC KEY' > /root/.ssh/authorized_keys
chmod 700 /root/.ssh; chmod 600 /root/.ssh/authorized_keys
```

Leave `screen` with Ctrl+A, then K, then Y. Everything from here on is typed on the
computer, in `bash`, in one terminal and in a new, empty folder.

**Connect to it.** The computer has to give itself an address on the cable. Leave out
the line with `nmcli` if the computer does not have NetworkManager:

```sh
CARD=$(ip -o link | sed -n '/02:69:71:ad:8b:01/s/^[0-9]*: \([^:]*\):.*/\1/p')
sudo nmcli device set $CARD managed no
sudo ip address add 10.77.71.1/30 dev $CARD
sudo ip link set $CARD up
```

```sh
SSH="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
phone() { $SSH -n root@10.77.71.2 "$@"; }
send() { $SSH root@10.77.71.2 "$@"; }
phone 'grep -lx PARTNAME=userdata /sys/class/block/sd*/uevent; cat /sys/block/sda/queue/logical_block_size'
```

The last one has to print `/sys/class/block/sda34/uevent` and `4096`.

**Save what only your phone has.** Keep these files, and keep them private:

```sh
for name in efs efs_backup modem_userdata persist devinfo mfg_data; do
  phone "for b in /sys/class/block/sd*; do grep -qx PARTNAME=$name \$b/uevent && cat /dev/\${b##*/}; done" > $name.img
done
ls -l *.img
```

None of the six may be empty.

**Copy the partition table** into an empty image of the same size. It takes no real
room:

```sh
BLOCKS=$(( $(phone cat /sys/block/sda/size) / 8 ))
phone "dd if=/dev/sda bs=4096 count=6" > old-head.bin
phone "dd if=/dev/sda bs=4096 skip=$((BLOCKS - 5)) count=5" > old-tail.bin
truncate -s $((BLOCKS * 4096)) disk.img
dd if=old-head.bin of=disk.img conv=notrunc
dd if=old-tail.bin of=disk.img bs=4096 seek=$((BLOCKS - 5)) conv=notrunc
```

**Change the copy.** 15728640 blocks are 60 GB for Android:

```sh
LOOP=$(sudo losetup -b 4096 -f --show disk.img)
sudo sfdisk --dump $LOOP > old.txt
sed -e 's/^table-length:.*/table-length: 35/' -e '/name="userdata"/s/size= *[0-9]*/size=15728640/' old.txt > new.txt
echo 'name="denial"' >> new.txt
sudo sfdisk -q --no-reread --no-tell-kernel $LOOP < new.txt
sudo sfdisk --verify $LOOP
sudo sfdisk -l -o Device,Start,Size,Name $LOOP | tail -n 3
sudo losetup -d $LOOP
```

It has to say "No errors detected", and end with these three. If `denial` is missing,
stop:

```
/dev/loop0p33   367078  7.9G super
/dev/loop0p34  2449894   60G userdata
/dev/loop0p35 18178560  169G denial
```

**Write it to the phone.** Do not unplug or restart it until the check below is done:

```sh
dd if=disk.img of=new-head.bin bs=4096 skip=1 count=5
dd if=disk.img of=new-tail.bin bs=4096 skip=$((BLOCKS - 5)) count=5
send "dd of=/dev/sda bs=4096 seek=$((BLOCKS - 5)) conv=notrunc,fsync" < new-tail.bin
send "dd of=/dev/sda bs=4096 seek=1 conv=notrunc,fsync" < new-head.bin
phone "sync; blockdev --flushbufs /dev/sda; dd if=/dev/sda bs=4096 skip=1 count=5" | cmp - new-head.bin && echo HEAD GOOD
phone "dd if=/dev/sda bs=4096 skip=$((BLOCKS - 5)) count=5" | cmp - new-tail.bin && echo TAIL GOOD
```

Both have to say `GOOD`. If not, leave the phone on and put the old table back:

```sh
send "dd of=/dev/sda bs=4096 conv=notrunc,fsync" < old-head.bin
send "dd of=/dev/sda bs=4096 seek=$((BLOCKS - 5)) conv=notrunc,fsync" < old-tail.bin
```

**Start Android in its smaller storage.** Enter the bootloader. The first command has
to print a size, not an error:

```sh
fastboot getvar partition-size:denial
fastboot erase userdata
fastboot erase metadata
fastboot set_active a
fastboot reboot
```

Go through Android's setup, choose *Continue without locking*, and turn off *System
Updater* again.

**Write Denial.** Enter the bootloader and start the install screen again:

```sh
fastboot set_active b
fastboot reboot
```

When it says "Waiting for fastboot", go back to the folder with the images and write
Denial to its own partition. Android's storage is not touched:

```sh
fastboot flash denial userdata.img
fastboot reboot
```

Go on with [First start](#first-start).

## 3. Denial only, with the script

On a computer with Linux, `fastboot`, `python3`, `curl`, `unzip`, `ssh` and 15 GB of
free space. The script is in the folder [scripts](scripts), and the download has the
kernel with it. `./go get` fetches the rest:

```sh
curl -fLO https://github.com/PunkUnity/denial-pixel-9-pro-xl/releases/download/komodo-boot-14/komodo-scripts-14.zip
unzip komodo-scripts-14.zip
cd denial-komodo
./go get
```

Before a step changes the phone, it asks for a word in capital letters. Anything else
stops it.

1. Enter the bootloader and run these, one after the other. The second asks for
   `SIDE-B`, the third for `START-B`:

   ```sh
   ./go check
   ./go write
   ./go start
   ```

2. When the phone says "Waiting for fastboot", save what only your phone has. The copy
   is in `~/komodo-backup`. Keep it private:

   ```sh
   ./go backup
   ```

3. Write Denial. This erases Android's data and asks for `ERASE-DATA`:

   ```sh
   ./go system
   ```

4. Enter the bootloader and start Denial with `./go start`.

Go on with [First start](#first-start).

## 4. Denial beside Android, with the script

Android keeps 60 GB and Denial gets the rest.

1. Do section 3 up to and with `./go backup`.
2. Split the storage. It shows the old and the new sizes and asks for `write`. For
   another size, add the GB for Android, as in `./go split 100`:

   ```sh
   ./go split
   ```

3. Enter the bootloader and start Android in its smaller storage. It asks for
   `ERASE-ANDROID`:

   ```sh
   ./go room
   ```

   Go through Android's setup, choose *Continue without locking*, and turn off *System
   Updater* again.
4. Enter the bootloader and run `./go start`. When the phone says "Waiting for
   fastboot", write Denial. It asks for `DENIAL`, and does not touch Android:

   ```sh
   ./go system
   ```

5. Enter the bootloader and start Denial with `./go start`.

**The split went wrong?** Leave the phone on, in the install screen, and run
`./go unsplit`. It puts the old partition table back from the copy on the computer.

`./go` alone lists all steps. If one fails, `./go log` shows what the kernel says.

## First start

The phone starts in setup. Remember the account name and password you choose there.
Wi-Fi can be set up in Settings afterwards.
After a minute at the home screen, check in the terminal that the start was marked
successful:

```sh
sudo slot-success status
```

The bootloader tries slot B three times and then starts Android, which may erase
Denial. `fastboot set_active b` gives it three new tries.

## Sound and rotation

The speakers and the motion sensors hang off a processor of their own, which Denial
does not start until you switch it on. Do it once, in the terminal on the phone:

```sh
sudo mkdir -p /var/lib/komodo-sound
sudo touch /var/lib/komodo-sound/on
sudo systemctl reboot
```

Automatic rotation is off in Denial at first. The rotation button in the quick settings
turns it on. The sound plays through the makers' speaker protection, with your phone's own
calibration. To switch it all off again, remove the file `on` and restart.

## Cameras

The cameras need five files with Google's settings for them. They belong to Google,
so they are in no download: you make them once from your own phone. This takes a few
minutes and a computer with Linux, `python3`, `unzip` and `debugfs` (in `e2fsprogs`).
Nothing else needs these files.

**Let the computer into the phone.** Hold a volume key while the phone starts, until
the install screen appears. Then send it your SSH key:

```sh
fastboot flash ssh-key ~/.ssh/id_ed25519.pub
fastboot reboot
```

Leave the cable in and unlock the phone once it has started. In the commands below,
write the account name you chose on the phone in place of `NAME`.

**Get the tool and the phone's camera library,** 300 MB, in a new, empty folder:

```sh
base=https://raw.githubusercontent.com/omamobile/omamobile/f3aeb4b79a40a16c2b2f149f56b83c21af7ddb7c/tools
curl -fLO $base/extract-camera-data
curl -fLO $base/camera-requirements.txt
curl -fLO https://raw.githubusercontent.com/PunkUnity/phonewave/komodo/devices/komodo/boot/camera-data
python3 -m venv env
. env/bin/activate
pip install --require-hashes --only-binary :all: -r camera-requirements.txt
scp NAME@10.77.71.2:/run/stock-firmware/vendor/apex/com.google.pixel.camera.hal.apex .
```

**Make the files.** It has to end with "five files in camera-files":

```sh
bash camera-data extract-camera-data com.google.pixel.camera.hal.apex camera-files
```

**Put them on the phone** and restart it. This asks for the phone's password:

```sh
scp camera-files/*.bin NAME@10.77.71.2:/tmp/
ssh -t NAME@10.77.71.2 'sudo install -Dm644 -t /usr/lib/firmware/updates/google/zumapro-camera /tmp/komodo-*.bin && sudo systemctl reboot'
```

Then open the Camera app. Updates leave the files alone. Keep them to yourself.

The telephoto and the front camera cannot focus yet.

## Updating

- Denial: `sudo pacman -Syu`, once the phone is online. Run it twice the first time: the
  update adds a repository, and `pacman -S` refuses to work until its list is there.
- Kernel: hold a volume key while the phone starts, until the install screen
  appears. Then `fastboot flash boot boot.img` and `fastboot reboot`.

## Switching between Android and Denial

Enter the bootloader. For Android:

```sh
fastboot set_active a
fastboot reboot
```

For Denial:

```sh
fastboot set_active b
fastboot reboot
```

The phone keeps starting the one you chose. If Denial was installed alone, Android asks
for a factory reset, and that erases Denial.

## Removing Denial

Install GrapheneOS again with its web installer. It also joins a split storage again,
and erases both systems. **Never lock the bootloader before that is done.**

## Source

- Kernel: [linux-perpetua](https://github.com/PunkUnity/linux-perpetua/tree/komodo), branch `komodo`
- Device: [phonewave](https://github.com/PunkUnity/phonewave/tree/komodo/devices/komodo), branch `komodo`

The kernel is GPL-2.0, the scripts are [MIT](scripts/LICENSE).

## Credits

Most of this port is the work of others. Every commit in the two branches keeps the
name of its author.

**Kernel,** nearly all from
[linux-omamobile](https://github.com/omamobile/linux-omamobile):

- W4HO: most of the Tensor G4 support and its device tree bindings, from clocks, power
  and storage to the charger, the camera receiver and the modem's PCIe. Parts of it
  with Colin Lundholm, DarekM, den-kloot and voidetnox
- marksikorsky: this phone's device tree, its camera sensors, charging by temperature
  and port, and the finding that slower memory saves power with the screen off
- den-kloot: the processors' deep idle state and their energy values
- Brett-Michael Green: PCIe and USB of the Tensor G3 and G4, and Wi-Fi
- Derek Ross: Wi-Fi, USB-C, and the camera drivers that this phone's are built on
- Nate Crawford: the sensor driver's C-PHY support, which three of the cameras need
- Luisyr: the display panel, the Wi-Fi and Bluetooth chip, and the
  [first Linux on this phone](https://github.com/luisyr1/komodo-postmarketos)
- Lef, saiththerobo, Gr-linkk and Alejandro Garcia: fixes for Wi-Fi, Bluetooth, the
  clock and SPI

**Sound, sensors, touch:**

- [Denial](https://github.com/denialwm/linux-perpetua): the Pixel 6's sound processor
  drivers, which this phone's are built on, and the sensor service
- Lef: the SPI fix the speaker amplifiers need
- marksikorsky: the speaker amplifiers in the device tree
- W4HO: Trusty, which starts the sound processor
- coffeecode: the touchscreen driver, and Wi-Fi after sleep
- Aaexy: [two Wi-Fi power fixes](https://github.com/omamobile/linux-omamobile/pull/472)
- Google's published drivers: how the touch chip finds taps by itself

**Cameras,** in Denial's camera service:

- [coffeecode](https://github.com/denialwm/phonewave/pull/72): support for Google's camera
  receiver
- Doctor Logix: the camera service's fix for white edges
- marksikorsky: [lens shading](https://github.com/omamobile/omamobile/pull/1539), measured on
  a Pixel 9 Pro XL
- Magnus Eickhoff: [colours](https://github.com/omamobile/omamobile/pull/1336) of the Pixel
  9a's main camera, used for this one's
- Martin Farias: colours of the Zenfone 9's Sony camera, used for the three Sony ones
- [Omamobile](https://github.com/omamobile/omamobile): the tool that makes the camera files

**Modem,** on Denial's own driver and services:

- [coffeecode](https://github.com/denialwm/phonewave/pull/67): the start of the Pixel 7
  Pro's modem, which this phone's is built on
- [Magnus Eickhoff](https://github.com/omamobile/omamobile/pull/1184) and
  [marksikorsky](https://github.com/omamobile/omamobile/pull/1537): the same modem in
  Omamobile, on a Pixel 10a and on this phone

**Systems:**

- [Denial](https://github.com/denialwm): Denial Mobile, Perpetua and Phonewave
- [GrapheneOS](https://grapheneos.org): the Android beside it, and the startup files

By PunkUnity. Made with a lot of help from Claude.
