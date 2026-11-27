# KNULLI for the Retroflag GPi Case

Build a microSD image for the **original Retroflag GPi Case** with a **Raspberry Pi Zero or Zero W** inside. The build targets the case’s built-in screen and speaker and includes Gambatte for Game Boy and Game Boy Color games.

## What you need

- **Handheld:** Original GPi Case, Pi Zero or Zero W, a spare microSD card, and a card reader.
- **Build computer:** A Linux PC or a Windows PC with Ubuntu on WSL2. Allow about **200 GB of free space** on the drive holding Ubuntu.
- **Software:** Bash, Git, Make, Python 3, and a running Docker engine. On Windows, start Docker Desktop and enable **Settings → Resources → WSL Integration → Ubuntu**.

## 1. Build the image

On Windows, open **Ubuntu** from the Start menu. On Linux, open a terminal. Run:

```bash
cd ~
git clone https://github.com/zeginbarrett/Gpi_Case_Knulli.git
cd Gpi_Case_Knulli
bash build-knulli-gpi.sh
```

The script downloads the source and compiles it on your computer. Leave the terminal open. When the build finishes, look for the line beginning with **`Image:`**. It gives the full path to the compressed microSD image ending in **`.img.gz`**.

**Using Windows?** Run this in Ubuntu to open the image folder in File Explorer:

```bash
explorer.exe "$(wslpath -w ~/knulli-gpi-build/source/output/gpi-zero/images/knulli/images/gpi-zero)"
```

## 2. Flash a spare microSD card

1. Insert the spare card into your computer and open [Raspberry Pi Imager](https://www.raspberrypi.com/software/).
2. Choose **Use custom** and select the `.img.gz` file from the build.
3. Select the spare microSD card as the destination. **Writing the image erases the selected card.** Check its capacity before continuing.
4. Write the image, let verification finish, then eject the card. Insert it in the GPi Case with the power off and turn the handheld on.

## 3. Add your first game

Boot the handheld once so KNULLI can prepare its game folders. Shut down from the menu. On a computer that can read the card’s **SHARE** partition, copy a Game Boy ROM into `roms/gb/` or a Game Boy Color ROM into `roms/gbc/`. Reinsert the card, boot, and select the game from the system menu.

If Windows only shows the boot partition, leave the other partition as it is. A **Zero W** connected to Wi-Fi can also receive games through [KNULLI’s network transfer instructions](https://knulli.org/play/add-games/network-transfer/). For the original Zero without Wi-Fi, use a Linux computer to access SHARE.

## If the build stops

The build keeps its downloads and compiled packages in `~/knulli-gpi-build/`. To see the final error:

```bash
tail -60 ~/knulli-gpi-build/build.log
```

After addressing the error, rerun `bash build-knulli-gpi.sh` from the cloned repository to reuse that work.

This community build uses [KNULLI](https://github.com/knulli-cfw/knulli-linux) and the Raspberry Pi board support from [Batocera](https://github.com/batocera-linux/batocera.linux).
