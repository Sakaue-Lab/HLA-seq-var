#!/bin/bash
set -euo pipefail

# Submit subset-CRAM-to-FASTQ dsub jobs
# Keeps only multi-mapped + unmapped reads, converts to FASTQ
# Usage: bash 02_submit_subset_cram_to_fastq.bash [sample_list.txt]

MANIFEST="/home/rstudio/workspace/data_controlledtier/vwb-aou-datasets-controlled/v8/wgs/cram/manifest.csv"
SAMPLE_LIST="${1:-sample_list.txt}"
OUTPUT_DIR="gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234/fastq_subset"
BUCKET="gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234"
REF_FASTA="gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta"
REF_INDEX="${REF_FASTA}.fai"
DOCKER_IMAGE="us.gcr.io/broad-gotc-prod/genomes-in-the-cloud:2.5.7-2021-06-09_16-47-48Z"
PROJECT="${GOOGLE_PROJECT}"
SERVICE_ACCOUNT=$(curl -s -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/email)
REGION="us-central1"

COUNT=0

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
    --machine-type n1-highmem-16 --disk-size 500 --disk-type pd-ssd \
    --image "${DOCKER_IMAGE}" \
    --service-account "${SERVICE_ACCOUNT}" \
    --use-private-address \
    --network "projects/${PROJECT}/global/networks/network" \
    --subnetwork "projects/${PROJECT}/regions/${REGION}/subnetworks/subnetwork" \
    --logging "${BUCKET}/logs/subset_cram_to_fastq/${SAMPLE_ID}" \
    --env SAMPLE_ID="${SAMPLE_ID}" \
    --input INPUT_CRAM="${CRAM_PATH}" \
    --input INPUT_CRAI="${CRAI_PATH}" \
    --input REF_FASTA="${REF_FASTA}" \
    --input REF_INDEX="${REF_INDEX}" \
    --output OUTPUT_R1="${OUTPUT_DIR}/${SAMPLE_ID}_R1.fastq.gz" \
    --output OUTPUT_R2="${OUTPUT_DIR}/${SAMPLE_ID}_R2.fastq.gz" \
    --script subset_cram_to_fastq_worker.bash \
    --name "fq-${SAMPLE_ID}"

  COUNT=$(( COUNT + 1 ))
done < "${SAMPLE_LIST}"

echo "Submitted ${COUNT} jobs."
echo "Check status: dstat --provider google-batch --project ${PROJECT} --location ${REGION} --status '*'"
