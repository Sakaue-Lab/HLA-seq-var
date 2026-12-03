#!/bin/bash
set -euo pipefail

# count_chr6_alt_host.bash -- count reads in the two chr6 ALT HERV-homologous
# regions ON THE HOST RStudio VM. No dsub / Batch / container.
#
# Writes each sample's TSV to ${USER_BUCKET}/chr6_alt_region_depth/ in the
# SAME format + path the old dsub worker used, so the downstream merge
# (05_merge_chr6_alt_region_depth.R) is unchanged.
#
# Usage:
#   export USER_BUCKET=gs://your-bucket-name
#   export GOOGLE_PROJECT=your-google-project
#   bash count_chr6_alt_host.bash <sample_list.txt> [parallel=8]
#
# NOTE on token lifetime: GCS_OAUTH_TOKEN from `gcloud auth print-access-token`
# lasts ~1 h. Fine for hundreds of samples. For a multi-thousand run (T1D),
# either chunk the list and re-run (the skip-check makes it resumable), or
# refresh the token between chunks.


SAMPLE_LIST="${1:?usage: bash count_chr6_alt_host.bash <sample_list> [parallel]}"
PARALLEL="${2:-8}"
MANIFEST="/home/rstudio/workspace/data_controlledtier/vwb-aou-datasets-controlled/v8/wgs/cram/manifest.csv"
BUCKET="${USER_BUCKET:?set USER_BUCKET}"
PROJECT="${GOOGLE_PROJECT:?set GOOGLE_PROJECT}"
REF="gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta"
OUTDIR="${BUCKET}/chr6_alt_region_depth"
REGION_256="chr6_GL000256v2_alt:4065142-4066145"
REGION_252="chr6_GL000252v2_alt:3908740-3909742"

# gs:// auth for host samtools (htslib hfile_libcurl). Same as the proven
# local test: bearer token + requester-pays billing project.
export GCS_OAUTH_TOKEN="$(gcloud auth print-access-token)"
export GCS_REQUESTER_PAYS_PROJECT="${PROJECT}"
[[ -n "${GCS_OAUTH_TOKEN}" ]] || { echo "ERROR: empty GCS_OAUTH_TOKEN" >&2; exit 1; }

# htslib caches each remote CRAM's .crai into the CURRENT WORKING DIRECTORY.
# Run samtools from a scratch dir so those wgs_*.cram.crai files don't litter
# the repo/working dir, and clean each one up after use.
SCRATCH="${SCRATCH:-/tmp/chr6alt_crai_scratch}"
mkdir -p "${SCRATCH}"

count_one() {
  local SAMPLE_ID="$1"
  [[ -z "${SAMPLE_ID}" ]] && return 0
  if gcloud storage ls "${OUTDIR}/${SAMPLE_ID}_alt_region_depth.tsv" >/dev/null 2>&1; then
    echo "[skip] ${SAMPLE_ID} already in bucket"; return 0
  fi
  local LINE CRAM
  LINE=$(grep "^${SAMPLE_ID}," "${MANIFEST}" || true)
  [[ -z "${LINE}" ]] && { echo "[warn] ${SAMPLE_ID} not in manifest"; return 0; }
  CRAM=$(echo "${LINE}" | cut -d',' -f2)

  # Run samtools from SCRATCH so the auto-downloaded .crai lands there, not in
  # the caller's working dir. Subshell keeps the cd local to this sample.
  local C256 C252
  C256=$( cd "${SCRATCH}" && samtools view -c --reference "${REF}" "${CRAM}" "${REGION_256}" ) \
    || { echo "[fail] ${SAMPLE_ID} region256"; return 1; }
  C252=$( cd "${SCRATCH}" && samtools view -c --reference "${REF}" "${CRAM}" "${REGION_252}" ) \
    || { echo "[fail] ${SAMPLE_ID} region252"; return 1; }

  # Drop the cached .crai for this sample so SCRATCH doesn't grow unbounded
  # over large cohorts (each WGS .crai is several MB).
  rm -f "${SCRATCH}/$(basename "${CRAM}").crai"

  local TMP="/tmp/${SAMPLE_ID}_alt_region_depth.tsv"
  {
    echo -e "sample_id\tcontig\tregion\tread_count"
    echo -e "${SAMPLE_ID}\tchr6_GL000256v2_alt\t${REGION_256}\t${C256}"
    echo -e "${SAMPLE_ID}\tchr6_GL000252v2_alt\t${REGION_252}\t${C252}"
  } > "${TMP}"
  gcloud storage cp "${TMP}" "${OUTDIR}/${SAMPLE_ID}_alt_region_depth.tsv" >/dev/null 2>&1 \
    && rm -f "${TMP}"
  echo "[ok] ${SAMPLE_ID}  256=${C256}  252=${C252}"
}
export -f count_one
export MANIFEST BUCKET PROJECT REF OUTDIR REGION_256 REGION_252 SCRATCH
export GCS_OAUTH_TOKEN GCS_REQUESTER_PAYS_PROJECT

echo "Counting $(grep -cv '^[[:space:]]*$' "${SAMPLE_LIST}") samples, ${PARALLEL} parallel..."
grep -v '^[[:space:]]*$' "${SAMPLE_LIST}" \
  | xargs -P "${PARALLEL}" -I{} bash -c 'count_one "$@"' _ {}
echo "Done."
