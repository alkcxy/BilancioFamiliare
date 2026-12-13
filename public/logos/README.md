# Bank logos

Drop bank/card logos here as `.svg` (or `.png`) files, named exactly as referenced by
`app/frontend/utils/bankLogo.ts`, e.g. `unicredit.svg`, `intesa-sanpaolo.svg`,
`revolut.svg`. Files in `public/` are served statically at `/logos/<file>.svg`.

- A missing file never breaks the UI: `AccountsList` falls back to a generic
  Bootstrap icon (`bi-bank` / `bi-credit-card` / `bi-cash`, based on the
  account `kind`) when the logo cannot be loaded.
- Suggested free source: the `gilbarbara/logos` collection on jsdelivr
  (`https://cdn.jsdelivr.net/gh/gilbarbara/logos/logos/<name>.svg`) or each
  bank's own press kit; check the trademark terms before committing a logo.
