# Generar el IPA de Haptic Studio con Codemagic

El paquete incluye solo código y configuración. El video y tu proyecto háptico se importan después en el iPhone.

## 1. Subir el código a GitHub

1. Extrae `HapticStudio-Codemagic.zip` en una carpeta.
2. Crea un repositorio **privado** en tu cuenta de GitHub `developerJhonAlon`, por ejemplo `haptic-studio-ios`, desde https://github.com/new. Puedes inicializarlo con un README para que aparezca la opción de subir archivos.
3. En ese repositorio usa **Add file → Upload files**. Arrastra el contenido extraído: la carpeta `mobile`, `codemagic.yaml`, esta guía y los archivos ocultos `.gitignore` y `.gitattributes` si tu explorador los muestra. No subas el ZIP como un único archivo.
4. Guarda con **Commit changes**. En la raíz del repositorio deben aparecer `codemagic.yaml` y la carpeta `mobile`. No debe quedar todo dentro de otra carpeta `HapticStudio-Codemagic`. La dirección será `https://github.com/developerJhonAlon/haptic-studio-ios` si usas ese nombre.

Estructura mínima:

```text
codemagic.yaml
mobile/
  App.js
  app.json
  package.json
  scripts/
    build-unsigned-ios.sh
  modules/
    haptic-movie/
      expo-module.config.json
      ios/
        HapticMovie.podspec
        HapticMovieModule.swift
        HapticPlayback.swift
        HapticProject.swift
```

Codemagic obtiene el código desde un repositorio; no compila el ZIP cargándolo directamente en su panel. Tampoco hay que subir la película a GitHub.

## 2. Conectar y compilar en Codemagic

1. En tu cuenta personal de Codemagic, pulsa **Add application / Add app**.
2. Conecta GitHub y autoriza el repositorio `haptic-studio-ios`.
3. Elige **React Native** si pide el tipo de proyecto. Selecciona la configuración mediante **codemagic.yaml**.
4. Pulsa **Start new build**. Elige la rama donde subiste el código (normalmente `main`).
5. Selecciona el workflow **Haptic Studio - IPA sin firma** (`ios-unsigned`).
6. Inicia la compilación. La configuración selecciona **Mac mini M2**, Xcode **27.2**, Node **24.3.0** y un límite de 90 minutos. No hay disparadores automáticos: cada intento se inicia manualmente.

Este flujo no solicita Apple ID, certificados, claves de App Store Connect ni membresía de Apple Developer. Instala npm y CocoaPods en el Mac de Codemagic, genera el proyecto iOS, comprueba que el módulo Core Haptics esté enlazado y compila para un iPhone físico, con JavaScript incluido.

La primera compilación todavía puede revelar errores de dependencias o Swift: no ha sido ejecutada en macOS desde este PC. Si Codemagic ofrece otra versión de Xcode, conserva 27.2 si está disponible; no elijas una imagen anterior sin comprobar compatibilidad con Expo SDK 58.

## 3. Descargar el resultado

Al finalizar correctamente, busca **Artifacts** en la página de la compilación y descarga:

- `HapticStudio-unsigned.ipa`: app para firmar e instalar.
- `package-lock.json`: guarda este archivo en `mobile/package-lock.json` del repositorio para fijar las versiones exactas resueltas y usar `npm ci` en los siguientes intentos.
- `build-info.json`: versión y datos de la compilación.

Si falla, copia el primer error de la etapa roja. En la etapa de Xcode también se conserva `xcodebuild.log` como artefacto cuando está disponible. No copies contraseñas ni códigos de acceso.

## 4. Instalar en tu iPhone

El IPA es **sin firma**. No se instala tocando el archivo o enviándolo por WhatsApp. Después de compilar, usa [Sideloadly para Windows](https://sideloadly.io/) desde su web oficial y firma con tu cuenta gratuita de Apple. Su página indica qué componentes de Apple necesita Windows.

Conecta el iPhone por USB, selecciónalo en Sideloadly, carga el IPA e inicia sesión tú mismo en la herramienta para firmarlo. Puede ser necesario habilitar el modo de desarrollador y confiar en tu perfil en el teléfono. Con cuenta gratuita hay que renovar la firma a los 7 días y se permiten hasta 3 apps de este tipo. No se publica en App Store ni se usa TestFlight.

Después de instalar, la app debe mostrar **Core Haptics disponible**. Importa tu `.haptic.json` y el mismo video desde Archivos para probar tu proyecto.

Referencias: [configuración YAML y repositorios](https://docs.codemagic.io/getting-started/adding-apps/), [configuración de máquinas y herramientas](https://docs.codemagic.io/getting-started/yaml/), [FAQ de Sideloadly](https://sideloadly.io/faq.html).
