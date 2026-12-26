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

## Сборки со Sparkle (0.3 и выше)

Используйте скрипт release.sh вместо ручной подписи внешнего приложения. Он подписывает вложенные компоненты Sparkle изнутри наружу. При наличии сертификата Developer ID Installer укажите его полное имя в INSTALLER_ID. Тогда скрипт дополнительно соберёт и нотарифицирует пакет, проверит его и запустит update-feed.sh. Пакет без сертификатов предназначен только для тестирования.

Для новой версии увеличьте CFBundleVersion и CFBundleShortVersionString. Измените отображаемую версию в интерфейсе. Выполняйте сборку из чистого каталога. Для тестовой сборки с подписью выпуска задайте XDOCK_SIGN_IDENTITY, выполните make package, затем ./update-feed.sh и make verify. Для официального выпуска используйте ./release.sh с обеими переменными сертификатов и настроенным профилем нотарификации.

Ключ Sparkle хранится в связке ключей под именем io.github.akro63.XDock. Не заменяйте его при выпуске обновлений. Перед публикацией проверьте SHA256SUMS, прикрепите XDock.pkg, XDock-<версия>.zip и SHA256SUMS к соответствующему выпуску v<версия>. Опубликуйте подписанный appcast.xml в main после появления архива на GitHub. Не редактируйте подписанный XML вручную. Проверьте обновление с предыдущего выпуска на отдельном Mac.

## Локальная подпись для проверки обновлений

С версии 0.4.3 переменная `XDOCK_SIGN_IDENTITY` выбирает сертификат для XDock и XDockRecovery. Без неё скрипт использует подпись ad hoc. Для двух последовательных локальных сборок используйте один и тот же ключ из Связки ключей.

```sh
XDOCK_SIGN_IDENTITY="XDock Local Development 2026" ./build.sh build/local
codesign --verify --deep --strict build/local/XDock.app
codesign -d -r- build/local/XDock.app
```

Сравните идентификатор приложения и отпечаток сертификата с установленной версией. Подпись ленты и ZIP ключом Sparkle проверяется отдельно. При возврате на сборку ad hoc или смене сертификата macOS может повторно запросить разрешения. Ключ и архивы локального теста не входят в публичный выпуск.

## Совместимость с версией 0.4.3

В предварительных выпусках начиная с 0.4.3 используется один сертификат. В репозитории хранится только публичное требование подписи в `Tests/signing.requirement`. Скрипт `update-feed.sh` проверяет его до подписания ленты, а `make verify` повторяет проверку для обоих архивов. На машине выпуска выполните в одной оболочке следующие команды.

```sh
export XDOCK_SIGN_IDENTITY="XDock Local Development 2026"
make package
./update-feed.sh
make verify
```

Смена ключа, переход на Developer ID или собственный форк требуют отдельного решения по миграции. Не перезаписывайте требование автоматически из очередной сборки. Проверьте переход между двумя выпусками с выданными разрешениями, предупредите о возможном повторном запросе и обновите требование отдельным проверенным изменением. Для официального релиза с Developer ID этот шаг нужен до публикации ленты через release.sh.

[Как macOS определяет идентичность приложения](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements) · [Подпись обновлений Sparkle](https://sparkle-project.org/documentation/publishing/)
