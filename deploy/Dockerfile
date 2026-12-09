# The estate console: the Flutter web build on the cells' nginx base (nginx-unprivileged, uid 1000).
# CI builds it (.github/workflows/console.yml: ci/build_web.sh, then buildkitd with the repository root as
# context) and promotes the digest into quantlay-infra platform/quantlay-ops/kustomization.yaml; it is
# never built by hand.
# The nginx server block comes from the ConfigMap (estate-console-nginx) at run time.
FROM registry.local:5000/quantlay/web-base@sha256:46a9de599a09271c480bb7816fb76cf7592234def54bd9fbd49f1084e447209c
COPY --chown=1000:1000 build/web/ /usr/share/nginx/html/
ARG REVISION=unknown
LABEL org.opencontainers.image.title="estate-console" org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.source="https://github.com/lcoleman0422/estate-dashboard"
