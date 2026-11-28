#!/bin/bash
# One-time hardware report for the original GPi Case. Installed manually on BOOT.
[[ ${1:-} == start && ! -e /boot/gpi-report.txt ]] || exit 0
(
  sleep 45
  tmp=$(mktemp /tmp/gpi-report.XXXXXX) || exit 1
  {
    echo '=== Board and kernel ==='
    tr -d '\0' </proc/device-tree/model; echo
    uname -r
    cat /proc/cmdline
    echo '=== Enumerated USB devices and interface drivers ==='
    for d in /sys/bus/usb/devices/*; do
      if [[ -f $d/idVendor ]]; then
        echo "${d##*/} $(cat "$d/idVendor"):$(cat "$d/idProduct") $(cat "$d/product" 2>/dev/null)"
      elif [[ -L $d/driver ]]; then
        echo "${d##*/} driver=$(basename "$(readlink "$d/driver")")"
      fi
    done
    echo '=== Linux input devices ==='
    cat /proc/bus/input/devices
    ls -l /dev/input/ || :
    echo '=== Driver availability and loaded modules ==='
    for mod in xpad joydev snd_bcm2835; do modinfo -F filename "$mod"; done
    lsmod
    echo '=== Sound cards, outputs and mixer state ==='
    cat /proc/asound/cards
    aplay -l
    for card in /proc/asound/card[0-9]*; do
      [[ -d $card ]] && amixer -c "${card##*card}" scontents
    done
    if command -v pactl >/dev/null; then timeout 4 pactl list short sinks; fi
    echo '=== USB, input, sound and voltage kernel messages ==='
    dmesg | grep -Ei 'usb|dwc|hid|xpad|input:|snd|audio|pwm|voltage' | tail -220
    echo '=== EmulationStation controller messages ==='
    grep -Ei 'joystick|gamepad|controller|input device|audio' /userdata/system/configs/emulationstation/es_log.txt | tail -65
  } >"$tmp" 2>&1
  was_ro=0
  if awk '$2=="/boot" && $4 ~ /(^|,)ro(,|$)/ {found=1} END{exit !found}' /proc/mounts; then
    was_ro=1
    mount -o remount,rw /boot || exit 1
  fi
  if cp "$tmp" /boot/gpi-report.tmp && mv /boot/gpi-report.tmp /boot/gpi-report.txt; then
    sync
    (( was_ro )) && mount -o remount,ro /boot
    /sbin/poweroff
  else
    (( was_ro )) && mount -o remount,ro /boot
  fi
) </dev/null >/dev/null 2>&1 &
exit 0
