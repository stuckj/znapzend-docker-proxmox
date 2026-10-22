
##### Builder image
ARG DEBIAN_VERSION=buster
FROM docker.io/library/debian:${DEBIAN_VERSION} as builder
ARG DEBIAN_VERSION

# EOL Debian releases are only available from archive.debian.org.
RUN \
  case "${DEBIAN_VERSION}" in buster|bullseye) \
    sed -i -e "s#deb.debian.org#archive.debian.org#; s#security.debian.org#archive.debian.org#" /etc/apt/sources.list;; \
  esac

RUN \
  apt update && apt install -y \
  curl \
  autoconf \
  automake \
  make \
  perl \
  git \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /usr/local/src

RUN \
  git clone https://github.com/oetiker/znapzend.git .

RUN \
  git checkout tags/v0.21.2 -b v0.21.2

RUN \
  ./bootstrap.sh && \
  ./configure --prefix=/opt/znapzend && \
  make && \
  make install

##### Runtime image
FROM docker.io/library/debian:${DEBIAN_VERSION} as runtime
ARG DEBIAN_VERSION=buster
#ARG ZFSUTILS_VERSION=0.8.5-pve1
ARG ZFSUTILS_VERSION
ARG PROXMOX_GPG_FILE=proxmox-ve-release-6.x.gpg
#ARG PROXMOX_GPG_FILE=proxmox-release-${DEBIAN_VERSION}.gpg
ARG PROXMOX_GPG_URL=http://download.proxmox.com/debian/${PROXMOX_GPG_FILE}

# Point EOL Debian releases at archive.debian.org, and add the debian contrib repos. Needed for zfs.
RUN \
  case "${DEBIAN_VERSION}" in buster|bullseye) \
    sed -i -e "s#deb.debian.org#archive.debian.org#; s#security.debian.org#archive.debian.org#" /etc/apt/sources.list;; \
  esac; \
  if [ -f /etc/apt/sources.list ]; then \
    mv /etc/apt/sources.list /etc/apt/sources.list.bak \
    && cat /etc/apt/sources.list.bak | sed -e "s/main$/main contrib/" > /etc/apt/sources.list; \
  else \
    mv /etc/apt/sources.list.d/debian.sources /etc/apt/sources.list.d/debian.sources.bak \
    && cat /etc/apt/sources.list.d/debian.sources.bak | sed -e "s/main$/main contrib/" > /etc/apt/sources.list.d/debian.sources; \
  fi

RUN set -eux; \
    # Base tools
    apt update; \
    apt install -y --no-install-recommends \
        wget \
        gnupg \
        ca-certificates; \
    \
    # Install the Proxmox repo key without apt-key (works from buster through trixie)
    mkdir -p /usr/share/keyrings; \
    wget -O /usr/share/keyrings/proxmox-archive-keyring.gpg "${PROXMOX_GPG_URL}"; \
    \
    # Add the Proxmox repo, bound to that key
    echo "deb [signed-by=/usr/share/keyrings/proxmox-archive-keyring.gpg] \
http://download.proxmox.com/debian/pve ${DEBIAN_VERSION} pve-no-subscription" \
        > /etc/apt/sources.list.d/pve-no-subscription.list; \
    \
    # Then install everything we need to run the container
    apt update; \
    apt install -y \
        $([ -z "${ZFSUTILS_VERSION}" ] && echo "zfsutils-linux" || echo "zfsutils-linux=${ZFSUTILS_VERSION}") \
        zfs-dkms- \
        nano \
        vim \
        perl \
        ssh \
        mbuffer; \
    \
    # Clean up
    rm -rf /var/lib/apt/lists/*

RUN \
  ln -s /dev/stdout /var/log/syslog

COPY --from=builder /opt/znapzend/ /opt/znapzend

RUN \
  ln -s /opt/znapzend/bin/znapzend /usr/bin/znapzend && \
  ln -s /opt/znapzend/bin/znapzendzetup /usr/bin/znapzendzetup && \
  ln -s /opt/znapzend/bin/znapzendztatz /usr/bin/znapzendztatz

ENTRYPOINT [ "/bin/bash", "-c" ]
CMD [ "znapzend --logto=/dev/stdout" ]

##### Tests
#FROM builder as test
#
#RUN \
#  ./test.sh
