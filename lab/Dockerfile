FROM ubuntu:24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       bash ca-certificates coreutils procps psmisc iproute2 net-tools curl \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -s /bin/bash agentuser

WORKDIR /lab
COPY . /lab
RUN chmod +x /lab/scripts/*.sh || true \
    && chown -R agentuser:agentuser /lab

USER agentuser
ENV AGENT_HOME=/lab/work/agent-home
ENV AGENT_PORT=15034
ENV AGENT_UPLOAD_DIR=/lab/work/agent-home/upload_files
ENV AGENT_KEY_PATH=/lab/work/agent-home/api_keys
ENV AGENT_LOG_DIR=/lab/work/agent-home/logs
ENV MEMORY_LIMIT=256
ENV CPU_MAX_OCCUPY=80
ENV MULTI_THREAD_ENABLE=true

CMD ["/bin/bash"]

