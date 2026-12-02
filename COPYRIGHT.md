# Copyright - tlania-asterisk

Este documento no constituye asesoría legal ni una certificación de cumplimiento legal. Los datos
provienen de `debian/copyright`, de `NOTICE`, de `README.md` y de `sources/`; los valores
desconocidos se escriben `NOASSERTION`.

Tlania PBX es un proyecto independiente de código abierto basado en Issabel 5. Los avisos de
copyright originales se conservan sin cambios en cada archivo (el origen de este repositorio está
descrito en `docs/legal/PROVENANCE.md`). El titular del crédito de Tlania es Evert Daniel Romero
Garrido <tlaniapbx@gmail.com>; se registra solo para modificaciones propias verificadas o para
archivos originales, nunca para código de origen externo (*upstream*).

## Titulares por componente

| Componente | Dónde | Titular | Licencia | Origen |
|---|---|---|---|---|
| Empaquetado de Debian (`debian/*`), CI, pruebas, manifiestos de fuentes, documentos | este repositorio | 2026 Evert Daniel Romero Garrido | GPL-2.0-only (`REUSE.toml`, `debian/copyright`) | Original de Tlania |
| `debian/patches/reproducible-build-h.patch` | este repositorio | Sangoma Technologies Corporation y otros (archivo parchado de Asterisk); 2026 Evert Daniel Romero Garrido (parche) | GPL-2.0-only | Modificación de Tlania a `build_tools/make_build_h` de Asterisk |
| `docs/images/*.webp` | este repositorio | Evert Daniel Romero Garrido (titular declarado) | no determinada (`LicenseRef-Tlania-Unresolved`) | NOASSERTION |

## Original y trabajo de Tlania

- **Original:** todo lo que está en el árbol de git es trabajo de Tlania, salvo el parche de Asterisk, que modifica un archivo del proyecto original. Los archivos originales no se modifican en el árbol.
- **Modificaciones de Tlania:** empaquetado de Debian, CI, pruebas, manifiestos de fuentes y documentos; el parche `debian/patches/reproducible-build-h.patch` modifica el archivo `build_tools/make_build_h` de Asterisk.
- Los avisos de copyright, los autores, los titulares y los avisos de licencia originales se conservan sin cambios; no se quitó ni se reemplazó ninguno.
- El crédito de Tlania se añade solo para modificaciones verificadas o archivos originales, nunca para código heredado.
- El texto de la cabecera de cada archivo determina su licencia; las etiquetas de `LICENSE`, `NOTICE`, `README.md` y `debian/copyright` no la sustituyen.
- Los componentes de terceros conservan sus propios titulares y licencias (ver `THIRD_PARTY.md`).

## Componentes de terceros incluidos

| Componente | Dónde | Titular | Licencia | Origen |
|---|---|---|---|---|
| Asterisk 24.0.0 | tarball original, no se almacena aquí | 1999-2025 Sangoma Technologies Corporation y otros; 1999-2006 Digium, Inc. y Mark Spencer | GPL-2.0-only con las excepciones de OpenSSL/OpenH323/UniMRCP/UW IMAP y AMI/AGI/ARI de su `LICENSE` | original, bytes sin modificar |
| pjproject 2.17 | tarball original | Teluu Inc.; Benny Prijono | GPL-2.0-or-later | original, bytes sin modificar |
| Sonidos básicos de Asterisk (en) 1.6.1, MOH opsound 2.03 | se descargan al construir | Sangoma Technologies Corporation (Digium, Inc.); artistas de opsound.org | CC-BY-SA-3.0 | original, bytes sin modificar |

## Archivos sin licencia determinada

Los archivos sin cabecera de licencia se asignan en `REUSE.toml` a `LicenseRef-Tlania-Unresolved`:
la licencia no está determinada y ese marcador no concede ninguna licencia. El registro de casos
pendientes está en `reports/license-audit/unresolved-licenses.csv`, en el repositorio
[tlania-distro](https://github.com/tlaniapbx/tlania-distro).

El logotipo y el arte de `docs/images/` no tienen licencia ni autor documentados: el titular
declarado es Evert Daniel Romero Garrido y la licencia no está determinada.

- **Pendiente:** no está establecida la completitud de `debian/copyright` para los archivos dentro del tarball de Asterisk (`addons/ooh323c`, `codecs/ilbc/LICENSE_ADDENDUM`, `main/md5.c`, `codecs/gsm/COPYRIGHT`); véase `DEBIAN-LICENSE-COMPLIANCE.md` en tlania-distro.

La distribución Tlania deriva de Issabel (Issabel Foundation and contributors), que a su vez deriva
de Elastix (PaloSanto Solutions S.A.); issabelPBX deriva de FreePBX 2.x. El linaje se conserva en
`NOTICE`. En este repositorio no se almacena código de esos proyectos. El nombre y el logotipo de
Tlania, como marca, no están licenciados por la concesión de derechos de autor.

Los avisos originales del software empaquetado se conservan en sus tarballs y en `debian/copyright`.
