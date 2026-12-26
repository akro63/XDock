<p align="center"><a href="README.md">Русский</a> · <a href="README.en.md">English</a> · <strong>Español</strong> · <a href="README.zh-CN.md">简体中文</a></p>

<p align="center">
  <img src="docs/xdock.png" width="100%" alt="XDock con aplicaciones, controles de música, estadísticas y reloj">
</p>

<p align="center">
  <a href="https://github.com/akro63/XDock/releases/tag/v0.4.3"><img alt="Versión 0.4.3" src="https://img.shields.io/badge/XDock-0.4.3-65e5ff?style=flat-square&labelColor=10233b"></a>
  <img alt="macOS 27 o posterior" src="https://img.shields.io/badge/macOS-27%2B-b6ccff?style=flat-square&logo=apple&labelColor=10233b">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple-Silicon-8cebd6?style=flat-square&labelColor=10233b">
  <a href="LICENSE"><img alt="Licencia MIT" src="https://img.shields.io/badge/license-MIT-ccbcff?style=flat-square&labelColor=10233b"></a>
</p>

<p align="center">
  <strong><a href="https://github.com/akro63/XDock/releases/download/v0.4.3/XDock.pkg">Descargar XDock.pkg</a></strong> ·
  <a href="https://github.com/akro63/XDock/releases/download/v0.4.3/SHA256SUMS">SHA-256</a> ·
  <a href="https://github.com/akro63/XDock/releases">Versiones</a> ·
  <a href="https://github.com/akro63/XDock/issues">Informar de un error</a>
</p>

<p align="center">
  <a href="CHANGELOG.md">Historial</a> ·
  <a href="docs/operations.md">Compilación y reversión</a> ·
  <a href="Tests/release.sh">Verificación</a> ·
  <a href="Release.md">Firma de Apple</a>
</p>

**XDock** es un Dock personalizable para Mac con Apple Silicon. Permite explorar las ventanas de cada aplicación, restaurarlas y cerrarlas desde sus miniaturas. La primera vez que se abre, importa las aplicaciones fijadas.

**Actualización a 0.4.3.** Las versiones públicas ahora usan el mismo certificado de firma. Al actualizar desde 0.4.2 o una versión anterior, macOS puede volver a solicitar permisos de grabación de pantalla y accesibilidad. Comprueba los permisos en **Доступ** y consulta el nombre del certificado en **Диагностика**. No marques el certificado como de confianza manualmente.

> [!IMPORTANT]
> Esta versión de prueba requiere macOS 27 o posterior. El instalador carece de firma Developer ID y de notarización de Apple. Si macOS bloquea la instalación, mantén activadas las protecciones y [compila el proyecto](#build).

## Primeros pasos

1. Cierra otros sustitutos del Dock. Abre **XDock.pkg** y, tras la instalación, inicia XDock desde Aplicaciones.
2. Lleva el puntero al borde inferior y pulsa el icono de ajustes. La interfaz está en ruso. En **Стиль** puedes configurar la transparencia, el tamaño de los iconos, la ampliación y el inicio de sesión. **Панель** permite organizar accesos y separadores. Pulsa **Применить** para aplicar los cambios.
3. Arrastra los iconos fijados para reordenarlos. Para crear una carpeta, haz clic con el botón derecho y selecciona **Объединить с…**.

## Galería de ventanas

Deja el puntero sobre un icono y desplázalo hacia las miniaturas. Desplázate horizontalmente para ver más ventanas. Pulsa una imagen para activar o restaurar la ventana. La × aparece solo cuando se puede identificar la ventana. Si hay dudas, un clic activa la aplicación.

Para una ventana minimizada, XDock puede mostrar la última captura guardada en memoria. Si no hay imagen, muestra el icono de la aplicación. Al desactivar las vistas previas se vacía la caché. Para probarlas, deja una ventana de Finder visible y abre **Диагностика** en los ajustes de XDock.

## Widgets y privacidad

| Función | Comportamiento |
| --- | --- |
| Ventanas | Las miniaturas requieren permiso de grabación de pantalla. Accesibilidad permite seleccionar y cerrar ventanas y controlar la música. Concede solo los permisos que necesites. |
| Música | En **Виджеты** elige las teclas multimedia del sistema o Yandex Music. Si el reproductor está cerrado, el primer comando lo abre. Sal del campo de búsqueda antes de probar los controles en **Диагностика**. |
| Sistema | Consulta el uso de CPU, memoria, red y batería. La medición se pausa cuando se oculta el Dock. |
| Reloj y tiempo | Pulsa el reloj para abrir Calendario. Si activas el tiempo, XDock envía el nombre de la ciudad a [wttr.in](https://wttr.in) al iniciar, al aplicar ajustes y cada 30 minutos. |
| Portapapeles | El historial opcional conserva hasta 15 textos en memoria hasta que lo desactives o cierres XDock. Omite archivos y datos marcados como confidenciales. El texto sin marcar puede contener contraseñas. |
| Copias | **Копии** permite importar y exportar ajustes en JSON con rutas locales y la ciudad. El historial, los permisos y las preferencias de inicio y actualización se quedan en el Mac. |

## Actualizaciones y recuperación

Elige **Проверить обновления…** en la barra de menús. Desde la versión 0.4.2, la comprobación en segundo plano es opcional y la instalación requiere confirmación. Sparkle verifica las firmas del canal y del ZIP. La firma local puede hacer que macOS vuelva a pedir permisos. Compara los permisos en **Доступ** y, si hace falta, vuelve a autorizar XDock en Aplicaciones.

Para recuperar el Dock original, cierra XDock o desactiva **Заменять Dock** y aplica el cambio. Si XDock se cierra de forma inesperada, XDockRecovery restaura los ajustes de ocultación automática.

<a id="build"></a>
## Compilación

Instala las herramientas de línea de comandos de Apple. La compilación descarga y verifica Sparkle 2.11.1. Probado con Swift 6.4 y el SDK de macOS 27.2. Tras las pruebas, mueve XDock.app a Aplicaciones. Usa `make package` para crear el instalador. En un fork, sustituye la URL del canal y la clave pública en Info.plist.

```sh
git clone --branch v0.4.3 --depth 1 https://github.com/akro63/XDock.git
cd XDock
make check
open build
```
