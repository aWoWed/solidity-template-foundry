FROM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391 AS fetch
RUN apt-get update && \
    apt-get install -y --no-install-recommends unzip && \
    rm -rf /var/lib/apt/lists/*
WORKDIR /dl
ADD --checksum=sha256:577ba5548f74748c7e75bd324a98084b8812b1a34001b5c9527c832975ad06bc \
    https://github.com/foundry-rs/foundry/releases/download/v1.10.1/foundry_v1.10.1_linux_amd64.tar.gz foundry.tar.gz
ADD --checksum=sha256:0bc2e0afabc7791518b20545e54bc5dec8c401b4063ce4b5060133a73210f8ee \
    https://github.com/astral-sh/uv/releases/download/0.13.12/uv-x86_64-unknown-linux-gnu.tar.gz uv.tar.gz
ADD --checksum=sha256:a77a90501dd6269e12807156e9d409b160ce0c87fbb36fe323a896a4fb7a2d1d \
    https://github.com/crytic/echidna/releases/download/v2.4.0/echidna-2.4.0-x86_64-linux.tar.gz echidna.tar.gz
# Same Bitwuzla as Echidna's own image, so bump it together with Echidna.
ADD --checksum=sha256:aa09f2b45f96695f9f755e8371c1b362915a870cc0f3bc3585ed7e236e088b7b \
    https://github.com/bitwuzla/bitwuzla/releases/download/0.8.2/Bitwuzla-Linux-x86_64-static.zip bitwuzla.zip
ADD --checksum=sha256:ddfe1517ae9028ef9fc331b00f5a6a9d5406f3fcd11a715d60c6b6fb3e4546d3 \
    https://github.com/crytic/medusa/releases/download/v1.5.1/medusa-linux-x64.tar.gz medusa.tar.gz
RUN mkdir /uv /out && \
    tar -xzf uv.tar.gz --strip-components=1 -C /uv uv-x86_64-unknown-linux-gnu/uv uv-x86_64-unknown-linux-gnu/uvx && \
    tar -xzf foundry.tar.gz -C /out forge cast anvil chisel && \
    tar -xzf echidna.tar.gz -C /out echidna && \
    tar -xzf medusa.tar.gz -C /out medusa && \
    unzip -j bitwuzla.zip '*/bin/bitwuzla' -d /out && \
    chmod 0755 /uv/* /out/*

FROM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391 AS tools
RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates git && \
    rm -rf /var/lib/apt/lists/*
# The repo is bind-mounted and owned by another uid, so git would call it dubious.
RUN git config --system --add safe.directory '*'
# The other binaries go in after the venv, so bumping one doesn't reinstall the Python tools.
COPY --from=fetch /uv/ /usr/local/bin/
ENV UV_PYTHON_INSTALL_DIR=/opt/uv/python PATH=/opt/tools/bin:$PATH
RUN --mount=type=bind,source=requirements/tools.txt,target=/tmp/tools.txt \
    uv python install 3.13 && \
    uv venv --python 3.13 /opt/tools && \
    uv pip install --no-cache --python /opt/tools --require-hashes --no-build -r /tmp/tools.txt && \
    chmod -R a+rX /opt/uv /opt/tools
COPY --from=fetch /out/ /usr/local/bin/
ADD --chmod=755 --checksum=sha256:b8b0642d46838575d3177628b685564b52f51f2aee546cb4dce781951d23c666 \
    https://binaries.soliditylang.org/linux-amd64/solc-linux-amd64-v0.8.39%2Bcommit.ce47f2c8 /usr/local/bin/solc-0.8.39
# compose.yaml sets HOME to /tmp. Without this link forge downloads solc on every run.
RUN mkdir -p /tmp/.svm/0.8.39 && \
    ln -s /usr/local/bin/solc-0.8.39 /tmp/.svm/0.8.39/solc-0.8.39 && \
    chmod -R a+rwX /tmp/.svm
COPY --chmod=755 scripts/echidna/echidna_verify.py /usr/local/bin/echidna-verify

FROM tools AS dev
# The ssh and gpg clients use the agents the editor forwards. sudo lets you install extras.
RUN apt-get update && \
    apt-get install -y --no-install-recommends gnupg openssh-client sudo && \
    rm -rf /var/lib/apt/lists/* && \
    echo 'ubuntu ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/ubuntu && \
    ln -s /tmp/.svm /home/ubuntu/.svm
USER ubuntu

FROM fetch AS java
ADD --checksum=sha256:18f44fab9065217f3ba61d0eef8a7b5f3c3713aa7293001b0d4ac10ede3850f0 \
    https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13.1%2B2/OpenJDK21U-jre_x64_linux_hotspot_21.0.13.1_2.tar.gz java.tar.gz
RUN mkdir /opt/java && tar -xzf java.tar.gz --strip-components=1 -C /opt/java

FROM tools AS certora
RUN --mount=type=bind,source=requirements/certora.txt,target=/tmp/certora.txt \
    uv venv --python 3.13 /opt/certora && \
    uv pip install --no-cache --python /opt/certora --require-hashes --no-build -r /tmp/certora.txt && \
    chmod -R a+rX /opt/certora
# The JRE goes in after the install, so a JRE bump doesn't reinstall certora-cli.
COPY --from=java /opt/java /opt/java
ENV JAVA_HOME=/opt/java PATH=/opt/certora/bin:/opt/java/bin:$PATH
