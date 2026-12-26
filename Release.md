# Подготовка публичной сборки

Лицензия MIT относится к исходному коду. Установка локально собранной версии не требует ключа XDock.

Для распространения готового приложения вне Mac App Store с проверкой Gatekeeper владельцу проекта нужно пройти [регистрацию в Apple Developer Program](https://developer.apple.com/programs/enroll/), подтвердить личность и принять условия Apple. Сначала проверьте наличие действующего членства. Выпустите [Developer ID Application](https://developer.apple.com/help/account/certificates/create-developer-id-certificates) и установите сертификат вместе с соответствующим закрытым ключом в связку ключей для сборки. Не публикуйте закрытые ключи, пароли, профили или файлы p12.

В полной установке Xcode создайте профиль notarytool в связке ключей по [инструкции Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Ниже использовано имя профиля XDock-notary. Укажите точное имя сертификата в переменной DEVELOPER_ID.

```sh
set -eu
./build.sh
app=build/XDock.app
codesign --force --options runtime --timestamp --sign "${DEVELOPER_ID:?}" "$app"
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --keepParent "$app" build/submission.zip
xcrun notarytool submit build/submission.zip --keychain-profile XDock-notary --wait
```

Только после статуса Accepted прикрепите результат проверки и соберите архив заново.

```sh
set -eu
xcrun stapler staple build/XDock.app
xcrun stapler validate build/XDock.app
spctl --assess --type execute --verbose=4 build/XDock.app
ditto -c -k --keepParent build/XDock.app build/XDock.zip
shasum -a 256 build/XDock.zip
```

Перед публикацией проверьте загруженный архив на отдельном Mac и убедитесь, что приложение запускается, выдача разрешений работает, а при выходе штатный Dock восстанавливается. Укажите поддерживаемую архитектуру и версию macOS. Сборка по умолчанию предназначена для архитектуры компьютера разработчика.

## Автоматический выпуск

Запустите `./check.sh` для локальной проверки сборки. После настройки сертификата и профиля задайте переменную `DEVELOPER_ID` с полным именем сертификата и выполните `./release.sh`. Переменная `NOTARY_PROFILE` позволяет заменить имя профиля XDock-notary. Скрипт проверяет наличие ключа, подпись, статус Accepted, прикреплённое подтверждение и Gatekeeper. Он создаёт архив и контрольную сумму в уникальной папке build, но не публикует их автоматически.
