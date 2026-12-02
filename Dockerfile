FROM maven:3.9.9-eclipse-temurin-21@sha256:3a4ab3276a087bf276f79cae96b1af04f53731bec53fb2e651aca79e4b10211e AS build
WORKDIR /app
COPY pom.xml .
COPY certs certs
COPY src src
RUN set -eux; \
    cert_dir="/app/certs"; \
    cert_files="$(find "$cert_dir" -maxdepth 1 -type f \( -name '*.crt' -o -name '*.cer' -o -name '*.pem' \) 2>/dev/null || true)"; \
    if [ -n "$cert_files" ]; then \
      echo "Installing extra CA certificates from $cert_dir"; \
      mkdir -p /usr/local/share/ca-certificates/extra; \
      for f in $cert_files; do cp "$f" /usr/local/share/ca-certificates/extra/; done; \
      if command -v update-ca-certificates >/dev/null 2>&1; then update-ca-certificates; fi; \
      if command -v keytool >/dev/null 2>&1; then \
        for f in $cert_files; do \
          alias="extra-$(basename "$f" | tr '. ' '__' | tr -cd 'A-Za-z0-9_-')"; \
          keytool -importcert -noprompt -trustcacerts -storepass changeit -keystore "$JAVA_HOME/lib/security/cacerts" -alias "$alias" -file "$f"; \
        done; \
      fi; \
    fi
RUN mvn -B -ntp package
FROM eclipse-temurin:21-jre@sha256:18bb4a91a3dea3f03ee31d3755af34dfb40f904fc77ab56cdc2f092e32fff9c2 AS runtime
WORKDIR /app
COPY --from=build /app/target/oidf-demo-0.1.0.jar app.jar
COPY trustor /usr/local/bin/trustor
RUN chmod +x /usr/local/bin/trustor
USER 10001
ENTRYPOINT ["java","-jar","/app/app.jar"]

FROM runtime AS trustor
USER root
RUN --mount=type=bind,source=certs,target=/run/build-certs \
    set -eu; \
    work_dir="$(mktemp -d)"; \
    chmod 755 "$work_dir"; \
    ca_bundle="$work_dir/ca-certificates.crt"; \
    cp /etc/ssl/certs/ca-certificates.crt "$ca_bundle"; \
    for cert in /run/build-certs/*.crt /run/build-certs/*.cer /run/build-certs/*.pem; do \
      [ -f "$cert" ] || continue; \
      cat "$cert" >> "$ca_bundle"; \
      printf '\n' >> "$ca_bundle"; \
    done; \
    apt-get -o Acquire::https::CaInfo="$ca_bundle" update; \
    DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::https::CaInfo="$ca_bundle" install -y --no-install-recommends jq; \
    rm -rf /var/lib/apt/lists/*; \
    cd "$work_dir"; \
    curl -fsSL --cacert "$ca_bundle" -o jwt-linux.tar.gz \
      https://github.com/mike-engel/jwt-cli/releases/download/6.2.0/jwt-linux.tar.gz; \
    printf '%s  %s\n' a7bdea2f9f53495e94bdd34048d2cb6cee2137220cf1818f8510f569ad5c7171 jwt-linux.tar.gz | sha256sum -c -; \
    tar -xzf jwt-linux.tar.gz -C /usr/local/bin jwt; \
    cd /; \
    rm -rf "$work_dir"
USER 10001

FROM runtime AS server
