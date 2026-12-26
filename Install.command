#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")"
fail(){ printf 'XDock: %s\n' "$*" >&2; exit 1; }
[[ $EUID -ne 0 ]] || fail 'Запускайте установщик без sudo.'
base=/Applications
test_only=0
case "${1:-}" in
  --test) test_only=1; base=${2:?Укажите пустую папку}; [[ "$base" = /* && -d "$base" ]] || fail 'Нужен абсолютный путь к папке.' ;;
  '') [[ -w "$base" ]] || base="$HOME/Applications" ;;
  *) fail 'Неизвестный параметр.' ;;
esac
[[ $(uname -m) == arm64 && $(sw_vers -productVersion | cut -d. -f1) -ge 27 ]] || fail 'Нужны Apple Silicon и macOS 27 или новее.'
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
  xcode-select --install || true
  fail 'Завершите установку Command Line Tools от Apple и запустите Install.command снова.'
fi
mkdir -p "$base"
target="$base/XDock.app"
id=io.github.akro63.XDock
check_id(){ [[ $(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist") == "$id" ]]; }
if [[ -e "$target" || -L "$target" ]]; then
  [[ ! -L "$target" && $test_only == 0 ]] && check_id "$target" || fail 'Путь занят. Файлы оставлены без изменений.'
  osascript -e 'display dialog "Обновить XDock? Настройки сохранятся. macOS может повторно запросить разрешения." buttons {"Отмена","Обновить"} default button 2 cancel button 1' >/dev/null
fi
stage=$(mktemp -d "$base/.XDock.XXXXXXXX")
cleanup(){
  if [[ -d "$stage/previous.app" ]]; then
    if [[ ! -e "$target" ]]; then mv "$stage/previous.app" "$target"; else echo "Резервная копия: $stage/previous.app"; return; fi
  fi
  /usr/bin/trash "$stage" >/dev/null 2>&1 || true
}
trap cleanup EXIT
echo 'Собираю XDock и проверяю локальную подпись…'
./build.sh "$stage"
app="$stage/XDock.app"
check_id "$app" || fail 'Ошибка идентификатора.'
codesign --verify --deep --strict "$app"
[[ -x "$app/Contents/MacOS/XDock" && -s "$app/Contents/Resources/App.icns" ]] || fail 'Сборка неполная.'
if (( ! test_only )); then
  if pgrep -x Docky >/dev/null || pgrep -x CoolDock >/dev/null; then fail 'Сначала завершите Docky или CoolDock, чтобы избежать конфликта.'; fi
  choice=$(osascript -e 'button returned of (display dialog "Установить и открыть XDock? Панель скроет стандартный Dock на время работы. Включить запуск при входе?" buttons {"Отмена","Только открыть","С автозапуском"} default button 3 cancel button 1)')
  if pgrep -x XDock >/dev/null; then
    osascript -l JavaScript -e 'ObjC.import("Cocoa"); $.NSRunningApplication.runningApplicationsWithBundleIdentifier("io.github.akro63.XDock").firstObject.terminate'
    for i in {1..20}; do pgrep -x XDock >/dev/null || break; sleep .25; done
    pgrep -x XDock >/dev/null && fail 'Завершите XDock и повторите установку.'
    sleep 1
  fi
fi
if [[ -d "$target" ]]; then mv "$target" "$stage/previous.app"; fi
mv "$app" "$target"
if (( ! test_only )); then
  args=(--settings)
  if [[ "$choice" == "С автозапуском" ]]; then args+=(--login); fi
  if ! open "$target" --args "${args[@]}" || ! (sleep 3; pgrep -x XDock >/dev/null); then
    mv "$target" "$stage/failed.app"
    fail 'Не удалось запустить XDock. Возвращаю прежнюю версию, если она была.'
  fi
  if [[ -d "$stage/previous.app" ]]; then /usr/bin/trash "$stage/previous.app"; fi
fi
echo "Готово: $target"
