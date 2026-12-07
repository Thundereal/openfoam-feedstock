#!/usr/bin/env bash
# openfoam-dev: the headers, the tutorials and wmake that build.sh set aside.
set -euo pipefail
cp -a "${SRC_DIR}/dev-stage/." "${PREFIX}/"
test -d "${PREFIX}/include/OpenFOAM-${PKG_VERSION}"
