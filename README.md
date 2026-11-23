# tlania-asterisk

Paquete Debian de Asterisk 24 LTS para Tlania, una distribución de central telefónica (PBX)
basada en Issabel, construida sobre Debian 13 "trixie" (amd64).

Compila Asterisk 24.0.0 con las mismas opciones que el paquete RPM de la línea AlmaLinux 10
(etiqueta `el10-final`), salvo `--libdir=/usr/lib64`, que es exclusivo de EL:

- `configure --libdir=/usr/lib --with-pjproject-bundled --with-jansson-bundled=no`
  (pjproject 2.17 incluido en Asterisk como `libasteriskpj.so.2`);
- `menuselect --disable BUILD_NATIVE --enable app_confbridge --enable app_mixmonitor
  --enable res_fax --enable res_fax_spandsp --enable cdr_adaptive_odbc --enable res_odbc
  --enable func_odbc`.

`BUILD_NATIVE` está activado por defecto en Asterisk; `debian/rules` lo desactiva y detiene
la compilación si sigue activo. Los binarios no llevan ajuste a la CPU de compilación y
funcionan en cualquier equipo amd64 que Debian admite (x86-64-v1).

## Paquetes

| Paquete | Contenido |
|---|---|
| `tlania-asterisk` | Asterisk y sus módulos (`/usr/lib/asterisk/modules`), `/usr/sbin/asterisk`, las bibliotecas privadas `libasteriskpj`/`libasteriskssl` (`/usr/lib`), la unidad `asterisk.service`, el usuario `asterisk` (`sysusers.d`), `/run/asterisk` (`tmpfiles.d`) y `/etc/logrotate.d/asterisk`. `Provides: asterisk`, `Conflicts: asterisk`, `Replaces: asterisk` |
| `tlania-asterisk-odbc` | Módulos ODBC: `res_odbc`, `res_odbc_transaction`, `res_config_odbc`, `func_odbc`, `cdr_odbc`, `cdr_adaptive_odbc`, `cel_odbc` (recomendado por `tlania-asterisk`) |
| `tlania-asterisk-dahdi` | Módulos DAHDI: `chan_dahdi`, `codec_dahdi`, `res_timing_dahdi`, `app_flash`, y el gancho `span_config.d` de las herramientas DAHDI. Opcional y experimental; necesita los controladores DAHDI del núcleo, que no incluye |
| `tlania-asterisk-dev` | Cabeceras para compilar módulos externos |
| `tlania-asterisk-sounds-core-en` | Locuciones en inglés, formato GSM |
| `tlania-asterisk-moh` | Música en espera de opsound.org, formato WAV |

### Idioma por defecto: español (voz de Tania)

`asterisk.conf` trae `defaultlanguage = es`: todo canal sin idioma propio (por ejemplo una
extensión PJSIP nueva de tlaniaPBX) usa las locuciones en español. `tlania-asterisk` recomienda
los dos sets (`-sounds-core-en` y `-sounds-core-es`, que a su vez recomienda `-sounds-extra-es`);
el inglés sigue instalado y se elige con `tlania-change-language en`.

Las locuciones en español (la voz de Tania, la mascota VTuber de Tlania: núcleo y *extra*,
formatos GSM, u-law, a-law y G.722) se empaquetan aparte desde 24.0.0-7, en el paquete fuente
[`tlania-sounds-es-mx`](https://github.com/tlaniapbx/tlania-sounds-es-mx), que construye
`tlania-asterisk-sounds-core-es` y `tlania-asterisk-sounds-extra-es` con los mismos nombres y
contenido que este paquete construyó en 24.0.0-6. Así una revisión nueva de Asterisk no vuelve
a subir 82 MB de locuciones sin cambios; la actualización desde 24.0.0-6 no tiene conflictos de
archivos (versión 24.0.0+1.0.0-1, mayor que 24.0.0-6).

### Configuración y permisos

En `/etc/asterisk` el paquete solo instala `asterisk.conf`, `modules.conf` y `logger.conf`
(archivos de configuración de dpkg), lo mínimo para que Asterisk arranque. El resto de los
ejemplos de `make samples` queda en `/usr/share/doc/tlania-asterisk/samples/`: la
configuración real la escribe `install_amp` de tlaniaPBX.

El usuario `asterisk` se crea con `systemd-sysusers`, con un identificador de sistema
asignado dinámicamente (política de Debian), y entra al grupo `www-data` (el pool de PHP de
la interfaz web corre como `asterisk` y Apache como `www-data`). Los directorios en los que
escribe Asterisk (`/etc/asterisk`, `/var/lib/asterisk`, `/var/spool/asterisk`,
`/var/log/asterisk`, `/var/cache/asterisk` y algunos subdirectorios) pasan a
`asterisk:asterisk` con `dpkg-statoverride`, que dpkg vuelve a aplicar en cada
actualización. La lista está en `debian/tlania-asterisk.postinst`.

### Instalación, actualización y eliminación

- Instalar habilita e inicia `asterisk.service`.
- Una actualización del paquete **no detiene ni reinicia** un Asterisk en marcha, para no
  cortar llamadas: deja el aviso `/run/asterisk/restart-pending`, que desaparece en cuanto el
  servicio se detiene o se reinicia (`systemctl restart asterisk`).
- `apt remove` detiene y deshabilita el servicio y conserva configuración y datos.
- `apt purge` elimina solo lo que creó el paquete: los tres archivos de configuración,
  `/etc/logrotate.d/asterisk`, `/var/cache/asterisk`, `/run/asterisk` y los
  `dpkg-statoverride`. Conserva buzones de voz, grabaciones, astdb, registros, la
  configuración escrita por otras herramientas y el usuario `asterisk`.

## Compilar

El paquete fuente usa el formato `3.0 (quilt)`: los tarballs originales de Asterisk,
pjproject, las locuciones en inglés y la música en espera son los tarballs `orig` del paquete
(componentes `pjproject`, `sounds-en` y `moh`), sin cambios. No se guardan en el
repositorio; `sources/tlania-asterisk.sha256` fija su suma SHA-256 y `sources/get-orig.sh` los
descarga (o los toma de un caché), los comprueba con `sha256sum --check --strict` y arma el
árbol de fuentes con `debian/`:

```sh
sources/get-orig.sh ../build ../tarballs
cd ../build/tlania-asterisk-24.0.0
sudo apt-get build-dep ./
dpkg-buildpackage -us -uc
```

Después de `get-orig.sh` la compilación no usa la red (comprobado en un contenedor
`--network none`). Deja en `../build` el paquete fuente (`.dsc`, tarballs `orig`,
`.debian.tar.xz`) y los `.deb`.

## Pruebas

Todas reciben el directorio de los `.deb` en `TLANIA_DEB_DIR` (o como primer argumento) y
fallan, nunca se omiten, si falta:

- `tests/deb_metadata_test.sh`: relaciones (`Provides/Conflicts/Replaces: asterisk`),
  dependencias entre paquetes, rutas, archivos de configuración, reparto de módulos,
  `BUILD_NATIVE` ausente en `buildopts.h` y el comportamiento de los scripts del mantenedor;
- `tests/module_list_test.sh`: los módulos de los paquetes son los que carga el servidor de
  referencia (`tests/expected-modules.txt`) más los listados con su motivo en
  `tests/expected-extra-modules.txt` (los de DAHDI, marcados `dahdi:`, solo cuando se compiló
  `tlania-asterisk-dahdi`);
- `tests/elf_isa_test.sh`: desensambla con `objdump` cada ELF de los paquetes y falla ante
  cualquier instrucción por encima de x86-64-v1; antes comprueba que detecta las 13
  instrucciones de un objeto de control;
- `tests/unit_test.sh`: la unidad de systemd, `sysusers.d`, `tmpfiles.d` y `logrotate` (no
  necesita paquetes);
- `tests/deb_lifecycle_test.sh`: instalación, actualización, eliminación y purga reales; como
  root en un sistema Debian 13 con systemd que se pueda descartar (por ejemplo un contenedor
  de `tlania/base:deb13`).

```sh
TLANIA_DEB_DIR=../build tests/deb_metadata_test.sh
TLANIA_DEB_DIR=../build tests/module_list_test.sh
TLANIA_DEB_DIR=../build tests/elf_isa_test.sh
tests/unit_test.sh
```

## Licencia y créditos

El empaquetado de este repositorio se distribuye bajo la GNU General Public License versión 2
(`LICENSE`), la misma licencia de Asterisk (GPL-2.0-only, con las excepciones de su archivo
`LICENSE`). pjproject es GPL-2.0-or-later; las locuciones y la música en espera son
CC-BY-SA-3.0 (detalle en `debian/copyright`). Tlania deriva de Issabel (Issabel Foundation),
que a su vez deriva de Elastix (PaloSanto Solutions); ver `NOTICE`.

Tlania se distribuye con paquetes de Debian 13; Tlania no es Debian ni está respaldada por el
proyecto Debian.
