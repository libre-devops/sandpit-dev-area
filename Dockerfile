FROM ghcr.io/astral-sh/uv:0.7.15 AS uv

FROM ubuntu:24.04

COPY --from=uv /uv /uvx /usr/local/bin/

LABEL org.opencontainers.image.title=ubuntu-base
LABEL org.opencontainers.image.source=https://github.com/libre-devops/sandpit-dev-area

ARG NORMAL_USER=base
ARG DEBIAN_FRONTEND=noninteractive
ARG TARGETARCH="linux-x64"

ENV VIRTUAL_ENV=/opt/venv
ENV NORMAL_USER=${NORMAL_USER}
ENV DEBIAN_FRONTEND=noninteractive
ENV TARGETARCH=${TARGETARCH}
ENV HOME=/home/${NORMAL_USER}

#Set path vars
ENV PATH="$VIRTUAL_ENV/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:\
/home/linuxbrew/.linuxbrew/bin:/opt/bin:\
/home/${NORMAL_USER}/.local/bin:/home/${NORMAL_USER}/.tenv/bin"
ENV PATHVAR="PATH=${PATH}"
ENV PIP_BREAK_SYSTEM_PACKAGES=1

USER root

RUN useradd -ms /bin/bash $NORMAL_USER && \
    apt-get update && \
    apt-get install -y curl ca-certificates gcc git gpg jq lsb-release nano python3-full python3-venv pipx sudo && \
    pipx ensurepath && \
    rm -rf /var/lib/apt/lists/* && \
    printenv PATH > /etc/environment

RUN chown -R ${NORMAL_USER}:${NORMAL_USER} /opt && \
    chown -R ${NORMAL_USER}:${NORMAL_USER} /home/${NORMAL_USER}

RUN curl -sSLO https://packages.microsoft.com/config/ubuntu/$(grep -oP '(?<=^DISTRIB_RELEASE=).+' /etc/lsb-release | tr -d '"')/packages-microsoft-prod.deb && \
    dpkg -i packages-microsoft-prod.deb && \
    rm -f packages-microsoft-prod.deb && \
    apt-get update && \
    apt-get install -y powershell && \
    ln -s /usr/bin/pwsh /usr/bin/powershell

USER ${NORMAL_USER}
WORKDIR /home/${NORMAL_USER}

COPY PowerShellModules /home/${NORMAL_USER}/PowerShellModules
COPY Run-PythonStuff.ps1 /home/${NORMAL_USER}/Run-PythonStuff.ps1
COPY requirements.txt /home/${NORMAL_USER}/requirements.txt