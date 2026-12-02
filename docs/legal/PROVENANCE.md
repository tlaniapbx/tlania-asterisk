# Procedencia - tlania-asterisk

Este documento no constituye asesoría legal. Registra de dónde proviene `tlania-asterisk` para poder
rastrear la cadena de licencias. Los valores desconocidos se escriben `NOASSERTION`; ninguno se
supone.

| Dato | Valor | Evidencia |
|---|---|---|
| Repositorio de Tlania | https://github.com/tlaniapbx/tlania-asterisk | `git remote -v`: `official` |
| Proyecto original (upstream) | Ninguno: es empaquetado de Debian 13 de Asterisk original de Tlania; no es una bifurcación de un repositorio de IssabelFoundation | No existe ningún remoto `upstream` |
| Rama del upstream | NOASSERTION | NOASSERTION; no se puede obtener sin conexión |
| Commit del punto de bifurcación | NOASSERTION | El historial se reescribió una vez con filter-repo; no aplica |
| Primer commit local | NOASSERTION | No se puede calcular sin conexión |
| Licencia original (por evidencia) | Asterisk GPL-2.0-only con excepciones; pjproject GPL-2.0-or-later; sonidos y MOH CC-BY-SA-3.0 | `debian/copyright`; `NOTICE` |
| Software empaquetado | Asterisk (Sangoma Technologies) 24.0.0, pjproject 2.17, sonidos básicos de Asterisk (en) 1.6.1, MOH opsound 2.03 | Se obtienen como tarballs originales (`sources/get-orig.sh`, SHA-256 en `sources/tlania-asterisk.sha256`) |
| Linaje de la distribución Tlania | Issabel 5, derivado de Elastix | `NOTICE` |

## Cambios de Tlania

Empaquetado de Debian, CI, pruebas y un parche de Debian (`reproducible-build-h.patch`, `build.h` reproducible); los tarballs originales no se modifican.

## Notas

La cadena de origen es Elastix (PaloSanto Solutions S.A.), luego Issabel y luego Tlania PBX. Las
licencias sin determinar se registran en `reports/license-audit/unresolved-licenses.csv` del
repositorio [tlania-distro](https://github.com/tlaniapbx/tlania-distro); los archivos asignados a
`LicenseRef-Tlania-Unresolved` en `REUSE.toml` forman parte de ese registro. Evidencia y puntos
abiertos: `COPYRIGHT.md`, `REUSE.toml`, `NOTICE` y `THIRD_PARTY.md`.
