# Shopping

An offline-first shopping list for families that learns the order in which you buy
things in each shop and sorts the list accordingly.

- `backend/`: Rust (Axum, Postgres), a command-sourcing sync server
- `frontend/`: Flutter app (Android, iOS, web)
- `contracts/`: the protobuf sync protocol shared by both

## Running it

Requires Docker, Rust, Flutter, `protoc` and [Task](https://taskfile.dev).

```sh
task be:up     # Postgres + Mailpit in Docker, backend on :3000 (config/dev.yaml)
task fe:up     # Flutter web dev server on :8080
task test      # backend, Flutter unit and end-to-end tests
task lint      # formatting, clippy, cargo-deny and the Dart analyzer
task security  # advisories, secrets, no Google code or requests (needs osv-scanner, gitleaks)
```

For your own deployment, start from `backend/config/prod.yaml` and fill in every
`CHANGE_ME`. `backend/Dockerfile` builds the server image
(`docker build -f backend/Dockerfile .` from the repository root), and `task fe:web:build`
builds the web app without loading anything from Google's CDNs.

Running a public instance in Germany (or the EU) needs your own Impressum and privacy
policy; link them per language via `legal.imprint_urls` and `legal.privacy_urls` (the app
falls back to English, then to any page listed). `docs/legal/` has templates to fill in for your instance: an
Impressum, a privacy policy in German and English based on what the software stores, and
an Art. 30 GDPR record.

## License

Licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))
- MIT license ([LICENSE-MIT](LICENSE-MIT))

at your option.

The bundled Prata font (`frontend/assets/fonts`) is licensed under the SIL Open Font
License 1.1 ([OFL.txt](frontend/assets/fonts/OFL.txt)). Third-party dependencies keep
their own licenses; the app lists them under Settings → About → View licenses.

### Contribution

Unless you explicitly state otherwise, any contribution intentionally submitted for
inclusion in the work by you, as defined in the Apache-2.0 license, shall be dual
licensed as above, without any additional terms or conditions.
