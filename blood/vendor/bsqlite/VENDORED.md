# Vendored bsqlite

Copied from `pkg/bsqlite` in https://github.com/anomalyco/blood at
`9656bf0e859ccb327d1ee5c33dd5bf952d0731af` (MIT, see `LICENSE`), without its tests, `compat/`,
`oracle/` and `cabi/`.

`nalanda.patch` is the only source change. It lets one trigger `CASE` hold several
`WHEN ... THEN RAISE(...)` arms. Six of calibre's triggers use that form, and without it bsqlite
refuses to open a calibre library for writing. Return to the upstream package once it supports this.
