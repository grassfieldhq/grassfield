#!/usr/bin/env bash
# The graphical test bench (stability audit of 2026-12-30, docs/testing/vm-bench.md): a QEMU virtual machine whose disk is an
# Omarchy machine of the stable channel with THIS tree's Grassfield packages installed, a first user who is logged in by greetd
# as Omarchy sets it up, and nothing of the host's: the real compositor, the real plugin, the real shell and the real login
# path, on a machine that can be crashed, filled and frozen at will. It needs no graphics card, no display and no KVM.
#
#   vm-bench.sh build [--photos placeholder] [--channel stable|rc]
#       the disk: one throwaway container (tests/integration/container.sh, archlinux:base pinned by digest) that turns itself
#       into an Omarchy machine (Omarchy's pacman.conf and mirror, its `omarchy` package and base package list), builds this
#       tree's HEAD with packaging/arch/PKGBUILD, installs the packages, and writes .dev/vm-bench/{root.ext4,vmlinuz-linux,
#       initramfs-linux.img}. About an hour and 35 GB of free disk. `--photos placeholder` draws the sixteen wallpaper
#       photographs instead of downloading them (a machine Wikimedia Commons refuses): a limit of the bench, never of a release.
#   vm-bench.sh up [--fresh]      boot it (KVM when /dev/kvm can be written, else emulation: slow, minutes to the desktop);
#                                 the disk is a qcow2 overlay, `--fresh` forgets the last run's changes
#   vm-bench.sh wait [SECONDS]    until the user's grassfield-shell.service is active (default 600)
#   vm-bench.sh shot NAME         a capture of the screen: .dev/vm-bench/shots/NAME.png
#   vm-bench.sh key QCODE[+QCODE]...   keys, QEMU's names: `key meta_l+ret`, `key f4`, `key esc`
#   vm-bench.sh type TEXT         US layout
#   vm-bench.sh click X Y [left|right]   at a pixel of the 1366 x 768 screen
#   vm-bench.sh ssh COMMAND       as root in the machine
#   vm-bench.sh session COMMAND   as the user, with the graphical session's environment (hyprctl, systemctl --user, busctl --user)
#   vm-bench.sh down
#   vm-bench.sh --selftest        the pure parts, no container and no machine (run by tests/shell/gates.sh)
#
# What the bench is not: real hardware. Mesa's software renderer draws everything (llvmpipe: Grassfield lowers its own effects
# on it), there is no battery, lid, second display or sound card, the kernel is Arch's `linux`, and Omarchy's installer did
# not run (the image applies the parts the session needs: `omarchy-system-login`, `omarchy-apply-lock`, the default
# configuration). The packages of the [grassfield] repository (grassfield-keyring, grassfield-sanaga, grassfield-notes) are
# assumed, not installed. Timings measured in it say nothing about gates P1 to P5.
# The machine's passwords (root: root, gf: gf) and its open sshd are reachable from this host's loopback only (port 2222).
set -uo pipefail

IMAGE=archlinux:base@sha256:52dfbd5afb23a220d5ee92dafcb4c788d96c026ed04179890c23adef4c897fa0
FPR=40DFB630FF42BCFFB047046CF0134EE680CAC571
VM_USER=gf
SSH_PORT=${GF_BENCH_SSH_PORT:-2222}
SCREEN_W=1366
SCREEN_H=768
# Of Omarchy's base package list, what the bench leaves out: the largest applications nothing here opens, and one font whose
# package conflicts with its own variant on the channel.
LEFT_OUT=(libreoffice-fresh google-chrome obsidian omarchy-local-ai maplemono-nf-cn-basic)
# Of the build tools of `scripts/gates/ci.sh deps`: Omarchy ships its own builds of these (they `provide` the plain names).
OMARCHY_HAS=(quickshell gitleaks ttf-jetbrains-mono-nerd noto-fonts-cjk)
# Grassfield's dependencies that only the [grassfield] repository serves (packaging/arch/PKGBUILD, package_grassfield-desktop).
ASSUMED=(grassfield-keyring grassfield-sanaga grassfield-notes)

root=$(cd "$(dirname "$0")/../.." && pwd)
dir=$root/.dev/vm-bench
die() { echo "vm-bench: $*" >&2; exit 2; }

# --- the pure parts (tested by --selftest) -----------------------------------------------------------------------------------

# pacman.conf and mirrorlist of an Omarchy machine of a channel: the same lines as scripts/gates/rc-toolkit.sh.
bench_pacman_conf() { # <channel>
  cat <<EOF
[options]
HoldPkg = pacman glibc
Architecture = auto
CheckSpace
ParallelDownloads = 8
DisableSandbox
SigLevel = Required DatabaseOptional
LocalFileSigLevel = Optional
[omarchy]
Server = https://pkgs.omarchy.org/$1/\$arch
[core]
Include = /etc/pacman.d/mirrorlist
[extra]
Include = /etc/pacman.d/mirrorlist
EOF
}
bench_mirrorlist() { printf 'Server = https://%s-mirror.omarchy.org/$repo/os/$arch\n' "$1"; }

# A list of package names without the ones named after it: `bench_without "a b c" b` prints a and c, one a line.
bench_without() { # <names, one a line> <name>...
  local names=$1 n s skip out=()
  shift
  while IFS= read -r n; do
    [[ -n $n && $n != \#* ]] || continue
    skip=0
    for s in "$@"; do [[ $n == "$s" ]] && skip=1; done
    ((skip)) || out+=("$n")
  done <<<"$names"
  printf '%s\n' "${out[@]}"
}

# QEMU's accelerator and CPU. Without KVM the CPU model matters: Mesa's llvmpipe compiles for the CPU it sees, and QEMU's
# emulation of the AVX2 gather instructions faults in that code (every Hyprland died at its first frame with `-cpu Haswell`,
# audit of 2026-12-30); `-cpu max` panics the guest's kernel. Ivy Bridge has AVX and no AVX2.
bench_accel() { # <kvm usable: 0|1>
  if [[ $1 == 1 ]]; then echo "-accel kvm -cpu host"; else echo "-accel tcg,thread=multi,tb-size=1024 -cpu IvyBridge"; fi
}

selftest() {
  local fails=0 got
  expect() { # <label> <got> <wanted>
    if [[ $2 == "$3" ]]; then echo "ok: $1"; else echo "FAIL: $1: got '$2', wanted '$3'"; fails=$((fails + 1)); fi
  }
  expect "pacman.conf: [omarchy] comes first, from the channel" "$(bench_pacman_conf rc | grep -A1 '^\[omarchy\]' | tail -n 1)" 'Server = https://pkgs.omarchy.org/rc/$arch'
  expect "pacman.conf: [omarchy] before [core]" "$(bench_pacman_conf stable | grep -n '^\[' | tr '\n' ' ')" '1:[options] 9:[omarchy] 11:[core] 13:[extra] '
  expect "mirrorlist: the channel's mirror" "$(bench_mirrorlist stable)" 'Server = https://stable-mirror.omarchy.org/$repo/os/$arch'
  got=$(bench_without $'a\n# c\nb\n\nc' b | tr '\n' ' ')
  expect "without: names left out, comments and empty lines dropped" "$got" "a c "
  expect "accel: KVM when it can be used" "$(bench_accel 1)" "-accel kvm -cpu host"
  expect "accel: emulation never offers AVX2" "$(bench_accel 0 | grep -c 'IvyBridge')" 1
  if ((fails > 0)); then
    echo "vm-bench selftest: $fails failed"
    return 1
  fi
  echo "vm-bench selftest: all passed"
}

# --- inside the container: the Omarchy machine, the packages, the disk -------------------------------------------------------

inside() { # <channel> <photos: download|placeholder>
  local channel=$1 photos=$2 log=/out/build.log k
  [[ -f /.dockerenv && $(id -u) == 0 && -f /gate/vm-bench.sh && -d /out && -d /src ]] ||
    { echo "refused: runs only as root inside the bench's throwaway container (/gate, /out, /src)"; exit 2; }
  : >$log
  quiet() { "$@" >>"$log" 2>&1; }
  fail() { echo "vm-bench: build failed: $1 (see .dev/vm-bench/build.log)"; tail -n 25 "$log"; exit 1; }
  trap 'chown -R "$(stat -c %u:%g /out)" /out 2>/dev/null' EXIT

  echo "vm-bench: an Omarchy machine of the $channel channel"
  bench_pacman_conf "$channel" >/etc/pacman.conf
  bench_mirrorlist "$channel" >/etc/pacman.d/mirrorlist
  quiet pacman-key --init && quiet pacman-key --populate archlinux || fail "pacman-key"
  curl -fsS "https://keys.openpgp.org/vks/v1/by-fingerprint/$FPR" -o /tmp/omarchy.asc && quiet pacman-key --add /tmp/omarchy.asc &&
    quiet pacman-key --lsign-key "$FPR" || fail "Omarchy's public key from keys.openpgp.org"
  quiet pacman -Syuu --noconfirm omarchy-keyring git python || fail "pacman -Syuu on the $channel channel"
  # Arch's current keyring: a package of the channel can be signed with a key newer than the channel's own keyring (the stable channel of
  # 2027-01-01). A machine asks Arch for that key with gpg, which a proxy stops; the keyring package is signed, and checked, like any other.
  printf '[options]\nArchitecture = auto\nDisableSandbox\nSigLevel = Required DatabaseOptional\n[core]\nServer = https://geo.mirror.pkgbuild.com/$repo/os/$arch\n' >/tmp/arch.conf
  mkdir -p /tmp/arch-db /tmp/arch-pkg
  quiet pacman --config /tmp/arch.conf --dbpath /tmp/arch-db --cachedir /tmp/arch-pkg -Sywdd --noconfirm archlinux-keyring &&
    quiet pacman -U --noconfirm /tmp/arch-pkg/archlinux-keyring-*.pkg.tar.zst || fail "Arch's current keyring"
  # Before the kernel is installed: a boot image with the virtio drivers of the machine and no autodetection (the container
  # is not the machine); a locale, a clock and a console, so that systemd asks nothing at the first boot.
  printf 'MODULES=(virtio_blk virtio_pci virtio_gpu virtio_net virtio_input ext4)\nBINARIES=()\nFILES=()\nHOOKS=(base systemd modconf kms keyboard block filesystems fsck)\nCOMPRESSION="zstd"\n' >/etc/mkinitcpio.conf
  sed -i 's/^#en_US.UTF-8/en_US.UTF-8/; s/^#fr_FR.UTF-8/fr_FR.UTF-8/' /etc/locale.gen && quiet locale-gen
  echo 'LANG=en_US.UTF-8' >/etc/locale.conf
  ln -sf /usr/share/zoneinfo/UTC /etc/localtime
  echo 'KEYMAP=us' >/etc/vconsole.conf
  quiet pacman -S --noconfirm --needed base linux mkinitcpio mesa vulkan-swrast openssh sudo omarchy || fail "the base system and the omarchy package"

  echo "vm-bench: the build tools, and Omarchy's base package list"
  local deps=() base=()
  mapfile -t deps < <(bench_without "$(bash /src/scripts/gates/ci.sh deps)" "${OMARCHY_HAS[@]}")
  ((${#deps[@]} > 20)) || fail "no build dependency read from scripts/gates/ci.sh deps"
  # gdb for the core dumps, the rest to drive and watch a session from outside.
  quiet pacman -S --noconfirm --needed "${deps[@]}" gdb strace wtype socat || fail "pacman -S of the build tools"
  mapfile -t base < <(bench_without "$(cat /usr/share/omarchy/install/omarchy-base.packages /usr/share/omarchy/install/omarchy-x86_64-only.packages 2>/dev/null)" "${LEFT_OUT[@]}")
  ((${#base[@]} > 50)) || fail "Omarchy's base package list was not found in /usr/share/omarchy/install"
  quiet pacman -S --noconfirm --needed "${base[@]}" || fail "pacman -S of Omarchy's base package list"
  pacman -Q omarchy hyprland quickshell qt6-base uwsm greetd linux mesa >/out/versions.txt 2>>"$log" || fail "a package of the machine is missing"
  sed 's/^/  /' /out/versions.txt

  echo "vm-bench: Grassfield's packages, built from HEAD as an unprivileged user"
  useradd -m builder || fail "useradd"
  mkdir -p /pkgs && chown builder /pkgs
  # shellcheck disable=SC2016 # expanded by the builder's shell
  runuser -u builder -- env HOME=/home/builder PATH=/usr/bin PHOTOS="$photos" bash -c '
    set -euo pipefail
    cd ~ && git clone -q /src grassfield && cd grassfield/packaging/arch
    export PKGDEST=/pkgs BUILDDIR=$HOME/build SRCDEST=$HOME/sources PKGEXT=.pkg.tar.zst COMPRESSZST="zstd -c -T0 -3 -"
    mkdir -p "$BUILDDIR" "$SRCDEST"
    flags=()
    if [[ $PHOTOS == placeholder ]]; then
      source ./wallpaper-pins.sh
      n=0
      for id in "${GF_PHOTO_IDS[@]}"; do
        h=$(((n * 23 + 70) % 360)) n=$((n + 1))
        magick -size 3840x2160 gradient:"hsl($h,45%,30%)-hsl($(((h + 40) % 360)),55%,70%)" -gravity SouthEast -pointsize 60 -fill white \
          -annotate +80+80 "placeholder: $id" -quality 88 "$SRCDEST/photo-$id.jpg"
      done
      flags=(--skipchecksums)
    fi
    makepkg -f --nocheck --nodeps --noconfirm "${flags[@]}"' >>"$log" 2>&1 || fail "makepkg"
  rm -f /pkgs/grassfield-unhold-*
  local assumed=() a
  for a in "${ASSUMED[@]}"; do assumed+=(--assume-installed "$a"); done
  quiet pacman -U --noconfirm "${assumed[@]}" /pkgs/*.pkg.tar.zst || fail "pacman -U of Grassfield's packages"
  pacman -Q grassfield-desktop grassfield-compositor >>/out/versions.txt
  rm -rf /home/builder/build /home/builder/sources /home/builder/grassfield /pkgs
  quiet pacman -Scc --noconfirm

  echo "vm-bench: the first user, the login screen and the lock, as Omarchy sets them up"
  useradd -m -G wheel,video,input -s /bin/bash "$VM_USER" && echo "$VM_USER:$VM_USER" | chpasswd && echo 'root:root' | chpasswd || fail "the user"
  echo '%wheel ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/10-vm-bench && chmod 440 /etc/sudoers.d/10-vm-bench
  sed -i 's/^#PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config
  quiet systemd-machine-id-setup
  quiet systemctl mask systemd-firstboot.service systemd-homed-firstboot.service NetworkManager-wait-online.service
  # An emulated processor (no KVM) needs seconds for a frame: Qt's limit, and the one Grassfield sets, would have every window redraw for
  # ever (docs/specs/compositor.md, "A slow frame must not feed itself"). Written at the first boot, and only there.
  printf '%s\n' '[Unit]' 'Description=A longer frame limit for an emulated processor' 'ConditionVirtualization=qemu' 'Before=greetd.service' \
    '[Service]' 'Type=oneshot' "ExecStart=/bin/sh -c 'grep -q FRAME_CALLBACK /etc/environment || echo QT_WAYLAND_FRAME_CALLBACK_TIMEOUT=60000 >>/etc/environment'" \
    '[Install]' 'WantedBy=multi-user.target' >/etc/systemd/system/vm-bench-frames.service
  quiet systemctl enable vm-bench-frames.service sshd.service systemd-resolved.service NetworkManager.service power-profiles-daemon.service systemd-oomd.service \
    greetd.service getty@tty2.service || fail "systemctl enable"
  PATH=/usr/share/omarchy/bin:$PATH quiet omarchy-system-login "$VM_USER" --autologin || fail "omarchy-system-login"
  PATH=/usr/share/omarchy/bin:$PATH quiet omarchy-apply-lock || fail "omarchy-apply-lock"
  # shellcheck disable=SC2016 # expanded by the user's shell
  runuser -u "$VM_USER" -- env HOME="/home/$VM_USER" PATH=/usr/share/omarchy/bin:/usr/bin OMARCHY_PATH=/usr/share/omarchy OMARCHY_THEME_HEADLESS=1 bash -c '
    mkdir -p ~/.config && cp -Rn /usr/share/omarchy/config/. ~/.config/
    omarchy-theme-set "$(omarchy-theme-default)" || echo "vm-bench: the default theme was not set ($?)"
    grassfield-login set grassfield' >>"$log" 2>&1 || fail "the user's first configuration"

  echo "vm-bench: the kernel, its boot image and the disk"
  k=$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | head -n 1)
  [[ -n $k ]] || fail "no kernel in /usr/lib/modules"
  cp "/usr/lib/modules/$k/vmlinuz" /out/vmlinuz-linux || fail "the kernel"
  quiet mkinitcpio -k "$k" -g /out/initramfs-linux.img || fail "mkinitcpio"
  # One file system only: /proc, /sys, /dev and the mounts of this container stay out. The files the container engine binds
  # into /etc are written for the machine, and the certificate bundle is the system's own again (a proxy's may be mounted on it).
  # tar's status 1 is a warning (a mount point "changed as we read it", a socket left out); 2 is a failure.
  local copied=()
  mkdir /stage || fail "mkdir"
  tar --one-file-system --xattrs --xattrs-include='*' --acls -C / --exclude=./stage -cf - . 2>>"$log" |
    tar --xattrs --xattrs-include='*' --acls -C /stage -xf - 2>>"$log"
  copied=("${PIPESTATUS[@]}")
  ((copied[0] <= 1 && copied[1] == 0)) || fail "the copy of the root file system (tar: ${copied[*]})"
  rm -f /stage/.dockerenv /stage/etc/ssl/certs/ca-certificates.crt
  ln -s ../../ca-certificates/extracted/tls-ca-bundle.pem /stage/etc/ssl/certs/ca-certificates.crt
  echo vm-bench >/stage/etc/hostname
  printf '127.0.0.1 localhost vm-bench\n::1 localhost\n' >/stage/etc/hosts
  ln -sf ../run/systemd/resolve/stub-resolv.conf /stage/etc/resolv.conf
  rm -f /out/root.ext4
  quiet mkfs.ext4 -q -d /stage -L gfroot /out/root.ext4 "${GF_BENCH_DISK:-24G}" || fail "mkfs.ext4"
  echo "vm-bench: built: $(du -h --apparent-size /out/root.ext4 | cut -f1) disk ($(du -h /out/root.ext4 | cut -f1) used)"
}

# --- outside: the container, QEMU, the screen, the keyboard ------------------------------------------------------------------

build() {
  local channel=stable photos=download
  while (($# > 0)); do
    case $1 in
      --channel) [[ ${2:-} == stable || ${2:-} == rc ]] || die "--channel stable|rc"; channel=$2; shift 2 ;;
      --photos) [[ ${2:-} == placeholder || ${2:-} == download ]] || die "--photos placeholder|download"; photos=$2; shift 2 ;;
      *) die "build [--photos placeholder] [--channel stable|rc]" ;;
    esac
  done
  # shellcheck source=tests/integration/container.sh
  . "$root/tests/integration/container.sh" || die "the container wrapper is missing"
  gf_have_docker || die "INCONCLUSIVE: no container engine answers (the disk is built in one throwaway container)"
  [[ -z $(git -C "$root" status --porcelain 2>/dev/null) ]] || echo "vm-bench: note: the packages are built from HEAD; uncommitted changes are not in them"
  mkdir -p "$dir"
  gf_container_init "$root" || exit 2
  gf_standard auto || exit 2
  gf_mount "$0" /gate/vm-bench.sh ro || exit 2
  gf_mount "$dir" /out rw || exit 2
  gf_container_run "$IMAGE" bash /gate/vm-bench.sh --inside "$channel" "$photos"
}

QMP_PY='
import json, socket, sys, time
sock, cmd, args = sys.argv[1], sys.argv[2], sys.argv[3:]
s = socket.socket(socket.AF_UNIX); s.settimeout(120); s.connect(sock)
f = s.makefile("rw"); f.readline()
def call(name, **a):
    msg = {"execute": name}
    if a: msg["arguments"] = a
    f.write(json.dumps(msg) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "error" in r: sys.exit("qmp: " + json.dumps(r["error"]))
        if "return" in r: return r
call("qmp_capabilities")
PLAIN = {" ": "spc", "\n": "ret", "-": "minus", "=": "equal", ".": "dot", ",": "comma", "/": "slash", ";": "semicolon",
         "\x27": "apostrophe", "[": "bracket_left", "]": "bracket_right", "\\": "backslash", "`": "grave_accent"}
SHIFT = {"_": "minus", "+": "equal", ":": "semicolon", "?": "slash", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6",
         "&": "7", "*": "8", "(": "9", ")": "0", "\x22": "apostrophe", "<": "comma", ">": "dot", "|": "backslash", "~": "grave_accent",
         "{": "bracket_left", "}": "bracket_right"}
def keys(codes):
    for down in (True, False):
        order = codes if down else list(reversed(codes))
        call("input-send-event", events=[{"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": c}}} for c in order])
        time.sleep(0.08)
if cmd == "shot":
    call("screendump", filename=args[0], format="png")
elif cmd == "key":
    for a in args: keys(a.split("+"))
elif cmd == "type":
    for ch in " ".join(args):
        if ch in PLAIN: keys([PLAIN[ch]])
        elif ch in SHIFT: keys(["shift", SHIFT[ch]])
        elif ch.isupper(): keys(["shift", ch.lower()])
        else: keys([ch])
elif cmd == "click":
    x, y, w, h = (int(v) for v in args[:4])
    call("input-send-event", events=[{"type": "abs", "data": {"axis": "x", "value": x * 32767 // w}}, {"type": "abs", "data": {"axis": "y", "value": y * 32767 // h}}])
    time.sleep(0.3)
    for down in (True, False):
        call("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": args[4]}}]); time.sleep(0.08)
elif cmd == "quit":
    call("system_powerdown")
else:
    sys.exit("unknown qmp command " + cmd)
'
qmp() { python3 -I -c "$QMP_PY" "$dir/qmp.sock" "$@"; }
running() { [[ -S $dir/qmp.sock && -f $dir/qemu.pid ]] && kill -0 "$(cat "$dir/qemu.pid")" 2>/dev/null; }
need_running() { running || die "the machine is not running (vm-bench.sh up)"; }
vm_ssh() { # <user> <command>
  command -v sshpass >/dev/null || die "sshpass is not installed"
  sshpass -p "$1" ssh -p "$SSH_PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=20 "$1@127.0.0.1" "$2"
}
# The session's environment, for a command that talks to the compositor or to the user's services.
SESSION_ENV='export XDG_RUNTIME_DIR=/run/user/$(id -u) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus; export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -n 1) WAYLAND_DISPLAY=$(ls "$XDG_RUNTIME_DIR" | grep -m1 "^wayland-[0-9]*$"); '

up() {
  local kvm=0 accel
  [[ -f $dir/root.ext4 && -f $dir/vmlinuz-linux && -f $dir/initramfs-linux.img ]] || die "no disk in $dir (vm-bench.sh build)"
  command -v qemu-system-x86_64 >/dev/null || die "qemu-system-x86_64 is not installed"
  running && die "the machine is already running (vm-bench.sh down)"
  if [[ ${1:-} == --fresh || ! -f $dir/run.qcow2 ]]; then
    rm -f "$dir/run.qcow2"
    qemu-img create -q -f qcow2 -b "$dir/root.ext4" -F raw "$dir/run.qcow2" || die "qemu-img"
  fi
  [[ -w /dev/kvm ]] && kvm=1
  accel=$(bench_accel "$kvm")
  rm -f "$dir/qmp.sock"
  mkdir -p "$dir/shots"
  # No host device, no shared folder: user networking with one forwarded port on the loopback, for SSH.
  # shellcheck disable=SC2086 # the accelerator's words
  qemu-system-x86_64 $accel -smp "${GF_BENCH_CPUS:-4}" -m "${GF_BENCH_MEMORY:-8192}" \
    -kernel "$dir/vmlinuz-linux" -initrd "$dir/initramfs-linux.img" -append "root=/dev/vda rw console=ttyS0 loglevel=4 quiet" \
    -drive file="$dir/run.qcow2",if=virtio,format=qcow2,cache=unsafe \
    -vga none -device virtio-gpu-pci,xres=$SCREEN_W,yres=$SCREEN_H -device virtio-keyboard-pci -device virtio-tablet-pci \
    -netdev user,id=n0,hostfwd=tcp:127.0.0.1:"$SSH_PORT"-:22 -device virtio-net-pci,netdev=n0 \
    -display none -serial "file:$dir/serial.log" -qmp "unix:$dir/qmp.sock,server=on,wait=off" -monitor none \
    -pidfile "$dir/qemu.pid" -daemonize 2>"$dir/qemu.log" || { cat "$dir/qemu.log" >&2; die "qemu did not start"; }
  echo "vm-bench: started ($([[ $kvm == 1 ]] && echo KVM || echo "emulation, no KVM: expect minutes to the desktop")); the console is $dir/serial.log"
}

wait_session() {
  local left=${1:-600}
  need_running
  while ((left > 0)); do
    if [[ $(vm_ssh "$VM_USER" "${SESSION_ENV}systemctl --user is-active grassfield-shell.service" 2>/dev/null) == active ]]; then
      echo "vm-bench: the session is up"
      return 0
    fi
    sleep 10
    left=$((left - 10))
  done
  echo "vm-bench: the session did not come up; the screen: vm-bench.sh shot NAME, the journal: vm-bench.sh ssh 'journalctl -b'"
  return 1
}

down() {
  running || { echo "vm-bench: not running"; return 0; }
  qmp quit >/dev/null 2>&1
  local pid left=30
  pid=$(cat "$dir/qemu.pid")
  while ((left-- > 0)) && kill -0 "$pid" 2>/dev/null; do sleep 1; done
  kill "$pid" 2>/dev/null
  rm -f "$dir/qmp.sock" "$dir/qemu.pid"
  echo "vm-bench: stopped"
}

cmd=${1:-}
shift || true
case $cmd in
  --selftest) selftest ;;
  --inside) inside "${1:?channel}" "${2:?photos}" ;;
  build) build "$@" ;;
  up) up "$@" ;;
  wait) wait_session "$@" ;;
  down) down ;;
  shot) need_running; [[ ${1:-} =~ ^[A-Za-z0-9._-]+$ ]] || die "shot NAME"; mkdir -p "$dir/shots"; qmp shot "$dir/shots/$1.png" && echo "$dir/shots/$1.png" ;;
  key) need_running; (($# > 0)) || die "key QCODE[+QCODE]..."; qmp key "$@" ;;
  type) need_running; (($# > 0)) || die "type TEXT"; qmp type "$@" ;;
  click) need_running; [[ ${1:-} =~ ^[0-9]+$ && ${2:-} =~ ^[0-9]+$ ]] || die "click X Y [left|right]"; qmp click "$1" "$2" "$SCREEN_W" "$SCREEN_H" "${3:-left}" ;;
  ssh) need_running; (($# > 0)) || die "ssh COMMAND"; vm_ssh root "$*" ;;
  session) need_running; (($# > 0)) || die "session COMMAND"; vm_ssh "$VM_USER" "$SESSION_ENV$*" ;;
  *) sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
