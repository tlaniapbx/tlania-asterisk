<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/logo-horizontal-fondo-oscuro-640.png">
    <img src="docs/images/logo-horizontal-640.png" alt="Logotipo de Tlania PBX: emblema de la T con greca y el nombre TLANIA PBX" width="420">
  </picture>
</p>

<h1 align="center">Asterisk de Tlania</h1>

<p align="center">
  <strong>El motor de telefonía de Tlania: Asterisk 24 LTS.</strong><br>
  Parte de <strong>Tlania</strong> · Asterisk 24 LTS · Software libre<br>
  <strong>Versión 0.1.0-beta.2 (beta)</strong>
</p>

> **Versión beta.** Tlania funciona de punta a punta y las funciones de la versión 0.1.0 ya están
> definidas, pero sigue en pruebas y corrección de errores: todavía puede cambiar y tener errores.
> Recomendamos probarla en equipos de prueba y no en una central que esté dando servicio. Los
> comentarios y reportes de errores son bienvenidos.

<p align="center">
  <img src="docs/images/greca_escalonada_piramide.png" alt="" width="820">
</p>

## ¿Qué es?

**Asterisk** es el motor de telefonía de código abierto que hace funcionar la central: atiende
los teléfonos, conecta las llamadas, reproduce los mensajes, graba y lleva el registro. Este
repositorio prepara **Asterisk 24 LTS**, la versión con soporte a largo plazo, listo para
Tlania.

## ¿Qué incluye?

- **Asterisk y sus módulos**, ajustados para funcionar en cualquier equipo de 64 bits.
- **Conexión a bases de datos** (ODBC) para el registro de llamadas.
- **Tarjetas de telefonía DAHDI** (opcional y experimental).
- **Mensajes en inglés** y **música en espera**.
- **Arranque automático** como servicio del sistema. Una actualización **no corta las llamadas
  en curso**: el reinicio queda pendiente hasta que el administrador lo decida.

## La voz de Tania

En Tlania la central contesta **en español por defecto**: todo lo que escuchan quienes llaman lo
dice **Tania**, la mascota del proyecto, con más de 1,900 mensajes en español de México
(saludos, menús, buzón de voz, números, fechas y horas, conferencias, colas y avisos). El inglés
sigue instalado y se elige con una sola orden.

Los audios viven en su propio repositorio, [tlania-sounds-es-mx](https://github.com/tlaniapbx/tlania-sounds-es-mx), y se instalan y
actualizan junto con Asterisk.

## Cómo obtenerlo

Viene incluido en Tlania. Se instala con la **imagen de instalación (ISO)** o con la
**instalación por red** sobre un Debian 13 recién instalado; las instrucciones, descargas y el
manual del usuario están en [tlania-distro](https://github.com/tlaniapbx/tlania-distro). Una vez instalado se administra desde el
navegador y se mantiene al día con las actualizaciones del sistema.

## Sobre qué funciona

Tlania usa una base moderna y con soporte a largo plazo: **Debian 13**, **Asterisk 24 LTS**,
**PHP 8.4** y **MariaDB**.

Tlania sigue [Versionado Semántico](https://semver.org/lang/es/): la versión actual es una
versión beta y **1.0.0** será la primera versión estable. Los detalles están en el README de
[tlania-distro](https://github.com/tlaniapbx/tlania-distro#versiones).

## El proyecto Tlania

Asterisk de Tlania es una de las piezas del proyecto, que vive en
[github.com/tlaniapbx](https://github.com/tlaniapbx): la consola web
([tlaniaPBX](https://github.com/tlaniapbx/tlaniaPBX)), los módulos (reportes, seguridad, correo,
sistema y más), el motor de telefonía, las voces de Tania y la distribución completa con su
instalador y su manual ([tlania-distro](https://github.com/tlaniapbx/tlania-distro)).

**Para desarrolladores:** la guía para contribuir está en [CONTRIBUTING.md](CONTRIBUTING.md).

## Sobre este repositorio

No contiene el código fuente de Asterisk: `sources/` guarda el script que descarga la fuente
original (`get-orig.sh`) y su suma de verificación (`tlania-asterisk.sha256`). El resto es el
empaquetado Debian (`debian/`), la documentación (`docs/`) y las pruebas (`tests/`). Produce
los paquetes `tlania-asterisk`, `tlania-asterisk-dev`, `tlania-asterisk-odbc`,
`tlania-asterisk-dahdi`, `tlania-asterisk-sounds-core-en` y `tlania-asterisk-moh`. Las pruebas
sobre los `.deb` se ejecutan con `TLANIA_DEB_DIR=<carpeta> bash tests/<prueba>_test.sh`
(`unit_test.sh` no los necesita), y la CI completa corre `.github/ci/deb13.sh` en un contenedor
`debian:13`. Los problemas se reportan en los
[Issues](https://github.com/tlaniapbx/tlania-asterisk/issues) del repositorio.

## Licencia

El empaquetado de este repositorio se distribuye bajo la GNU General Public License versión 2
(`LICENSE`), la misma licencia de Asterisk (GPL-2.0-only, con las excepciones de su archivo
`LICENSE`). pjproject es GPL-2.0 o posterior; las locuciones y la música en espera son
CC BY-SA 3.0 (detalle en `debian/copyright`). Tlania deriva de Issabel 5 (Issabel Foundation),
que a su vez deriva de Elastix (PaloSanto Solutions); ver `NOTICE`.

Tlania se distribuye con paquetes de Debian 13; Tlania no es Debian ni está respaldada por el
proyecto Debian.

## Aviso sobre terceros

Todos los nombres de productos y empresas son marcas comerciales™ o marcas registradas® de sus
respectivos titulares; su uso no implica afiliación ni respaldo. ASTERISK y DAHDI son marcas
registradas de Digium, Inc.

## Créditos

Tlania está basada en [Issabel 5](https://www.issabel.org/) y es software de código abierto.
Este repositorio conserva las licencias y los avisos de copyright del software original.

Tlania es desarrollada por **Evert Daniel Romero Garrido**
([tlaniapbx@gmail.com](mailto:tlaniapbx@gmail.com)).
