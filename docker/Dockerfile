# =========================================================
# STAGE 1: Base image for the Agent runtime
# =========================================================
FROM ubuntu:26.04 AS my-agent-runtime

# Fail a RUN step if any command in a pipeline fails.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Install required packages for extensions
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    fd-find \
    git \
    jq \
    nodejs \
    npm \
    openssh-client \
    python3 \
    python3-pip \
    ripgrep \
    unzip \
    wget \
    zip \
    && ln -s /usr/bin/fdfind /usr/local/bin/fd \
    && python3 -m pip install --no-cache-dir --break-system-packages uv \
    && rm -rf /var/lib/apt/lists/* \
    && uv --version \
    && node --version \
    && npm --version

ENV PIP_CACHE_DIR=/home/agent/.cache/pip
ENV UV_CACHE_DIR=/home/agent/.cache/uv

# Convention for arbitrary UID containers:
# 1. Base unprivileged user (10001) with dedicated workspace under $HOME
# 2. Allow any arbitrary runtime host UID to write temporary state to $HOME
ARG USER_ID=10001
ARG GROUP_ID=10001
ENV HOME=/home/agent

RUN groupadd --gid ${GROUP_ID} agent \
    && useradd --uid ${USER_ID} --gid ${GROUP_ID} --create-home --shell /bin/bash agent \
    && mkdir -p /home/agent/workspace \
    && chmod 777 /home/agent /home/agent/workspace

WORKDIR /home/agent/workspace

# =========================================================
# STAGE 2: Build the GitHub Copilot CLI image
# =========================================================
FROM my-agent-runtime AS my-ghc-cli
ARG AGENT_REFRESH_DATE=manual
# Install system-wide to /usr/local/bin so ANY runtime UID can execute it
RUN echo "Refreshing agent CLI layer at $AGENT_REFRESH_DATE" \
    && NPM_CONFIG_CACHE=/tmp/npm-cache \
       npm install --global --no-fund --no-audit @github/copilot \
    && rm -rf /tmp/npm-cache
USER agent
ENTRYPOINT ["copilot"]

# =========================================================
# STAGE 3: Build the Claude CLI image
# =========================================================
FROM my-agent-runtime AS my-claude-cli
ARG AGENT_REFRESH_DATE=manual
RUN echo "Refreshing agent CLI layer at $AGENT_REFRESH_DATE" \
    && NPM_CONFIG_CACHE=/tmp/npm-cache \
       npm install --global --no-fund --no-audit @anthropic-ai/claude-code \
    && rm -rf /tmp/npm-cache
USER agent
ENTRYPOINT ["claude"]

# =========================================================
# STAGE 4: Build the Pi coding agent image
# =========================================================
FROM my-agent-runtime AS my-pi-cli
ARG AGENT_REFRESH_DATE=manual
RUN echo "Refreshing agent CLI layer at $AGENT_REFRESH_DATE" \
    && NPM_CONFIG_CACHE=/tmp/npm-cache \
       npm install --global --ignore-scripts --no-fund --no-audit @earendil-works/pi-coding-agent \
    && pi --version \
    && rm -rf /tmp/npm-cache

USER agent
ENTRYPOINT ["pi"]