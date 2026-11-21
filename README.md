# tlania-asterisk

Paquete RPM de Asterisk 24 LTS para Tlania, una distribución de central telefónica (PBX)
basada en Issabel, construida para AlmaLinux OS 10.

Compila Asterisk 24.0.0 exactamente como el servidor de referencia de la modernización
(`tlaniaPBX/docs/modernization/install-el10/02-asterisk.md`):

- `configure --libdir=/usr/lib64 --with-pjproject-bundled --with-jansson-bundled=no`
  (pjproject 2.17 incluido en Asterisk);
- `menuselect --disable BUILD_NATIVE --enable app_confbridge --enable app_mixmonitor
  --enable res_fax --enable res_fax_spandsp --enable cdr_adaptive_odbc --enable res_odbc
  --enable func_odbc`.

## Paquetes

| Paquete | Contenido |
|---|---|
| `tlania-asterisk` | Asterisk con todos sus módulos (`/usr/lib64/asterisk/modules`), `/usr/sbin/asterisk`, la unidad `asterisk.service`, el usuario `asterisk` (uid/gid 990, `sysusers.d`), `/run/asterisk` (`tmpfiles.d`) y `/etc/logrotate.d/asterisk`. `Provides: asterisk = 24.0.0` |
| `tlania-asterisk-devel` | Cabeceras para compilar módulos externos |
| `tlania-asterisk-sounds-core-en` | Locuciones en inglés, formato GSM (las del servidor de referencia) |
| `tlania-asterisk-sounds-core-es` | Locuciones en español, formato GSM |
| `tlania-asterisk-moh` | Música en espera de opsound.org, formato WAV (la del servidor de referencia) |

### Configuración

En `/etc/asterisk` el paquete solo instala `asterisk.conf`, `modules.conf` y `logger.conf`
(`%config(noreplace)`), lo mínimo para que Asterisk arranque. El resto de los ejemplos de
`make samples` queda en `/usr/share/doc/tlania-asterisk/samples/`: la configuración real la
escribe `install_amp` de tlaniaPBX.

El usuario `asterisk` se agrega al grupo `apache`, como en el servidor de referencia, cuando ese
grupo existe (al instalar el paquete o, más tarde, al instalar httpd).

Con SELinux activo, el `%post` corre `restorecon` sobre `/etc/asterisk`, `/var/lib/asterisk`,
`/var/spool/asterisk`, `/var/log/asterisk`, `/usr/lib64/asterisk`, `/usr/sbin/asterisk` y
`/etc/logrotate.d/asterisk`.

## Compilar

Las fuentes no se guardan en el repositorio: el spec las nombra (`Source0`…`Source5`) y
`sources/tlania-asterisk.sha256` fija su suma SHA-256 (la de Asterisk es la publicada en
`asterisk-24.0.0.sha256`). El `%prep` vuelve a comprobarlas y la compilación no usa la red.

```sh
sudo docker run --rm --privileged -v "$PWD":/src -w /src almalinux:10 bash .github/ci/build.sh
```

Deja los RPM, el SRPM, el registro de compilación y el informe de `rpmlint` en `ci-out/`
(`OUT=<dir>` lo cambia; `SOURCES_CACHE=<dir>` reutiliza los tarballs ya bajados). Después corre
las pruebas:

- `tests/module_list_test.sh <rpm>`: los módulos del RPM son los que carga el servidor de
  referencia (`tests/expected-modules.txt`) más los listados con su motivo en
  `tests/expected-extra-modules.txt`;
- `tests/rpm_metadata_test.sh <rpm>`: `Provides`/`Conflicts`, el usuario `asterisk` creado en `%pre`, dueños de los archivos y rutas que usan otros paquetes;
- `tests/unit_test.sh`: la unidad de systemd, `sysusers.d`, `tmpfiles.d` y `logrotate`.

La integración continua (`.github/workflows/build.yml`) hace lo mismo en cada push y además
revisa todo el historial con gitleaks.

## Licencia y créditos

El empaquetado de este repositorio se distribuye bajo la GNU General Public License versión 2
(`LICENSE`), la misma licencia de Asterisk (GPL-2.0-only). Las locuciones y la música en espera
son CC-BY-SA-3.0. Tlania deriva de Issabel (Issabel Foundation), que a su vez deriva de Elastix
(PaloSanto Solutions); ver `NOTICE`.
