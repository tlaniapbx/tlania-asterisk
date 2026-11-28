# Provenance

Not legal advice. Unknown values are `NOASSERTION`.

- Repository: tlania-asterisk (`git remote -v`: `official` = https://github.com/tlaniapbx/tlania-asterisk). No `upstream` remote exists.
- Upstream of the repository itself: none. It is Tlania-original Debian 13 packaging of Asterisk; it is not a fork of an IssabelFoundation repository.
- Upstream of the packaged software: Asterisk (Sangoma Technologies) 24.0.0, pjproject 2.17, Asterisk core sounds (en) 1.6.1, MOH opsound 2.03, fetched as orig tarballs (`sources/get-orig.sh`, SHA-256 in `sources/tlania-asterisk.sha256`).
- Upstream branch and commit: NOASSERTION (not derivable offline; history was rewritten once).
- Original license by evidence: Asterisk GPL-2.0-only with exceptions (`debian/copyright`, `NOTICE`); pjproject GPL-2.0-or-later; sounds and MOH CC-BY-SA-3.0.
- Tlania changes: Debian packaging, CI, tests, and one Debian patch (`reproducible-build-h.patch`, reproducible `build.h`); the upstream tarballs are not modified.
- Lineage of the Tlania distribution: Issabel 5, derived from Elastix (see `NOTICE`).
