FROM debian:12-slim

ARG CODE_SERVER_VERSION

# Herramientas de C y code-server. curl solo se usa para descargar y se elimina.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      build-essential gdb valgrind clangd make \
      ca-certificates curl less nano zip unzip \
 && curl -fsSLo /tmp/code-server.deb \
      "https://github.com/coder/code-server/releases/download/v${CODE_SERVER_VERSION}/code-server_${CODE_SERVER_VERSION}_amd64.deb" \
 && apt-get install -y /tmp/code-server.deb \
 && apt-get purge -y curl && apt-get autoremove -y \
 && rm -rf /var/lib/apt/lists/* /tmp/code-server.deb

# Extensiones en una ruta del sistema que el usuario no puede modificar
RUN mkdir -p /opt/code-server/extensions \
 && code-server --extensions-dir /opt/code-server/extensions --install-extension llvm-vs-code-extensions.vscode-clangd \
 && code-server --extensions-dir /opt/code-server/extensions --install-extension formulahendry.code-runner

# Usuario sin privilegios, mismo UID que en el servidor. Sin sudo.
RUN groupadd --gid 2000 lifeng \
 && useradd --uid 2000 --gid 2000 --home-dir /home/lifeng --shell /bin/bash lifeng

USER lifeng
WORKDIR /home/lifeng
EXPOSE 8080

ENTRYPOINT ["code-server", \
  "--bind-addr", "0.0.0.0:8080", \
  "--auth", "password", \
  "--user-data-dir", "/home/lifeng/.code-server", \
  "--extensions-dir", "/opt/code-server/extensions", \
  "--disable-telemetry", \
  "--disable-update-check", \
  "/home/lifeng/proyectos"]
