#!/usr/bin/env bash
# =============================================================================
# Package the Python 3.12 Thumbnail Lambda (with Linux Pillow wheels)
# =============================================================================
# Produces: ../terraform/lambda_thumbnail.zip
# Usage: ./lambda-thumbnail/package.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${SCRIPT_DIR}/build"
OUTPUT_ZIP="${REPO_ROOT}/terraform/lambda_thumbnail.zip"

echo "==> Cleaning previous build directory..."
rm -rf "${BUILD_DIR}" "${OUTPUT_ZIP}"
mkdir -p "${BUILD_DIR}"

echo "==> Installing Linux x86_64 manylinux wheels for Python 3.12..."
python3 -m pip install \
  --platform manylinux2014_x86_64 \
  --implementation cp \
  --python-version 3.12 \
  --only-binary=:all: \
  --upgrade \
  --target "${BUILD_DIR}" \
  -r "${SCRIPT_DIR}/requirements.txt"

echo "==> Copying Lambda handler..."
cp "${SCRIPT_DIR}/handler.py" "${BUILD_DIR}/handler.py"

echo "==> Creating deployment archive at ${OUTPUT_ZIP}..."
(
  cd "${BUILD_DIR}"
  zip -r -q "${OUTPUT_ZIP}" .
)

echo "==> Done! Package size:"
ls -lh "${OUTPUT_ZIP}"
