# Third-party components

This repository vendors no third-party code. The packaged software is fetched as orig tarballs (unmodified bytes, SHA-256 in `sources/tlania-asterisk.sha256`) and keeps its own licenses.

| Component | Version | License | Holder | Source |
|---|---|---|---|---|
| Asterisk | 24.0.0 | GPL-2.0-only with the exceptions in its `LICENSE` | Sangoma Technologies Corporation and others; Digium, Inc. and Mark Spencer | downloads.asterisk.org |
| pjproject | 2.17 | GPL-2.0-or-later | Teluu Inc.; Benny Prijono | github.com/asterisk/third-party |
| Asterisk core sounds (en) | 1.6.1 | CC-BY-SA-3.0 | Sangoma Technologies Corporation (Digium, Inc.); voices per upstream CREDITS | downloaded at build |
| Asterisk MOH opsound | 2.03 | CC-BY-SA-3.0 | opsound.org artists per upstream CREDITS | downloaded at build |

Layout and scriptlet ideas come from Fedora's Asterisk packaging (MIT-licensed packaging metadata); no file is copied. The audio is data and never receives a GPL license; the ShareAlike and attribution terms travel with the binary packages.
