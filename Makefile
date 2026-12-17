# the version is taken from __version__ in the package (single source of truth),
# without the leading "v"
VERSION_FILE  = certbot_dns_porkbun/__init__.py
VERSION      := $(shell sed -n 's/^__version__ = "v\{0,1\}\([^"]*\)"$$/\1/p' $(VERSION_FILE))
RELEASE       = 1

ifeq ($(strip $(VERSION)),)
$(error could not read __version__ from $(VERSION_FILE))
endif

# system paths
RESULT_PATH   = target
RPMBUILD_PATH = ~/rpmbuild

# the recipes use bash features like &>>
SHELL         = /bin/bash

# files packed into the source archive; the spec and archive are rebuilt when they change
SOURCE_FILES  = $(shell find certbot_dns_porkbun -name '*.py') \
                pyproject.toml setup.py requirements.txt License Readme.md

#------------------------------------------------------------------------------
# COMMANDS
#------------------------------------------------------------------------------

.PHONY: all help clean package build-spec build-srpm build-rpm

all: help

help:
	@printf '\nusuage make ...\n'
	@printf '  clean        -> remove results\n'
	@printf '  package      -> package archive for deploy .tar.xz\n'
	@printf '  build-spec   -> build python3-certbot-dns-porkbun.spec\n'
	@printf '  build-srpm   -> build python3-certbot-dns-porkbun-'${VERSION}-${RELEASE}'.src.rpm\n'
	@printf '  build-rpm    -> build python3-certbot-dns-porkbun-'${VERSION}-${RELEASE}'.noarch.rpm\n'
	@printf '\nbuild dependencies (Fedora): dnf install rpm-build python3-devel pyproject-rpm-macros python3-setuptools\n'

# helper commands

clean:
	@printf '[INFO] removing '${RESULT_PATH}/'\n'
	@rm -rf python3-certbot-dns-porkbun.spec ${RESULT_PATH}/

package: ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}.tar.xz

build-spec: python3-certbot-dns-porkbun.spec

build-srpm: ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.src.rpm

build-rpm: ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.noarch.rpm


#------------------------------------------------------------------------------
# FILE GENERATORs
#------------------------------------------------------------------------------

# Runtime dependencies are generated automatically from the package metadata
# (pyproject.toml). The pkb_client dependency is not packaged in Fedora, so the
# runtime dependencies are not pulled in as build dependencies (-R) and the
# import check skips the modules that need them.
define _spec_generator
cat << EOF
%global modname certbot_dns_porkbun

Name:           python3-certbot-dns-porkbun
Version:        ${VERSION}
Release:        ${RELEASE}
Summary:        Certbot DNS Porkbun Plugin
License:        MIT
URL:            https://github.com/infinityofspace/certbot_dns_porkbun/
Source0:        %{name}-%{version}.tar.xz

BuildArch:      noarch
BuildRequires:  python3-devel

%description
Plugin for certbot to obtain certificates using a DNS TXT record for Porkbun
domains.

%prep
%autosetup -n %{modname}_v%{version}

%generate_buildrequires
%pyproject_buildrequires -R

%build
%pyproject_wheel

%install
%pyproject_install
%pyproject_save_files -l %{modname}

%check
%pyproject_check_import -e '%{modname}.cert*'

%files -f %{pyproject_files}
%doc Readme.md

%changelog
* ${CHANGELOG_DATE} infinityofspace - ${VERSION}-${RELEASE}
- Release ${VERSION}

EOF
endef
export spec_generator = $(value _spec_generator)

python3-certbot-dns-porkbun.spec: Makefile $(VERSION_FILE)
	@mkdir -p ${RESULT_PATH}/
	@printf '[INFO] generating python3-certbot-dns-porkbun.spec\n' | tee -a ${RESULT_PATH}/build.log
	@ VERSION=${VERSION} RELEASE=${RELEASE} CHANGELOG_DATE="$$(LC_ALL=C date +'%a %b %d %Y')" \
		eval "$$spec_generator" > python3-certbot-dns-porkbun.spec

${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}.tar.xz: ${SOURCE_FILES} Makefile
	@mkdir -p ${RESULT_PATH}/
	@printf '[INFO] packing python3-certbot-dns-porkbun-'${VERSION}'.tar.xz\n' | tee -a ${RESULT_PATH}/build.log
	@rm -rf ${RESULT_PATH}/certbot_dns_porkbun_v${VERSION}
	@mkdir -p ${RESULT_PATH}/certbot_dns_porkbun_v${VERSION}
	@cp --parents ${SOURCE_FILES} ${RESULT_PATH}/certbot_dns_porkbun_v${VERSION}/
	@cd ${RESULT_PATH}; tar -I "xz -T0 -9" -cf python3-certbot-dns-porkbun-${VERSION}.tar.xz certbot_dns_porkbun_v${VERSION}

${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.src.rpm: ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}.tar.xz python3-certbot-dns-porkbun.spec
	@printf '[INFO] building python3-certbot-dns-porkbun-'${VERSION}-${RELEASE}'.src.rpm\n' | tee -a ${RESULT_PATH}/build.log
	@mkdir -p ${RPMBUILD_PATH}/SOURCES/
	@cp ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}.tar.xz ${RPMBUILD_PATH}/SOURCES/
	@rpmbuild -bs python3-certbot-dns-porkbun.spec &>> ${RESULT_PATH}/build.log
	@mv ${RPMBUILD_PATH}/SRPMS/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.src.rpm ${RESULT_PATH}/

${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.noarch.rpm: ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.src.rpm
	@printf '[INFO] building python3-certbot-dns-porkbun-'${VERSION}-${RELEASE}'.noarch.rpm\n' | tee -a ${RESULT_PATH}/build.log
	@mkdir -p ${RPMBUILD_PATH}/SRPMS/
	@cp ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.src.rpm ${RPMBUILD_PATH}/SRPMS/
	@rpmbuild --rebuild ${RESULT_PATH}/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.src.rpm &>> ${RESULT_PATH}/build.log || { \
		rc=$$?; \
		if [ $$rc -eq 11 ]; then \
			printf '[ERROR] missing build dependencies, install them with:\n  sudo dnf builddep '${RPMBUILD_PATH}'/SRPMS/python3-certbot-dns-porkbun-'${VERSION}-${RELEASE}'.buildreqs.nosrc.rpm\n'; \
		else \
			printf '[ERROR] rpmbuild failed, see '${RESULT_PATH}'/build.log\n'; \
		fi; \
		exit $$rc; \
	}
	@mv ${RPMBUILD_PATH}/RPMS/noarch/python3-certbot-dns-porkbun-${VERSION}-${RELEASE}.noarch.rpm ${RESULT_PATH}/
