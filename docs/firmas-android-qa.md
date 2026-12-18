# Firmas de pruebas Android · 18 diciembre 2026

Instalación limpia con las cuatro identidades de QA y versionCode 1. El código proviene de ba66f76, ejecución 50363942560. Se volvió a firmar fuera de GitHub. Las APK de Actions sin firmar con las claves estables no sirven para actualizar esta entrega. Mantener las claves de producción separadas y compilar en modo release antes de distribuir al público.

## Próxima actualización

1. Revisar el código, las comprobaciones de CI y las sumas de las cuatro APK de la misma ejecución. Usar el número de versión de CI, estrictamente superior al último instalado.
2. En un equipo de confianza, extraer los cuatro archivos PKCS12 fuera del repositorio. Recuperar las contraseñas desde el gestor privado.
3. Ejecutar en macOS o Linux `node scripts/sign-android-qa.mjs dist/apk dist/signed /ruta/privada /ruta/android/build-tools/36.0.0`. La carpeta de salida debe ser nueva. Introducir la contraseña de cada alias cuando se solicite.
4. Exigir una salida correcta del verificador, probar instalación sobre la versión anterior y registrar la nueva versión mínima para la siguiente entrega. No distribuir directamente el resultado debug de Actions.
5. Si el inicio con Google requiere huellas Android, registrar las de los certificados estables por paquete. Comprobar también GPS, notificaciones y PIN.

Las claves no se guardan en GitHub. El flujo de publicación anterior seguirá rechazando compilaciones con firmas temporales.

## SHA-256 de los binarios de instalación limpia

```
458c9adde59a87173467ef14e236915d844ae9210124b7ec9843dad44c5c5cf2  PachaEats-Admin-QA-20261218.apk
fb0cb70339cca03ee675ce7d62cd9fca5fdca8c87e99f7057758a99dc279a947  PachaEats-Clientes-QA-20261218.apk
1e3fbccc9fcd6dfd0e7ffb6916296d8a19eb348cd6d18b5e12cd4a21370039f7  PachaEats-Repartidores-QA-20261218.apk
c8651b2340187d67efef8edc23601e2cd1564f8a0663d297923e1d162920db9e  PachaEats-Restaurantes-QA-20261218.apk
```
