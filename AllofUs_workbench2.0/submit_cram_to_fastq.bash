#!/bin/bash
set -euo pipefail

# Submit parallel CRAM-to-FASTQ jobs on Google Cloud via dsub

# Manifest columns are sample_id, cram_path, crai_path
MANIFEST="/home/rstudio/workspace/data_controlledtier/vwb-aou-datasets-controlled/v8/wgs/cram/manifest.csv"
SAMPLE_LIST="sample_list.txt"

# Output
OUTPUT_DIR="gs://hg38-custom-ref-wb-halcyon-onion-351/fastq"

# Standard hg38 reference - direct from public Broad references bucket
REF_FASTA="gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta"
REF_INDEX="gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta.fai"

# Docker image with samtools (gcr.io required for --use-private-address)
DOCKER_IMAGE="us.gcr.io/broad-gotc-prod/genomes-in-the-cloud:2.5.7-2021-06-09_16-47-48Z"

# Worker script
WORKER_SCRIPT="cram_to_fastq_worker.bash"

# Machine type: n1-standard-16 for faster CRAM decompression + name sorting
# (standard is fine here — CRAM-to-FASTQ doesn't need highmem)
MACHINE_TYPE="n1-standard-16"
DISK_SIZE="500"
DISK_TYPE="pd-ssd"

# Google Cloud project/verily
PROJECT="${GOOGLE_PROJECT}"
SERVICE_ACCOUNT=$(curl -s -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/email)
REGION="us-central1"

# Check files exist

if [[ ! -f "${MANIFEST}" ]]; then
  echo "ERROR: Manifest not found at ${MANIFEST}"
  exit 1
fi

if [[ ! -f "${SAMPLE_LIST}" ]]; then
  echo "ERROR: ${SAMPLE_LIST} not found in current directory."
  exit 1
fi

# Submit jobs 

echo "Submitting CRAM-to-FASTQ jobs..."
echo "Manifest: ${MANIFEST}"
echo "Output dir: ${OUTPUT_DIR}"
echo ""

while read -r SAMPLE_ID; do
  [[ -z "${SAMPLE_ID}" ]] && continue

  # Look up CRAM and CRAI paths from manifest
  MANIFEST_LINE=$(grep "^${SAMPLE_ID}," "${MANIFEST}" || true)
  if [[ -z "${MANIFEST_LINE}" ]]; then
    echo "WARNING: ${SAMPLE_ID} not found in manifest, skipping."
    continue
  fi

  CRAM_PATH=$(echo "${MANIFEST_LINE}" | cut -d',' -f2)
  CRAI_PATH=$(echo "${MANIFEST_LINE}" | cut -d',' -f3)

  echo "Submitting job for sample: ${SAMPLE_ID}"
  echo "  CRAM: ${CRAM_PATH}"

  dsub \
    --provider google-batch \
    --project "${PROJECT}" \
    --user-project "${PROJECT}" \
    --regions "${REGION}" \
    --machine-type "${MACHINE_TYPE}" \
    --disk-size "${DISK_SIZE}" \
    --disk-type "${DISK_TYPE}" \
    --image "${DOCKER_IMAGE}" \
    --service-account "${SERVICE_ACCOUNT}" \
    --use-private-address \
    --network "projects/${PROJECT}/global/networks/network" \
    --subnetwork "projects/${PROJECT}/regions/${REGION}/subnetworks/subnetwork" \
    --logging "gs://hg38-custom-ref-wb-halcyon-onion-351/logs/cram_to_fastq/${SAMPLE_ID}" \
    --env SAMPLE_ID="${SAMPLE_ID}" \
    --input INPUT_CRAM="${CRAM_PATH}" \
    --input INPUT_CRAI="${CRAI_PATH}" \
    --input REF_FASTA="${REF_FASTA}" \
    --input REF_INDEX="${REF_INDEX}" \
    --output OUTPUT_R1="${OUTPUT_DIR}/${SAMPLE_ID}_R1.fastq.gz" \
    --output OUTPUT_R2="${OUTPUT_DIR}/${SAMPLE_ID}_R2.fastq.gz" \
    --script "${WORKER_SCRIPT}" \
    --name "cram2fq-${SAMPLE_ID}"

done < "${SAMPLE_LIST}"

echo ""
echo "All jobs submitted. Check status with: dstat --provider google-batch --project ${PROJECT} --location ${REGION} --status '*'"
