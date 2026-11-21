# Asterisk 24 LTS for Tlania (AlmaLinux OS 10).
#
# Built exactly like the reference server (tlaniaPBX docs/modernization/install-el10/02-asterisk.md):
# configure --libdir=/usr/lib64 --with-pjproject-bundled --with-jansson-bundled=no and the same
# menuselect selection. One main package holds every module (tlaniaPBX expects them in one place);
# sounds and music on hold are noarch subpackages (they keep the version of the main package;
# the version of each sound set is in its Provides). Layout ideas taken from Fedora's asterisk.spec.

%global pjproject_version 2.17
%global core_sounds_version 1.6.1
%global moh_version 2.03
%global astlibdir %{_libdir}/asterisk
%global astmoddir %{astlibdir}/modules
%global astvarlibdir %{_localstatedir}/lib/asterisk
%global astspooldir %{_localstatedir}/spool/asterisk
%global astlogdir %{_localstatedir}/log/asterisk
%global astetcdir %{_sysconfdir}/asterisk
# configuration files shipped in /etc/asterisk so that Asterisk starts on a fresh system;
# every other sample goes to the documentation directory (install_amp writes the real ones)
%global startup_configs asterisk.conf modules.conf logger.conf

Name:           tlania-asterisk
Version:        24.0.0
Release:        3%{?dist}
Summary:        Asterisk 24 LTS PBX for Tlania
License:        GPL-2.0-only
URL:            https://www.asterisk.org/
Source0:        https://downloads.asterisk.org/pub/telephony/asterisk/releases/asterisk-%{version}.tar.gz
Source1:        https://raw.githubusercontent.com/asterisk/third-party/master/pjproject/%{pjproject_version}/pjproject-%{pjproject_version}.tar.bz2
# sha256 of every tarball; Source0 value as published in asterisk-24.0.0.sha256
Source2:        tlania-asterisk.sha256
Source3:        https://downloads.asterisk.org/pub/telephony/sounds/releases/asterisk-core-sounds-en-gsm-%{core_sounds_version}.tar.gz
Source4:        https://downloads.asterisk.org/pub/telephony/sounds/releases/asterisk-core-sounds-es-gsm-%{core_sounds_version}.tar.gz
Source5:        https://downloads.asterisk.org/pub/telephony/sounds/releases/asterisk-moh-opsound-wav-%{moh_version}.tar.gz
Source10:       asterisk.service
Source11:       asterisk.sysusers
Source12:       asterisk.tmpfiles
Source13:       asterisk.logrotate

# same build dependencies as the reference server (02-asterisk.md); configure detects
# optional libraries, so adding a -devel package here can add modules
BuildRequires:  gcc
BuildRequires:  gcc-c++
BuildRequires:  make
BuildRequires:  patch
BuildRequires:  bzip2
BuildRequires:  diffutils
BuildRequires:  file
BuildRequires:  pkgconf-pkg-config
BuildRequires:  python3
BuildRequires:  libedit-devel
BuildRequires:  jansson-devel
BuildRequires:  libuuid-devel
BuildRequires:  sqlite-devel
BuildRequires:  libxml2-devel
BuildRequires:  openssl-devel
BuildRequires:  ncurses-devel
BuildRequires:  libsrtp-devel
BuildRequires:  speexdsp-devel
BuildRequires:  spandsp-devel
BuildRequires:  libcurl-devel
BuildRequires:  unixODBC-devel
BuildRequires:  uriparser-devel
BuildRequires:  libxslt-devel
BuildRequires:  systemd-rpm-macros

Requires:       logrotate
Requires(pre):  shadow-utils
Requires(post): shadow-utils
Recommends:     %{name}-sounds-core-en = %{version}-%{release}
Recommends:     %{name}-moh = %{version}-%{release}
%{?systemd_requires}

Provides:       asterisk = %{version}-%{release}
Provides:       asterisk%{?_isa} = %{version}-%{release}
# Unversioned on purpose: rpm ignores a package's conflict with its own Provides, so this
# only stops another "asterisk" package (a future EPEL build) from being installed next to
# this one; dnf never replaces tlania-asterisk by it without an explicit swap.
Conflicts:      asterisk
Provides:       bundled(pjproject) = %{pjproject_version}

# private libraries of Asterisk, not for other packages
%global __provides_exclude_from ^%{astmoddir}/.*\\.so$
%global __requires_exclude ^(libasteriskssl|libasteriskpj)\\.so.*$

%description
Asterisk is an open source PBX and telephony toolkit. This package is the Asterisk 24 LTS
build of the Tlania distribution: all the modules of the reference server in one package
(PJSIP with bundled pjproject, IAX2, ODBC, ConfBridge, MixMonitor, fax over spandsp), the
systemd unit, the asterisk system user (uid/gid 990) and the logrotate policy.

%package devel
Summary:        Development files for %{name}
Requires:       %{name}%{?_isa} = %{version}-%{release}
Provides:       asterisk-devel = %{version}-%{release}

%description devel
Header files and development libraries to build external Asterisk modules against
%{name}.

%package sounds-core-en
Summary:        Asterisk core sounds, English, GSM format
License:        CC-BY-SA-3.0
BuildArch:      noarch
Requires:       %{name} = %{version}-%{release}
Requires(pre):  %{name} = %{version}-%{release}
Provides:       asterisk-sounds-core-en-gsm = %{core_sounds_version}

%description sounds-core-en
English core prompts of Asterisk (asterisk-core-sounds-en-gsm %{core_sounds_version}), the
set the reference server installs (menuselect default CORE-SOUNDS-EN-GSM).

%package sounds-core-es
Summary:        Asterisk core sounds, Spanish, GSM format
License:        CC-BY-SA-3.0
BuildArch:      noarch
Requires:       %{name} = %{version}-%{release}
Requires(pre):  %{name} = %{version}-%{release}
Provides:       asterisk-sounds-core-es-gsm = %{core_sounds_version}

%description sounds-core-es
Spanish core prompts of Asterisk (asterisk-core-sounds-es-gsm %{core_sounds_version}), in the
same GSM format as the English set.

%package moh
Summary:        Asterisk music on hold (opsound.org), WAV format
License:        CC-BY-SA-3.0
BuildArch:      noarch
Requires:       %{name} = %{version}-%{release}
Requires(pre):  %{name} = %{version}-%{release}
Provides:       asterisk-moh-opsound-wav = %{moh_version}

%description moh
Default music on hold of Asterisk (asterisk-moh-opsound-wav %{moh_version}), the set the
reference server installs (menuselect default MOH-OPSOUND-WAV).

%prep
# no network during the build: every tarball comes from the SRPM and is checked first
(cd %{_sourcedir} && sha256sum --check --strict %{SOURCE2})
%setup -q -n asterisk-%{version}
# bundled pjproject: configure and make take it from the externals cache instead of
# downloading it (third-party/Makefile.rules DOWNLOAD_DIR = EXTERNALS_CACHE_DIR); the md5 in
# third-party/pjproject/pjproject-<version>.tar.bz2.md5 is checked by the build too
mkdir -p externals-cache
cp -p %{SOURCE1} externals-cache/
mkdir -p sounds-en sounds-es moh
tar -xzf %{SOURCE3} -C sounds-en
tar -xzf %{SOURCE4} -C sounds-es
tar -xzf %{SOURCE5} -C moh
# debug helper scripts installed in /var/lib/asterisk/scripts: explicit python3
sed -i '1s|^#!/usr/bin/env python$|#!/usr/bin/python3|' contrib/scripts/*.py

%build
%configure --libdir=%{_libdir} --with-pjproject-bundled --with-jansson-bundled=no \
    --with-externals-cache=$PWD/externals-cache
%make_build menuselect.makeopts NOISY_BUILD=1
menuselect/menuselect --disable BUILD_NATIVE --enable app_confbridge --enable app_mixmonitor \
    --enable res_fax --enable res_fax_spandsp --enable cdr_adaptive_odbc --enable res_odbc \
    --enable func_odbc \
    --disable-category MENUSELECT_CORE_SOUNDS --disable-category MENUSELECT_MOH \
    --disable-category MENUSELECT_EXTRA_SOUNDS menuselect.makeopts
# the reference selection is now in menuselect.makeopts; sounds come from the subpackages
%make_build NOISY_BUILD=1 OPTIMIZE= DEBUG=

%install
make install DESTDIR=%{buildroot} NOISY_BUILD=1
make install-headers DESTDIR=%{buildroot} NOISY_BUILD=1
make samples DESTDIR=%{buildroot} NOISY_BUILD=1

# configuration: the startup set stays in /etc/asterisk, every sample goes to the docs
install -d %{buildroot}%{_docdir}/%{name}/samples
# documents installed by path: a relative %%doc would empty the directory that holds the samples
install -p -m 0644 README.md CHANGES.md CREDITS %{buildroot}%{_docdir}/%{name}/
for f in %{buildroot}%{astetcdir}/*; do
    case " %{startup_configs} " in
        *" $(basename "$f") "*) ;;
        *) mv "$f" %{buildroot}%{_docdir}/%{name}/samples/ ;;
    esac
done
# make samples also creates a demo mailbox 1234 in context default; tlaniaPBX manages voicemail
rm -rf %{buildroot}%{astspooldir}/voicemail/default

# sounds and music on hold, where make install puts them (ASTDATADIR = /var/lib/asterisk)
install -d %{buildroot}%{astvarlibdir}/sounds/en %{buildroot}%{astvarlibdir}/sounds/es \
    %{buildroot}%{astvarlibdir}/moh
cp -a sounds-en/. %{buildroot}%{astvarlibdir}/sounds/en/
cp -a sounds-es/. %{buildroot}%{astvarlibdir}/sounds/es/
cp -a moh/. %{buildroot}%{astvarlibdir}/moh/

install -D -p -m 0644 %{SOURCE10} %{buildroot}%{_unitdir}/asterisk.service
install -D -p -m 0644 %{SOURCE11} %{buildroot}%{_sysusersdir}/asterisk.conf
install -D -p -m 0644 %{SOURCE12} %{buildroot}%{_tmpfilesdir}/asterisk.conf
install -D -p -m 0644 %{SOURCE13} %{buildroot}%{_sysconfdir}/logrotate.d/asterisk
# /var/run is a symlink to /run (filesystem package): the run directory is /run/asterisk
rm -rf %{buildroot}%{_localstatedir}/run
install -d %{buildroot}/run/asterisk %{buildroot}%{_localstatedir}/cache/asterisk

# no static archives or libtool files
find %{buildroot} -name '*.a' -delete -o -name '*.la' -delete

# add asterisk to group apache (as on the reference server) only when httpd created the group:
# httpd is usually installed after Asterisk, so the trigger below repeats it then
%global apache_membership \
if getent group apache >/dev/null 2>&1 && getent passwd asterisk >/dev/null 2>&1; then \
    id -nG asterisk | tr ' ' '\\n' | grep -qx apache || usermod -a -G apache asterisk >/dev/null 2>&1 || : \
fi

%pre
# create asterisk before the files are unpacked, so that their asterisk ownership applies
# (the sysusers.d file alone is only processed by systemd's file trigger, after the unpack);
# uid/gid 990 when free, otherwise the next free system id
%sysusers_create_compat %{SOURCE11}

%post
%systemd_post asterisk.service
%tmpfiles_create asterisk.conf
%{apache_membership}
# SELinux labels (install-el10/02-asterisk.md and selinux.md): rpm labels the files it
# installs, restorecon also fixes what an earlier source install or install_amp left there
if [ -x /usr/sbin/selinuxenabled ] && /usr/sbin/selinuxenabled; then
    /usr/sbin/restorecon -R %{astetcdir} %{astvarlibdir} %{astspooldir} %{astlogdir} \
        %{astlibdir} /usr/sbin/asterisk %{_sysconfdir}/logrotate.d/asterisk /run/asterisk \
        >/dev/null 2>&1 || :
fi

%triggerin -- httpd-filesystem
%{apache_membership}

%preun
%systemd_preun asterisk.service

%postun
%systemd_postun_with_restart asterisk.service

%files
%license LICENSE COPYING
%doc %{_docdir}/%{name}
%{_sbindir}/asterisk
%{_sbindir}/rasterisk
%{_sbindir}/astcanary
%{_sbindir}/astgenkey
%{_sbindir}/astversion
%{_sbindir}/autosupport
%{_sbindir}/safe_asterisk
%{_libdir}/libasteriskssl.so.*
%{_libdir}/libasteriskpj.so.*
%attr(-,asterisk,asterisk) %{astlibdir}
%{_mandir}/man8/*
%{_unitdir}/asterisk.service
%{_sysusersdir}/asterisk.conf
%{_tmpfilesdir}/asterisk.conf
%config %attr(0644,root,root) %{_sysconfdir}/logrotate.d/asterisk
%dir %attr(0775,asterisk,asterisk) %{astetcdir}
%config(noreplace) %attr(0664,asterisk,asterisk) %{astetcdir}/asterisk.conf
%config(noreplace) %attr(0664,asterisk,asterisk) %{astetcdir}/modules.conf
%config(noreplace) %attr(0664,asterisk,asterisk) %{astetcdir}/logger.conf
%dir %attr(0775,asterisk,asterisk) %{astvarlibdir}
%attr(-,asterisk,asterisk) %{astvarlibdir}/agi-bin
%attr(-,asterisk,asterisk) %{astvarlibdir}/documentation
%attr(-,asterisk,asterisk) %{astvarlibdir}/firmware
%attr(-,asterisk,asterisk) %{astvarlibdir}/images
%attr(-,asterisk,asterisk) %{astvarlibdir}/keys
%attr(-,asterisk,asterisk) %{astvarlibdir}/phoneprov
%attr(-,asterisk,asterisk) %{astvarlibdir}/rest-api
%attr(-,asterisk,asterisk) %{astvarlibdir}/scripts
%attr(-,asterisk,asterisk) %{astvarlibdir}/static-http
%attr(-,asterisk,asterisk) %{astvarlibdir}/third-party
%dir %attr(0775,asterisk,asterisk) %{astvarlibdir}/sounds
%dir %attr(0775,asterisk,asterisk) %{astspooldir}
%attr(-,asterisk,asterisk) %{astspooldir}/*
%dir %attr(0775,asterisk,asterisk) %{astlogdir}
%attr(-,asterisk,asterisk) %{astlogdir}/*
%dir %attr(0775,asterisk,asterisk) %{_localstatedir}/cache/asterisk
%ghost %dir %attr(0755,asterisk,asterisk) /run/asterisk

%files devel
%{_includedir}/asterisk.h
%{_includedir}/asterisk
%{_libdir}/libasteriskssl.so
%{_libdir}/libasteriskpj.so

%files sounds-core-en
%license sounds-en/LICENSE-asterisk-core-en-%{core_sounds_version}
%attr(-,asterisk,asterisk) %{astvarlibdir}/sounds/en

%files sounds-core-es
%license sounds-es/LICENSE-asterisk-core-es-%{core_sounds_version}
%attr(-,asterisk,asterisk) %{astvarlibdir}/sounds/es

%files moh
%license moh/LICENSE-asterisk-moh-opsound-wav
%attr(-,asterisk,asterisk) %{astvarlibdir}/moh

%changelog
* Sat Nov 21 2026 Evert Daniel Romero Garrido <taniapbx@gmail.com> - 24.0.0-3
- /etc/logrotate.d/asterisk is %config, not noreplace: over the unowned copy of
  a source install it was written as .rpmnew and logrotate kept failing.

* Sat Nov 21 2026 Evert Daniel Romero Garrido <taniapbx@gmail.com> - 24.0.0-2
- sounds-core-en, sounds-core-es and moh Require(pre) the main package, whose
  %pre creates the asterisk user: in one transaction they were installed first
  and their files ended up root-owned.

* Sat Nov 21 2026 Evert <taniapbx@gmail.com> - 24.0.0-1
- First Tlania package of Asterisk 24.0.0 with bundled pjproject 2.17, built like the
  reference server (T2.1); sounds en/es GSM and music on hold WAV as noarch subpackages
