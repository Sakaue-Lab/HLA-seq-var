#!/bin/bash
set -euo pipefail
# Wraps demographics.R

if [[ $# -lt 1 ]]; then
  sed -n '4,21p' "$0" >&2
  exit 1
fi


DISEASE="$1"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SAMPLE_DIR="${HOME}/workspace/hg38-custom-ref/pheno/sample_list"

# Defaults derived from disease tag, override via positional args 2/3
COVAR="${2:-${HOME}/ra_pca_out/pca-gwas-${DISEASE}/${DISEASE}_pca_v2_pruned_hla_excl_covariates.tsv}"
OUT="${3:-${SAMPLE_DIR}/${DISEASE}_pca_demographics.tsv}"

mkdir -p "$(dirname "$OUT")"

echo "Disease:      $DISEASE"
echo "Covariates:   $COVAR"
echo "Demographics: $OUT"
echo

if [[ ! -s "$COVAR" ]]; then
  echo "Missing covariate file: $COVAR" >&2
  echo "(Did Pass 2 / covariate write step finish for cohort '${DISEASE}'?)" >&2
  exit 2
fi

# Skip-guard: don't redo a successful demographics pull
if [[ -s "$OUT" ]]; then
  n=$(($(wc -l < "$OUT") - 1))
  echo "Demographics file already exists: $OUT  ($n rows)"
  echo "Delete it to force a re-pull."
  exit 0
fi

TMP_IDS="$(mktemp -t "${DISEASE}_pca_ids.XXXXXX")"
trap 'rm -f "$TMP_IDS"' EXIT

# IID column (col 2) of the covariate TSV, header skipped
awk 'NR>1 {print $2}' "$COVAR" | sort -u > "$TMP_IDS"
echo "Sample IDs to query: $(wc -l < "$TMP_IDS")"

# Run demographics.R (BigQuery + cached ancestry stream)
Rscript "${SCRIPT_DIR}/demographics.R" "$TMP_IDS" "$OUT"

echo
echo "Wrote: $OUT"
