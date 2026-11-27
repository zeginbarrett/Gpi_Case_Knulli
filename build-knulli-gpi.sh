#!/usr/bin/env bash
# Experimental KNULLI target for the original Retroflag GPi Case + Pi Zero/Zero W.
set -euo pipefail
revision=57afa662009641d181f57241bcc480119b131530
work="$HOME/knulli-gpi-build"
src="$work/source"
mkdir -p "$work"
exec > >(tee -a "$work/build.log") 2>&1
date -Is
for cmd in docker git make python3; do
    command -v "$cmd" >/dev/null || { echo "Missing WSL command: $cmd"; exit 1; }
done
docker info >/dev/null || { echo "Start Docker Desktop and enable WSL integration for this Ubuntu distro."; exit 1; }
if [[ ! -d "$src/.git" ]]; then
    mkdir -p "$src"
    git -C "$src" init
    git -C "$src" remote add origin https://github.com/knulli-cfw/knulli-linux.git
fi
cd "$src"
if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
    git fetch --depth 1 origin "$revision"
    git checkout --detach "$revision"
fi
[[ $(git rev-parse HEAD) == "$revision" ]] || { echo "Unexpected checkout at $src"; exit 1; }
git submodule update --init --depth 1 --jobs 2
# This revision uses the SDL dependencies in KNULLI's VaixTerm recipe.
sed -i 's/^VAIXTERM_VERSION = main$/VAIXTERM_VERSION = 013e685b775ec4aa5a69a1b35c8fe64b6b4c13bd/' package/utils/vaixterm/vaixterm.mk
cp batocera/package/batocera/core/batocera-configgen/configs/configgen-defaults-bcm2835.yml package/system/knulli-configgen/configs/
python3 - <<'PY'
from pathlib import Path
up = Path("batocera/board/batocera/broadcom/bcm2835")
case = Path("batocera/package/batocera/cases/gpicase")
out = Path("board/broadcom/gpi-zero")
(out/"boot").mkdir(parents=True, exist_ok=True)
# The upstream release report validates emulator defaults for every handheld.
# Keep image generation and checksum failures fatal for the GPi build.
post_image = Path("board/scripts/post-image-script.sh").read_text()
report = '"${BR2_EXTERNAL_KNULLI_PATH}"/scripts/linux/systemsReport.sh "${PWD}" "${KNULLI_BINARIES_DIR}" || exit 1'
if not post_image.rstrip().endswith("\n" + report):
    raise SystemExit("Unexpected post-image script: review the release report step")
gpi_post_image = out/"post-image.sh"
gpi_post_image.write_text(post_image.rstrip()[:-len(report)] + 'echo "GPi Zero image and checksums created."\n')
gpi_post_image.chmod(0o755)
src = Path("batocera/configs/batocera-bcm2835.board").read_text()
src = src.replace("include batocera-board.common", "include knulli-board.common")
src = src.replace("$(BR2_EXTERNAL_BATOCERA_PATH)/board/batocera/", "$(BR2_EXTERNAL_KNULLI_PATH)/batocera/board/batocera/")
for name in ("patches", "fsoverlay"):
    src = src.replace(f"$(BR2_EXTERNAL_KNULLI_PATH)/batocera/board/batocera/{name} ", f"$(BR2_EXTERNAL_KNULLI_PATH)/board/{name} ")
src += '''
BR2_ROOTFS_POST_IMAGE_SCRIPT="$(BR2_EXTERNAL_KNULLI_PATH)/board/broadcom/gpi-zero/post-image.sh"
BR2_TARGET_KNULLI_IMAGES="broadcom/gpi-zero"
BR2_PACKAGE_HOST_GENIMAGE=y
BR2_PACKAGE_HOST_MTOOLS=y
BR2_PACKAGE_HOST_DOSFSTOOLS=y
BR2_TARGET_ROOTFS_SQUASHFS=y
BR2_PACKAGE_BATOCERA_RETROARCH=y
BR2_PACKAGE_LIBRETRO_GAMBATTE=y
BR2_PACKAGE_BATOCERA_ALL_SYSTEMS=n
BR2_PACKAGE_KNULLI_INITRAMFS=y
'''
Path("configs/knulli-gpi-zero.board").write_text(src)
settings = (case/"batocera-gpicase-install").read_text()
video = settings.split('video="display_lcd_rotate=',1)[1].split('"',1)[0]
audio = settings.split('${video}\n',1)[1].split('# ======',1)[0]
config = (up/"boot/config.txt").read_text()
config = config.replace('initramfs boot/initrd.lz4', 'initramfs boot/initrd followkernel')
config += '\n'+'\n'.join(line.strip() for line in ('display_lcd_rotate='+video+'\n'+audio).splitlines())+'\n'
(out/"boot/config.txt").write_text(config)
cmd = (up/"boot/cmdline.txt").read_text().replace("dev=LABEL=BATOCERA","label=KNULLI")
(out/"boot/cmdline.txt").write_text(cmd)
img = (up/"genimage.cfg").read_text().replace("BATOCERA","KNULLI").replace("batocera.img","knulli.img")
(out/"genimage.cfg").write_text(img)
boot = (up/"create-boot-script.sh").read_text()
start = boot.index("# Retroflag case overlay")
end = boot.index('cp "${BINARIES_DIR}/zImage"',start)
boot = boot[:start]+'''overlays="$BR2_EXTERNAL_KNULLI_PATH/batocera/package/batocera/cases/gpicase/overlays"
dest="${BATOCERA_BINARIES_DIR}/boot/overlays"
install -Dm644 "$overlays/dpi24_gpicase.dtbo" "$dest/dpi24_gpicase.dtbo" || exit 1
install -Dm644 "$overlays/pwm-audio-pi-zero.dtbo" "$dest/pwm-audio-pi-zero_gpicase.dtbo" || exit 1
'''+boot[end:]
boot = boot.replace('initrd.lz4','initrd').replace('batocera.update','knulli.update')
(out/"create-boot-script.sh").write_text(boot)
PY
mkdir -p dl output/gpi-zero buildroot-ccache
make build-docker-image
make gpi-zero-config
make gpi-zero-show-build-order
config=output/gpi-zero/.config
for option in BR2_arm1176jzf_s=y BR2_PACKAGE_BATOCERA_TARGET_BCM2835=y BR2_PACKAGE_KNULLI_SYSTEM=y BR2_PACKAGE_KNULLI_INITRAMFS=y BR2_PACKAGE_LIBRETRO_GAMBATTE=y 'BR2_TARGET_KNULLI_IMAGES="broadcom/gpi-zero"'; do
    grep -qxF "$option" "$config" || { echo "Configuration missing: $option"; exit 1; }
done
make gpi-zero-build
shopt -s nullglob
images=(output/gpi-zero/images/knulli/images/gpi-zero/*.img.gz)
(( ${#images[@]} > 0 )) || { echo "Build returned without an image"; exit 1; }
for img in "${images[@]}"; do
    gzip -t "$img"
    echo "Image: $src/$img"
done
