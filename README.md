# Room Live Wallpaper

A small live wallpaper for Mac. Soft colours and moving lines that follow your mouse.

![Room patterns](preview.jpg)

## Install

1. Download [Room.pkg](https://github.com/ksisodiya90/room-live-wallpaper/raw/main/Room.pkg) (under 400 KB) and open it.
2. macOS will block it the first time, because it is not signed with a paid Apple account. Go to **System Settings > Privacy & Security** and click **Open Anyway**.

Needs macOS 14 or later and an Apple chip (M1 or newer).

## Use

Click the waves icon in the menu bar.

- **Colour:** 15 rooms or your own, dark or bright
- **Lines:** colour, brightness, thickness, amount, speed and mouse effect
- **Patterns:** 13 to pick from, such as circles, bubbles, stars, rain and fireflies
- **More:** click ripples, matching lock screen picture, battery saving, open at login

To remove Room, choose **More > Turn off wallpaper**, then delete it from Applications.

## Build it yourself

Needs Apple's command line tools (`xcode-select --install`).

```bash
zsh build.sh      # makes the app
zsh installer.sh  # makes the app and Room.pkg
```

All the code is in `Room.swift`. `icon.swift` draws the icon.

## Licence

[MIT](LICENSE)
