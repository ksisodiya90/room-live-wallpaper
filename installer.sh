#!/bin/zsh
# Builds "Room Live Wallpaper.app", then packs it into Room.pkg, which installs to /Applications and opens Room.
set -e
cd "${0:A:h}"
zsh build.sh
T=$(mktemp -d); trap 'rm -r "$T"' EXIT
mkdir "$T/root" "$T/scripts"; ditto --noextattr --noqtn "Room Live Wallpaper.app" "$T/root/Room Live Wallpaper.app"
cat > "$T/scripts/postinstall" <<'P'
#!/bin/sh
# Restart Room for the person at the screen, so the new version shows straight away.
who=$(stat -f %Su /dev/console)
[ "$who" = root ] && exit 0
pkill -f '^/Applications/Room Live Wallpaper.app/Contents/MacOS/Room$'; sleep 1
launchctl asuser "$(id -u "$who")" sudo -u "$who" open "/Applications/Room Live Wallpaper.app"
exit 0
P
chmod +x "$T/scripts/postinstall"
# Not relocatable: otherwise the installer may update a copy of Room elsewhere on the disk instead.
pkgbuild --analyze --root "$T/root" "$T/parts.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$T/parts.plist"
pkgbuild --root "$T/root" --component-plist "$T/parts.plist" --scripts "$T/scripts" --install-location /Applications \
  --identifier dev.pages.karan2026.room-live-wallpaper --version 1.2 --min-os-version 14.0 --compression latest "$T/app.pkg" >/dev/null
cat > "$T/dist.xml" <<'P'
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
<title>Room Live Wallpaper</title>
<options customize="never" require-scripts="false" hostArchitectures="arm64"/>
<volume-check><allowed-os-versions><os-version min="14.0"/></allowed-os-versions></volume-check>
<choices-outline><line choice="room"/></choices-outline>
<choice id="room" title="Room Live Wallpaper"><pkg-ref id="dev.pages.karan2026.room-live-wallpaper"/></choice>
<pkg-ref id="dev.pages.karan2026.room-live-wallpaper">app.pkg</pkg-ref>
</installer-gui-script>
P
productbuild --distribution "$T/dist.xml" --package-path "$T" Room.pkg >/dev/null
echo "Built Room.pkg, $(( $(stat -f %z Room.pkg) / 1024 )) KB"
