# Haptic Studio para iPhone

Código de la primera versión móvil, compatible con los `.haptic.json` versión 1 del editor de PC. Interfaz con desplazamiento para el iPhone SE (segunda generación, pantalla de 4,7 pulgadas).

## Estado y límites

Hay dos modos que la app identifica automáticamente:

- **Expo Go:** prueba sin membresía de Apple Developer. Usa impactos discretos de `expo-haptics` para aproximar los eventos del proyecto. No representa fielmente las vibraciones continuas, la nitidez ni la intensidad exacta. La sincronización depende del hilo de JavaScript y puede retrasarse. No lo uses para evaluar el resultado háptico final.
- **Compilación propia de iOS:** encuentra el módulo Swift local `HapticMovie` y usa AVPlayer + Core Haptics. Se han implementado golpe, doble latido, creciente, retumbo continuo y ritmo, con los parámetros del proyecto. Se reproducen a 1×, cancelando vibraciones al pausar, avanzar, perder el foco o sufrir una interrupción. Las vibraciones continuas largas se dividen en segmentos de 10 segundos. Los efectos superpuestos se mezclan por el motor del teléfono.

**Esta app aún no está compilada ni probada físicamente en un iPhone.** En el entorno de desarrollo no hay Xcode y la descarga de paquetes npm está bloqueada. Las pruebas disponibles verifican el formato de proyectos y la lógica de pulsos del modo básico; el código Swift requiere compilación en macOS y pruebas físicas.

## 1. Prueba gratuita desde Windows

Necesitas **Node.js 22.13 o posterior en la rama 22, o 24.3 o posterior en la rama 24**, y Expo Go compatible con **SDK 58** en el iPhone. El PC tiene Node 22.11: actualízalo antes de instalar. Se usa SDK 58 por compatibilidad con iOS 27. Si Expo Go informa de un SDK diferente, comprueba su versión antes de intentar abrir el proyecto.

En una terminal de Windows, desde la carpeta raíz del proyecto:

```powershell
cd mobile
npm install
npx expo-doctor
npm start
```

Conecta PC e iPhone a la misma red Wi-Fi y escanea el QR con la cámara del iPhone. Abre el enlace con Expo Go. Mantén la terminal abierta. Si una red bloquea el acceso local, puedes usar `npx expo start --tunnel`; puede pedir instalar herramientas adicionales para el túnel. No necesitas publicar la app ni comprar Apple Developer para este modo.

No ejecutes `npm install` en la raíz: el editor de escritorio y esta app son proyectos separados.

## 2. Llevar tu primer proyecto al teléfono

1. En el editor de PC, guarda el proyecto `.haptic.json`.
2. Copia **ese archivo y el video original** a Archivos del iPhone. Puedes usar iCloud Drive u otro medio de transferencia que prefieras. La app no realiza la transferencia por ti.
3. En la app móvil, pulsa **Abrir .haptic.json** y elige el proyecto.
4. Pulsa **Elegir video en Archivos** y elige el mismo video, sin recortarlo ni cambiar su velocidad.
5. Prueba los efectos individuales y después reproduce. Sostén el iPhone en la mano.

La selección crea una copia temporal del video en la caché de la app. Deja espacio para ella; el video de Rango de esta carpeta ocupa aproximadamente 2,5 GB. La sesión actual no persiste al cerrar la app: vuelve a seleccionar proyecto y video. La caché puede ser purgada por iOS.

Si no sientes impactos en Expo Go, revisa el ahorro de batería y la configuración de vibración. No hay vibraciones físicas en el simulador.

## 3. Motor completo: instalación futura

**Opción sin membresía: Codemagic y firma personal desde Windows.** La configuración `codemagic.yaml` de la raíz genera `HapticStudio-unsigned.ipa`, que después puedes firmar e instalar con Sideloadly y tu cuenta gratuita de Apple. Sigue [la guía para subir el proyecto](../SUBIR-A-CODEMAGIC.md). El código está preparado; todavía falta ejecutar la primera compilación en Codemagic.

Expo Go no incorpora nuestro módulo Swift. No basta con escanear un QR para cargar código nativo personalizado.

**Windows y nube:** una vez tengas membresía de Apple Developer y una cuenta de Expo, ejecuta desde `mobile`:

```powershell
npx eas-cli@latest login
npx eas-cli@latest build:configure --platform ios
npx eas-cli@latest device:create
npx eas-cli@latest build --platform ios --profile preview
```

El primer comando de configuración vincula este proyecto a tu cuenta de Expo. Registra el iPhone antes de compilar. EAS solicitará autenticación y credenciales de firma; introdúcelas tú en sus pantallas, sin pegarlas en el código ni en el chat. El enlace de compilación interna permite instalar el resultado en los dispositivos registrados. El perfil `preview` incluye JavaScript y no requiere mantener un servidor Metro abierto. No se ha creado ninguna cuenta, subido código ni iniciado una compilación remota.

**Mac con Xcode:** alternativamente instala dependencias en una Mac, ejecuta `npx expo prebuild --platform ios`, abre el workspace generado y selecciona tu cuenta y tu iPhone en Xcode. Una cuenta gratuita permite pruebas personales con las limitaciones de aprovisionamiento de Apple. El comando `npx expo run:ios --device` también requiere macOS y Xcode.

Antes de compilar, confirma que `ios.bundleIdentifier` en `app.json` está disponible para tu cuenta y cámbialo si es necesario.

## Verificación

Desde `mobile`: `npm run check`. En entornos con restricciones de resolución de rutas: `node --preserve-symlinks --preserve-symlinks-main tests/project.test.mjs`.

Pendiente en iPhone: compilar Swift, importar el proyecto real, verificar cada patrón, ajustar sincronización y comparar pausa, salto, buffering, fin de video, interrupciones y vuelta a primer plano. No se ha medido la latencia ni se promete precisión por fotograma.

Referencias: [SDK 58](https://expo.dev/changelog/sdk-58), [código nativo en Expo](https://docs.expo.dev/workflow/customizing/), [compilar para un iPhone con EAS](https://docs.expo.dev/tutorial/eas/ios-development-build-for-devices/), [cuenta de Apple y pruebas personales](https://developer.apple.com/help/account/basics/about-your-developer-account/).
