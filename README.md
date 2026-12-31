# Room Live Wallpaper

A small live wallpaper for Mac. Soft colours and moving lines that follow your mouse.

![Room patterns](preview.jpg)

## Install

1. Download [Room.pkg](https://github.com/ksisodiya90/room-live-wallpaper/raw/main/Room.pkg) (under 400 KB) and open it.
2. macOS will block it the first time, because it is not signed with a paid Apple account. Go to **System Settings > Privacy & Security** and click **Open Anyway**.

Needs macOS 14 or later and an Apple chip (M1 or newer).

## Use

Click the waves icon in the menu bar.

- **Pattern:** 12 to pick from, such as lines, circles, stars, fireflies and bubbles, with sliders for thickness, amount, speed and mouse effect
- **Colour:** 15 rooms or your own, dark, bright or the same as your Mac, and the colour of the lines
- **More:** 30, 60 or 120 (ProMotion) frames a second, matching lock screen picture, battery saving, click ripples, open at login

Room rests at 30 frames a second, slows down when windows cover most of the desktop, and stops when they cover all of it.

To remove Room, choose **More > Quit Room**, then delete it from Applications.

## Build it yourself

Needs Apple's command line tools (`xcode-select --install`).

```bash
zsh build.sh      # makes the app
zsh installer.sh  # makes the app and Room.pkg
```

All the code is in `Room.swift`. `icon.swift` draws the icon.

## Licence

[MIT](LICENSE)
