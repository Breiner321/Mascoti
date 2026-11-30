# Mascoti

App veterinaria móvil (APK Android) con **arquitectura microkernel** para la gestión de clínicas veterinarias y la atención de mascotas en tiempo real: agenda, directorio con GPS, e-commerce, carnet QR, chat y módulo de emergencias SOS.

**Stack:** Flutter (Dart) · Riverpod · go_router · Firebase (Auth con Google, Firestore, Cloud Messaging) · Supabase (Storage, Edge Functions en TypeScript) · OpenStreetMap.

## Instalar el APK (versión 1.0.0)

1. Descarga `mascoti.apk` del Release **v1.0.0** del repositorio en GitHub (Releases → v1.0.0 → Assets).
2. En el celular Android (7.0 o superior) abre el archivo y permite **"Instalar apps desconocidas"** para el navegador o el administrador de archivos cuando lo pida.
3. Si tenías una versión anterior instalada con otra firma (por ejemplo, una de desarrollo), desinstálala primero.
4. Abre Mascoti e inicia sesión con Google.

Desde un computador, con el celular conectado por USB y la depuración USB activada:

```powershell
adb install -r mascoti.apk
```

Para generarlo: `flutter build apk --release --dart-define-from-file=env/dev.json` (requiere `env/dev.json` y `android/key.properties` con la llave de release, que no están en git). El resultado queda en `build/app/outputs/flutter-apk/app-release.apk`.

## Documentación

| Documento | Contenido |
|---|---|
| [CLAUDE.md](CLAUDE.md) | Reglas del proyecto para Claude Code (y para el equipo) |
| [docs/configuracion-inicial.md](docs/configuracion-inicial.md) | Instalación y configuración de Firebase **(empieza aquí)** |
| [docs/plan.md](docs/plan.md) | Plan de 8 semanas, responsables y avance |
| [docs/flujo-trabajo.md](docs/flujo-trabajo.md) | Cómo desarrollar cada RF con Claude Code |
| [docs/stack.md](docs/stack.md) | Lenguajes, frameworks y paquetes |
| [docs/arquitectura.md](docs/arquitectura.md) | Microkernel: core, plugins y reglas |
| [docs/modelo-datos.md](docs/modelo-datos.md) | Colecciones de Firestore |
| [docs/requerimientos/](docs/requerimientos/README.md) | RF-01 a RF-18 en Markdown |
| [docs/mockups/](docs/mockups/mockups_Mascoti.pdf) | Mockups |

## Estructura

```
lib/
  core/        kernel: plugins, auth, router, tema, widgets comunes
  plugins/     un módulo funcional por carpeta (mascotas, clinica, reservas, …)
supabase/      Edge Functions (TypeScript) y políticas de Storage (SQL)
functions/     pruebas de firestore.rules y de las Edge Functions; scripts de administración
firestore.rules · firebase.json
docs/          documentación y requerimientos
.claude/       comando /rf y permisos de Claude Code
```

## Comandos rápidos

```bash
flutter pub get
flutter run --dart-define=USE_EMULATORS=true
flutter analyze && flutter test
firebase emulators:start
```

En Claude Code: `/rf RF-05` implementa un requerimiento siguiendo el flujo del equipo.
