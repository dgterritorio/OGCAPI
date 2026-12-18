#!/usr/bin/env bash
# Generate separate CycloneDX SBOM (.cdx.json) and a single main markdown report
# for every container image referenced in the manifests.
# Requires docker and jq to run.
#
# Usage: ./generate-sbom.sh [output_dir]   (default: ./generate-sbom)
set -euo pipefail

TRIVY_IMAGE="aquasec/trivy:0.58.1"
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="${1:-$PWD/sbom}"

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
MD_FILE="$OUT_DIR/SBOM.md"

images=$({
  grep -hoE '^\s*image:\s*\S+' "$REPO_DIR/docker-compose.yml"
  grep -hoiE '^\s*FROM\s+\S+' "$REPO_DIR"/*/Dockerfile
} | awk '{print $2}' | tr -d '"'"'" | sort -u)

printf '# Software Bill of Materials\n' > "$MD_FILE"

for img in $images; do
  name=$(echo "$img" | tr '/:@' '___')
  echo ">> $img"

  # Produce the report for selected image
  docker run --rm \
    -v trivy-cache:/root/.cache/ \
    -v "$OUT_DIR":/out \
    "$TRIVY_IMAGE" image --quiet \
    --format cyclonedx \
    --output "/out/$name.cdx.json" \
    "$img"

  # Dump the json content in the single md
  {
    printf '\n## %s\n\n' "$img"
    printf '| Name | Version | Type |\n|---|---|---|\n'
    jq -r '.components[] | select(.type == "library")
      | "| \(.name) | \(.version) | \(.purl // "" | split("/")[0] | ltrimstr("pkg:")) |"' \
      "$OUT_DIR/$name.cdx.json" | sort -u
  } >> "$MD_FILE"
done

echo "SBOMs written to $OUT_DIR, package list in $MD_FILE"
