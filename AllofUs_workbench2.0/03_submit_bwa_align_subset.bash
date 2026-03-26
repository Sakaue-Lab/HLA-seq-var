#!/bin/bash
set -euo pipefail

# Submit BWA-MEM2 alignment jobs for subset FASTQs
# Usage: bash 03_submit_bwa_align_subset.bash [sample_list.txt]

BUCKET="gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234"
FASTQ_DIR="${BUCKET}/fastq_subset"
REF_DIR="${BUCKET}/hg38-custom"
OUTPUT_DIR="${BUCKET}/bam_subset"
COUNTS_DIR="${BUCKET}/normalize_depth"
DOCKER_IMAGE="us.gcr.io/broad-gotc-prod/samtools-bwa-mem-2:1.0.0-2.2.1_x64-linux-1685469504"
SAMPLE_LIST="${1:-sample_list.txt}"
PROJECT="${GOOGLE_PROJECT}"
SERVICE_ACCOUNT=$(curl -s -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/email)
REGION="us-central1"

COUNT=0

while read -r SAMPLE_ID; do
  [[ -z "${SAMPLE_ID}" ]] && continue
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
    --logging "${BUCKET}/logs/bwa_align_subset/${SAMPLE_ID}" \
    --env SAMPLE_ID="${SAMPLE_ID}" \
    --env GCS_R1="${FASTQ_DIR}/${SAMPLE_ID}_R1.fastq.gz" \
    --env GCS_R2="${FASTQ_DIR}/${SAMPLE_ID}_R2.fastq.gz" \
    --input INPUT_R1="${FASTQ_DIR}/${SAMPLE_ID}_R1.fastq.gz" \
    --input INPUT_R2="${FASTQ_DIR}/${SAMPLE_ID}_R2.fastq.gz" \
    --input REF_FASTA="${REF_DIR}/hg38_custom.fa" \
    --input REF_FAI="${REF_DIR}/hg38_custom.fa.fai" \
    --input REF_0123="${REF_DIR}/hg38_custom.fa.0123" \
    --input REF_AMB="${REF_DIR}/hg38_custom.fa.amb" \
    --input REF_ANN="${REF_DIR}/hg38_custom.fa.ann" \
    --input REF_BWT="${REF_DIR}/hg38_custom.fa.bwt.2bit.64" \
    --input REF_PAC="${REF_DIR}/hg38_custom.fa.pac" \
    --output OUTPUT_BAM="${OUTPUT_DIR}/${SAMPLE_ID}_bwa_pair_1004.bam" \
    --output OUTPUT_BAI="${OUTPUT_DIR}/${SAMPLE_ID}_bwa_pair_1004.bam.bai" \
    --output OUTPUT_CUSTOM="${COUNTS_DIR}/${SAMPLE_ID}_custom_reads_subset.txt" \
    --script bwa_align_subset_worker.bash \
    --name "bwa-${SAMPLE_ID}"

  COUNT=$(( COUNT + 1 ))
done < "${SAMPLE_LIST}"

echo "Submitted ${COUNT} jobs."
echo "Check status: dstat --provider google-batch --project ${PROJECT} --location ${REGION} --status '*'"
