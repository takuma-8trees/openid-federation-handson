# Third-party components and provenance

- Nimbus OAuth 2.0 / OpenID Connect SDK 11.38.2: Apache License 2.0. https://connect2id.com/products/nimbus-oauth-openid-connect-sdk
- Nimbus JOSE + JWT and transitive dependencies are resolved by Maven. Their upstream license/notice files remain in their distributed JARs; the shaded application JAR is a build artifact, not committed here.
- JUnit Jupiter 5.11.4: test dependency, Eclipse Public License 2.0. Not included as an application dependency.
- Eclipse Temurin / Maven container images: upstream software and licenses apply. Images are built/pulled by the reader, not republished by this repository.
- jwt-cli 6.2.0: the Trustor build downloads the official Linux binary and checks its SHA-256. https://github.com/mike-engel/jwt-cli/releases/tag/6.2.0
- jq: the Trustor build installs the Ubuntu package. The upstream code is MIT-licensed. https://jqlang.org/

Design reference: user-supplied `ai-sdp-cross-ecosystem-trust-codex-crud-federation-trust.zip`, particularly `agentic-mesh/FEDERATION.md`, the offline material generator and Nimbus validation extension. This repository implements an independent minimal teaching implementation. It does not redistribute the original project, its secrets, or its Keycloak extensions.

The normative reference is OpenID Federation 1.0 Final, not the behavior of a third-party implementation. This teaching subset is not a certification or a claim of full specification conformance.
