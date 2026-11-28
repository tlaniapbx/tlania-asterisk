# Copyright

Not legal advice and not a legal certification. Facts are taken from `debian/copyright`, `NOTICE`, `README.md` and `sources/`. Unknown values are `NOASSERTION`.

| Component | Where | Holder | License | Origin |
|---|---|---|---|---|
| Debian packaging (`debian/*`), CI, tests, source manifests, documents | this repository | 2026 Evert Daniel Romero Garrido | GPL-2.0-only (`REUSE.toml`, `debian/copyright`) | Tlania original |
| `debian/patches/reproducible-build-h.patch` | this repository | Sangoma Technologies Corporation and others (patched Asterisk file); 2026 Evert Daniel Romero Garrido (patch) | GPL-2.0-only | Tlania modification of Asterisk `build_tools/make_build_h` |
| Asterisk 24.0.0 | orig tarball, not stored here | 1999-2025 Sangoma Technologies Corporation and others; 1999-2006 Digium, Inc. and Mark Spencer | GPL-2.0-only with the OpenSSL/OpenH323/UniMRCP/UW IMAP and AMI/AGI/ARI exceptions of its `LICENSE` | upstream, unmodified bytes |
| pjproject 2.17 | orig tarball | Teluu Inc.; Benny Prijono | GPL-2.0-or-later | upstream, unmodified bytes |
| Asterisk core sounds (en) 1.6.1, MOH opsound 2.03 | downloaded at build | Sangoma Technologies Corporation (Digium, Inc.); opsound.org artists | CC-BY-SA-3.0 | upstream, unmodified bytes |
| `docs/images/*.webp` | this repository | Evert Daniel Romero Garrido (declared owner) | not determined (`LicenseRef-Tlania-Unresolved`) | NOASSERTION |

The Tlania distribution derives from Issabel (Issabel Foundation and contributors), which derives from Elastix (PaloSanto Solutions S.A.). No Issabel code is stored in this repository; the lineage is kept in `NOTICE`. Original notices of the packaged software are kept in its tarballs and in `debian/copyright`.

Original vs modified: everything in the git tree is Tlania work except the Asterisk patch, which modifies an upstream file. Upstream files are not modified in the tree.

Pending: `debian/copyright` completeness for files inside the Asterisk tarball (`addons/ooh323c`, `codecs/ilbc/LICENSE_ADDENDUM`, `main/md5.c`, `codecs/gsm/COPYRIGHT`) is not established (see tlania-distro `DEBIAN-LICENSE-COMPLIANCE.md` F09).
