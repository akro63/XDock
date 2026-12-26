#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=${1:-build/XDock.app}
out=$(mktemp -d "$PWD/build/pkg.XXXXXXXX")
id=io.github.akro63.XDock
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == "$id" ]]
codesign --verify --deep --strict "$app"
mkdir -p "$out/root" "$out/resources"
ditto "$app" "$out/root/XDock.app"
cat > "$out/components.plist" <<'PLIST'
<plist version="1.0"><array><dict>
<key>RootRelativeBundlePath</key><string>XDock.app</string>
<key>BundleIsRelocatable</key><false/>
<key>BundleIsVersionChecked</key><true/>
<key>BundleHasStrictIdentifier</key><true/>
<key>BundleOverwriteAction</key><string>upgrade</string>
</dict></array></plist>
PLIST
pkgbuild --root "$out/root" --component-plist "$out/components.plist" --identifier "$id.pkg" --version "$version" --install-location /Applications --ownership recommended "$out/Core.pkg"
cat > "$out/distribution.xml" <<XML
<installer-gui-script minSpecVersion="2">
<title>XDock $version</title>
<welcome file="Welcome.html"/>
<conclusion file="Done.html"/>
<options customize="never" require-scripts="false" hostArchitectures="arm64"/>
<domains enable_localSystem="true" enable_anywhere="false" enable_currentUserHome="false"/>
<volume-check><allowed-os-versions><os-version min="27.0"/></allowed-os-versions></volume-check>
<choices-outline><line choice="core"/></choices-outline>
<choice id="core" title="XDock" visible="false"><pkg-ref id="$id.pkg"/></choice>
<pkg-ref id="$id.pkg" version="$version" onConclusion="none"><must-close><app id="$id"/></must-close></pkg-ref>
<pkg-ref id="$id.pkg">Core.pkg</pkg-ref>
</installer-gui-script>
XML
cat > "$out/resources/Welcome.html" <<HTML
<meta charset="UTF-8"><style>body{font:15px -apple-system;line-height:1.55}</style>
<h2>XDock $version</h2><p>Для Mac с Apple Silicon и macOS 27 или новее.</p>
<p>Завершите XDock и другие приложения для замены Dock. Мастер установит XDock в папку «Программы». Ваши настройки сохранятся.</p>
<p>При запуске XDock скрывает системный Dock. При обычном выходе он возвращается. Для установки обновлений выберите «Проверить обновления…» в меню XDock.</p>
HTML
cat > "$out/resources/Done.html" <<'HTML'
<meta charset="UTF-8"><style>body{font:15px -apple-system;line-height:1.55}</style>
<h2>Откройте XDock в «Программах»</h2><p>Подведите курсор к нижнему краю экрана. Нажмите значок с ползунками, чтобы настроить панель и включить запуск при входе.</p><p>На вкладке «Доступ» можно включить миниатюры окон и управление музыкой.</p>
HTML
sign=()
if [[ -n ${INSTALLER_ID:-} ]]; then sign=(--sign "$INSTALLER_ID" --timestamp); fi
productbuild --distribution "$out/distribution.xml" --resources "$out/resources" --package-path "$out" ${sign[@]+"${sign[@]}"} "$out/XDock.pkg"
if [[ -n ${INSTALLER_ID:-} ]]; then
  pkgutil --check-signature "$out/XDock.pkg"
  xcrun notarytool submit "$out/XDock.pkg" --keychain-profile "${NOTARY_PROFILE:-XDock-notary}" --wait --output-format json > "$out/report.json"
  [[ $(plutil -extract status raw "$out/report.json") == Accepted ]]
  xcrun stapler staple "$out/XDock.pkg"
  xcrun stapler validate "$out/XDock.pkg"
  spctl --assess --type install "$out/XDock.pkg"
fi
cp "$out/XDock.pkg" build/XDock.pkg
