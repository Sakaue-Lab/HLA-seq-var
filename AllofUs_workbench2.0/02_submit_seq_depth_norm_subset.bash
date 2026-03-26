#!/bin/bash
set -euo pipefail

# Submit dsub jobs to count mapped reads in random regions from CRAMs
# Prerequisites: run generate_random_regions.bash first (with REGIONS_PER_CHROM=10)
# Usage: bash 02_submit_seq_depth_norm_subset.bash [sample_list.txt]

MANIFEST="/home/rstudio/workspace/data_controlledtier/vwb-aou-datasets-controlled/v8/wgs/cram/manifest.csv"
BUCKET="gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234"
REF_FASTA="gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta"
RANDOM_REGIONS="${BUCKET}/normalize_depth/random_regions.bed"
OUTPUT_DIR="${BUCKET}/normalize_depth"
DOCKER_IMAGE="us.gcr.io/broad-gotc-prod/genomes-in-the-cloud:2.5.7-2021-06-09_16-47-48Z"
SAMPLE_LIST="${1:-sample_list.txt}"
PROJECT="${GOOGLE_PROJECT}"
SERVICE_ACCOUNT=$(curl -s -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/email)
REGION="us-central1"

while read -r SAMPLE_ID; do
  [[ -z "${SAMPLE_ID}" ]] && continue

  MANIFEST_LINE=$(grep "^${SAMPLE_ID}," "${MANIFEST}" || true)
  [[ -z "${MANIFEST_LINE}" ]] && echo "WARNING: ${SAMPLE_ID} not in manifest, skipping." && continue

  CRAM_PATH=$(echo "${MANIFEST_LINE}" | cut -d',' -f2)
  CRAI_PATH=$(echo "${MANIFEST_LINE}" | cut -d',' -f3)
  echo "Submitting: ${SAMPLE_ID}"

  dsub \
    --provider google-batch \
    --project "${PROJECT}" --user-project "${PROJECT}" \
    --regions "${REGION}" \
    --machine-type n1-standard-4 --disk-size 200 --disk-type pd-ssd \
    --image "${DOCKER_IMAGE}" \
    --service-account "${SERVICE_ACCOUNT}" \
    --use-private-address \
    --network "projects/${PROJECT}/global/networks/network" \
    --subnetwork "projects/${PROJECT}/regions/${REGION}/subnetworks/subnetwork" \
    --logging "${BUCKET}/logs/seq_depth_norm/${SAMPLE_ID}" \
    --env SAMPLE_ID="${SAMPLE_ID}" \
    --input INPUT_CRAM="${CRAM_PATH}" \
    --input INPUT_CRAI="${CRAI_PATH}" \
    --input REF_FASTA="${REF_FASTA}" \
    --input REF_FAI="${REF_FASTA}.fai" \
    --input RANDOM_REGIONS="${RANDOM_REGIONS}" \
    --output OUTPUT_COUNTS="${OUTPUT_DIR}/${SAMPLE_ID}_random_counts.txt" \
    --script seq_depth_norm_subset_worker.bash \
    --name "norm-${SAMPLE_ID}"

done < "${SAMPLE_LIST}"

echo "All jobs submitted."
echo "Check status: dstat --provider google-batch --project ${PROJECT} --location ${REGION} --status '*'"
