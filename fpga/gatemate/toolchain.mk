# Explicit preparation only; ordinary FPGA builds never download/build tools.
GATEMATE_TOOLCHAIN_DIR ?= $(PROJECT_ROOT)/fpga/gatemate/.toolchain
OSS_CAD_SUITE ?= $(GATEMATE_TOOLCHAIN_DIR)/oss-cad-suite
GATEMATE_NEXTPNR ?= $(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build/nextpnr-himbaechel
GATEMATE_TOOLCHAIN_JOBS ?= 4

GATEMATE_OSS_RELEASE := 2026-11-07
GATEMATE_OSS_ARCHIVE := oss-cad-suite-linux-x64-20261107.tgz
GATEMATE_OSS_SHA256 := 81f0f9a2fb6a4b720ea16d717dcdf031583bce224d73d2480e438207fd3c71f8
GATEMATE_NEXTPNR_COMMIT := 937c770c2a619ebc842755436b566095e7500b8f
GATEMATE_NEXTPNR_SOURCE := $(GATEMATE_TOOLCHAIN_DIR)/nextpnr-src
GATEMATE_NEXTPNR_PATCH := $(PROJECT_ROOT)/fpga/gatemate/nextpnr-related-clock-fmax.patch

.PHONY: gatemate-toolchain
gatemate-toolchain: $(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build/.prepared
	@echo 'GateMate toolchain prepared; FPGA builds reuse this executable.'

$(GATEMATE_TOOLCHAIN_DIR)/$(GATEMATE_OSS_ARCHIVE):
	mkdir -p "$(GATEMATE_TOOLCHAIN_DIR)"
	curl --fail --location --retry 2 --output "$@.part" \
	  "https://github.com/YosysHQ/oss-cad-suite-build/releases/download/$(GATEMATE_OSS_RELEASE)/$(GATEMATE_OSS_ARCHIVE)"
	@printf '%s  %s\n' '$(GATEMATE_OSS_SHA256)' "$@.part" | sha256sum --check
	mv "$@.part" "$@"

$(OSS_CAD_SUITE)/.prepared: $(GATEMATE_TOOLCHAIN_DIR)/$(GATEMATE_OSS_ARCHIVE)
	@printf '%s  %s\n' '$(GATEMATE_OSS_SHA256)' "$<" | sha256sum --check
	mkdir -p "$(OSS_CAD_SUITE)"
	tar -xzf "$<" --strip-components=1 -C "$(OSS_CAD_SUITE)"
	touch "$@"

$(GATEMATE_NEXTPNR_SOURCE)/.patched: $(GATEMATE_NEXTPNR_PATCH) $(PROJECT_ROOT)/fpga/gatemate/toolchain.mk
	mkdir -p "$(GATEMATE_NEXTPNR_SOURCE)"
	git -C "$(GATEMATE_NEXTPNR_SOURCE)" init
	git -C "$(GATEMATE_NEXTPNR_SOURCE)" fetch --depth 1 https://github.com/YosysHQ/nextpnr.git $(GATEMATE_NEXTPNR_COMMIT)
	git -C "$(GATEMATE_NEXTPNR_SOURCE)" checkout --detach --force $(GATEMATE_NEXTPNR_COMMIT)
	git -C "$(GATEMATE_NEXTPNR_SOURCE)" apply "$(GATEMATE_NEXTPNR_PATCH)"
	touch "$@"

$(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build/.prepared: $(GATEMATE_NEXTPNR_SOURCE)/.patched $(OSS_CAD_SUITE)/.prepared
	cmake -S "$(GATEMATE_NEXTPNR_SOURCE)" -B "$(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build" -G Ninja \
	  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$(OSS_CAD_SUITE)" \
	  -DARCH=himbaechel -DHIMBAECHEL_UARCH=gatemate \
	  -DBUILD_GUI=OFF -DBUILD_PYTHON=OFF -DBUILD_RUST=OFF -DBUILD_TESTS=OFF \
	  -DUSE_OPENMP=ON -DUSE_IPO=OFF -DEXTERNAL_CHIPDB=ON \
	  -DEXTERNAL_CHIPDB_ROOT="$(OSS_CAD_SUITE)/share/nextpnr" \
	  -DHIMBAECHEL_PEPPERCORN_PATH="$(OSS_CAD_SUITE)/share/nextpnr" \
	  -DHIMBAECHEL_GATEMATE_DEVICES=
	cmake --build "$(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build" --parallel $(GATEMATE_TOOLCHAIN_JOBS)
	ln -sfn "$$(realpath --relative-to="$(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build" "$(OSS_CAD_SUITE)/share/nextpnr")" "$(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build/share"
	"$(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build/nextpnr-himbaechel" --version
	"$(GATEMATE_TOOLCHAIN_DIR)/nextpnr-build/nextpnr-himbaechel" --device CCGM1A1 --vopt fpga_mode=3 --vopt time_mode=3
	touch "$@"
