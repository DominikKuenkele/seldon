# Seldon

An offline-first shopping list for families that learns the order in which you buy
things in each shop and sorts the list accordingly.

- `backend/`: Rust (Axum, Postgres), a command-sourcing sync server
- `frontend/`: Flutter app (Android and web)
- `contracts/`: the protobuf sync protocol shared by both

## Running it

Requires Docker, Rust, Flutter, `protoc` and [Task](https://taskfile.dev).

```sh
task map:setup # once: the dev map's tiles (about 60 MB)
task deps:up   # dev containers: the proxy on :8000, the map, Postgres, Mailpit, Authentik, Grafana stack (deps:reset wipes them)
task be:up     # backend on :3000 (config/dev.yaml), under /api through the proxy
task fe:web:up # Flutter web dev server, opened on http://localhost:8000 (fe:up for Android)
task check     # everything before a commit: lint, all tests, security (alias: pc)
task test      # backend, Flutter unit and end-to-end tests
task lint      # formatting, clippy, cargo-deny and the Dart analyzer
task security  # advisories, secrets, no Google code or requests (needs osv-scanner, gitleaks)
```

For your own deployment, start from `backend/config/prod.yaml` and fill in every
`CHANGE_ME`; `SELDON__SECTION__KEY` environment variables override single values, e.g.
secrets. `backend/Dockerfile` builds the server image
(`docker build -f backend/Dockerfile .` from the repository root), `frontend/Dockerfile`
the web app, served by nginx without loading anything from Google's CDNs, and
`map/Dockerfile` the map's fonts and icons. The tiles come from a
[pmtiles](https://docs.protomaps.com/pmtiles/) server. Put all of it behind one host, as
`backend/proxy/routes.yaml` does: `/api/` and `/.well-known/` to the backend, `/map/` to
the map image, `/tiles/` (prefix stripped) to pmtiles, everything else to the web app.

Running a public instance in Germany (or the EU) needs an Impressum and a privacy policy.
Fill in `legal.operator` in your config and the backend serves both, generated from your
details and from what the software actually stores (`/legal/imprint`, `/legal/privacy`, in
German and English); the app links to them. `seldon --config-file <file> --legal-record`
prints your record of processing activities (Art. 30 GDPR). Have the texts checked for your
setup; if you have your own pages, link them via `legal.imprint_urls` and
`legal.privacy_urls` instead.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))
- MIT license ([LICENSE-MIT](LICENSE-MIT))

at your option.

The bundled Prata font (`frontend/assets/fonts`) is licensed under the SIL Open Font
License 1.1 ([OFL.txt](frontend/assets/fonts/OFL.txt)), as are the map's Noto Sans glyphs
([map/assets/fonts/OFL.txt](map/assets/fonts/OFL.txt)); its icons are MIT
([map/assets/sprites/LICENSE.md](map/assets/sprites/LICENSE.md)). Third-party dependencies keep
their own licenses; the app lists them under Settings → About → View licenses.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted for
inclusion in the work by you, as defined in the Apache-2.0 license, shall be dual
licensed as above, without any additional terms or conditions.
