# Vendored ui

Copied from `pkg/ui` in https://github.com/anomalyco/blood at the `v0.0.19` tag (MIT, see `LICENSE`), with `pkg/abi`
beside it. The sources are unchanged. Left out are the tests, examples, the Android, iOS, web, terminal, desktop and
inbox packages, `AGENTS.md`, and the manifests' test dependencies and build batches.

It is here because Blood 0.0.19 can't build `ui` as a fetched package on Linux: it refuses the package's inline assembly
(https://github.com/anomalyco/blood/issues/229) and, on Debian 13, the kernel's headers
(https://github.com/anomalyco/blood/issues/391). Return to `source: .Blood` once a release fixes both.
