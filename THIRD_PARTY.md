# Componentes de terceros

Este repositorio no incluye código de terceros. El software empaquetado se descarga como tarballs originales (bytes sin modificar, SHA-256 en `sources/tlania-asterisk.sha256`) y conserva sus propias licencias.

| Componente | Versión | Licencia | Titular | Fuente |
|---|---|---|---|---|
| Asterisk | 24.0.0 | GPL-2.0-only con las excepciones de su `LICENSE` | Sangoma Technologies Corporation y otros; Digium, Inc. y Mark Spencer | downloads.asterisk.org |
| pjproject | 2.17 | GPL-2.0-or-later | Teluu Inc.; Benny Prijono | github.com/asterisk/third-party |
| Sonidos básicos de Asterisk (en) | 1.6.1 | CC-BY-SA-3.0 | Sangoma Technologies Corporation (Digium, Inc.); voces según el CREDITS original | se descarga al construir |
| Asterisk MOH opsound | 2.03 | CC-BY-SA-3.0 | artistas de opsound.org según el CREDITS original | se descarga al construir |

La estructura y las ideas de los scripts provienen del empaquetado de Asterisk de Fedora (metadatos de empaquetado con licencia MIT); no se copia ningún archivo. El audio es dato y nunca recibe una licencia GPL; los términos de CompartirIgual (ShareAlike) y atribución viajan con los paquetes binarios.
