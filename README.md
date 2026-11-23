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
| `tlania-asterisk-sounds-core-es` | Locuciones del núcleo en español de México con la voz de Tania, la mascota VTuber de Tlania (598, formatos GSM, u-law, a-law y G.722). `Provides: asterisk-core-sounds-es`, `-gsm`, `-g722` |
| `tlania-asterisk-sounds-extra-es` | Locuciones *extra* en español con la misma voz (1344, mismos formatos). `Provides: asterisk-extra-sounds-es`, `-gsm`, `-g722` |
| `tlania-asterisk-moh` | Música en espera de opsound.org, formato WAV |

### Idioma por defecto: español (voz de Tania)

`asterisk.conf` trae `defaultlanguage = es`: todo canal sin idioma propio (por ejemplo una
extensión PJSIP nueva de tlaniaPBX) usa las locuciones en español. `tlania-asterisk` recomienda
los dos sets (`-sounds-core-en` y `-sounds-core-es`, que a su vez recomienda `-sounds-extra-es`);
el inglés sigue instalado y se elige con `tlania-change-language en`.

Las locuciones en español vienen del proyecto de voces APBX (release v1.0.0 de
`tlaniapbx/asterisk-sounds-es-mx`): voz generada con ElevenLabs a partir de una voz propia del
proyecto, con los textos de Asterisk adaptados al español de México. Hasta 24.0.0-5 el paquete
llevaba las locuciones de upstream `asterisk-core-sounds-es-gsm` 1.6.1; la actualización las
reemplaza sin conflictos de archivos (`-sounds-extra-es` declara `Breaks`/`Replaces` del
`-sounds-core-es` anterior a 24.0.0-6). Los formatos `wav` y `sln16` del set no se empaquetan.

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
pjproject, las locuciones (en; es núcleo y extra) y la música en espera son los tarballs `orig`
del paquete (componentes `pjproject`, `sounds-en`, `sounds-es-mx-<F>`, `sounds-es-mx-extra-<F>`
con `<F>` = `gsm`, `ulaw`, `alaw`, `g722`, y `moh`), sin cambios. No se guardan en el
repositorio; `sources/tlania-asterisk.sha256` fija su suma SHA-256 y `sources/get-orig.sh` los
descarga (o los toma de un caché), los comprueba con `sha256sum --check --strict` y arma el
árbol de fuentes con `debian/`:

```sh
sources/get-orig.sh ../build ../tarballs
cd ../build/tlania-asterisk-24.0.0
sudo apt-get build-dep ./
dpkg-buildpackage -us -uc
```

Los ocho tarballs de la voz de Tania, uno por set y formato
(`apbx-{core,extra}-sounds-es-{gsm,ulaw,alaw,g722}-current.tar.gz`, de 2,6 a 18,4 MB, 92 MB en
total; ningún archivo del paquete fuente pasa de 30 MB) se descargan del release v1.0.0 de
`https://github.com/tlaniapbx/asterisk-sounds-es-mx`. Hoy ese release solo publica los dos
`gsm`; hasta que se suban los seis restantes (`ulaw`, `alaw`, `g722`, ya en el `dist/` de APBX con
su suma en `SHA256SUMS`), la compilación los toma de `TLANIA_SOUNDS_DIR` o del caché. Mientras ese repositorio sea privado, la
descarga necesita un token de GitHub con lectura en `TLANIA_SOUNDS_TOKEN` (se envía solo a
`api.github.com`, en un archivo de cabecera, nunca en la línea de órdenes). Sin token, se copian
al caché (segundo argumento) o se indica un directorio que los tenga, por ejemplo el `dist/` de
una copia de APBX:

```sh
TLANIA_SOUNDS_DIR=~/github/APBX/dist sources/get-orig.sh ../build ../tarballs
```

En cualquier caso `sha256sum --check --strict` los compara con `sources/tlania-asterisk.sha256`.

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
