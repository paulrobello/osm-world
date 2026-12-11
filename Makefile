# Maintainer-specific run targets (absolute cache paths + local cache hashes)
# live in the gitignored Makefile.local instead of the committed Makefile.
-include Makefile.local

build:
	cargo build

release:
	cargo build --release

run:
	cargo run

run-release:
	cargo run --release

# Launch via a throwaway macOS .app bundle so keyboard/mouse focus works,
# including from inside tmux (raw binaries never become the key window there).
run-app:
	./scripts/run-app.sh

web-install:
	cd web && bun install

web-dev:
	cd web && bun run dev

web-build:
	cd web && bun run build

# Web lint + typecheck + tests. Mirror of the Rust `checkall` for the web tree.
# Pre-commit hook runs this on `web/**` changes (see .pre-commit-config.yaml).
web-lint:
	cd web && bun run lint

web-typecheck:
	cd web && bun run typecheck

web-test:
	cd web && bun test

web-checkall: web-lint web-typecheck web-test

serve:
	cargo run -- --serve --host 127.0.0.1 --port 3030

dev:
	@bash -c 'set -euo pipefail; \
	TMP_DIR=$$(mktemp -d); API_STATUS="$$TMP_DIR/api.status"; WEB_STATUS="$$TMP_DIR/web.status"; \
	API_PID=""; WEB_PID=""; \
	cleanup() { \
		if [ -n "$$WEB_PID" ]; then kill "$$WEB_PID" 2>/dev/null || true; wait "$$WEB_PID" 2>/dev/null || true; fi; \
		if [ -n "$$API_PID" ]; then kill "$$API_PID" 2>/dev/null || true; wait "$$API_PID" 2>/dev/null || true; fi; \
		rm -rf "$$TMP_DIR"; \
	}; \
	trap cleanup EXIT INT TERM; \
	(set +e; cargo run -- --serve --host 127.0.0.1 --port 3030; STATUS=$$?; echo "$$STATUS" > "$$API_STATUS"; exit "$$STATUS") & \
	API_PID=$$!; \
	for _ in $$(seq 1 60); do \
		if curl -fsS http://127.0.0.1:3030/health >/dev/null 2>&1; then READY=1; break; fi; \
		if [ -f "$$API_STATUS" ]; then echo "osm-world API failed to start"; exit $$(cat "$$API_STATUS"); fi; \
		sleep 0.5; \
	done; \
	if [ "$${READY:-0}" != "1" ]; then echo "osm-world API did not become ready"; exit 1; fi; \
	(cd web && set +e; bun run dev; STATUS=$$?; echo "$$STATUS" > "$$WEB_STATUS"; exit "$$STATUS") & \
	WEB_PID=$$!; \
	while true; do \
		if [ -f "$$API_STATUS" ]; then echo "osm-world API exited"; exit $$(cat "$$API_STATUS"); fi; \
		if [ -f "$$WEB_STATUS" ]; then exit $$(cat "$$WEB_STATUS"); fi; \
		sleep 1; \
	done'

test:
	cargo test

bench:
	cargo bench

doc:
	cargo doc --no-deps --open

lint:
	cargo clippy --all-targets --all-features -- -D warnings

fmt:
	cargo fmt -- --check

typecheck:
	cargo check --all-targets

clippy-fix:
	cargo clippy --all-targets --all-features --fix --allow-dirty

fmt-fix:
	cargo fmt

security-audit:
	# The quick-xml ignores (RUSTSEC-2026-0194/0195) are gone: the lock now
	# holds only quick-xml 0.41.0 (wayland-scanner 0.31.11 moved off 0.39.4).
	# See .github/workflows/ci.yml and SEC-008.
	#
	# `cargo audit` (without --deny warnings, as here and in ci.yml) exits 0
	# while reporting four informational warnings with no fixed upgrade:
	#   - RUSTSEC-2026-0543 (chrono 0.4.45, unmaintained): direct workspace
	#     dep, also via par-osm-rust. Chrono maintenance moved to jiff; no
	#     fixed upgrade exists. Drop on a chrono -> jiff migration.
	#   - RUSTSEC-2024-0436 (paste 1.0.15, unmaintained): via the
	#     image/ravif/rav1e and pulp/exr chains behind egui's clipboard.
	#     Drop when image or ravif drops paste.
	#   - RUSTSEC-2026-0192 (ttf-parser 0.25.1, unmaintained): via
	#     owned_ttf_parser -> ab_glyph -> sctk-adwaita (winit/egui chain).
	#     Drop when egui adopts a maintained font parser.
	#   - RUSTSEC-2026-0186 (memmap2 0.5.10, unsound): transitively pinned by
	#     osmpbf 0.3.8 (latest); the direct dep is memmap2 0.9.11 (patched).
	#     Drop when osmpbf releases a 0.5.x line.
	cargo audit

checkall: fmt typecheck lint test security-audit web-checkall

clean:
	cargo clean

pre-commit:
	pre-commit run --all-files

pre-commit-update:
	pre-commit autoupdate
