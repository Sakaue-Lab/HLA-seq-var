#!/bin/bash
set -euo pipefail

# Submit BWA-MEM2 alignment jobs using custom reference WITHOUT chr6 ALT contigs
# Usage: bash 03_submit_bwa_align.bash [sample_list.txt]

BUCKET="${USER_BUCKET:?Set USER_BUCKET to your GCS bucket (e.g. gs://your-bucket-name)}"
FASTQ_DIR="${BUCKET}/fastq_no_chr6alt"
REF_DIR="${BUCKET}/hg38-custom-no-alt"
OUTPUT_DIR="${BUCKET}/bam_no_chr6alt"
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
    --logging "${BUCKET}/logs/bwa_align_no_chr6alt/${SAMPLE_ID}" \
    --env SAMPLE_ID="${SAMPLE_ID}" \
    --input INPUT_R1="${FASTQ_DIR}/${SAMPLE_ID}_R1.fastq.gz" \
    --input INPUT_R2="${FASTQ_DIR}/${SAMPLE_ID}_R2.fastq.gz" \
    --input REF_FASTA="${REF_DIR}/hg38_custom_no_chr6alt.fa" \
    --input REF_FAI="${REF_DIR}/hg38_custom_no_chr6alt.fa.fai" \
    --input REF_0123="${REF_DIR}/hg38_custom_no_chr6alt.fa.0123" \
    --input REF_AMB="${REF_DIR}/hg38_custom_no_chr6alt.fa.amb" \
    --input REF_ANN="${REF_DIR}/hg38_custom_no_chr6alt.fa.ann" \
    --input REF_BWT="${REF_DIR}/hg38_custom_no_chr6alt.fa.bwt.2bit.64" \
    --input REF_PAC="${REF_DIR}/hg38_custom_no_chr6alt.fa.pac" \
    --output OUTPUT_BAM="${OUTPUT_DIR}/${SAMPLE_ID}_bwa_pair_1004.bam" \
    --output OUTPUT_BAI="${OUTPUT_DIR}/${SAMPLE_ID}_bwa_pair_1004.bam.bai" \
    --output OUTPUT_CUSTOM="${COUNTS_DIR}/${SAMPLE_ID}_custom_reads_no_chr6alt.txt" \
    --script bwa_align_worker.bash \
    --name "bwa-na-${SAMPLE_ID}"

  COUNT=$(( COUNT + 1 ))
done < "${SAMPLE_LIST}"

echo "Submitted ${COUNT} jobs."
echo "Check status: dstat --provider google-batch --project ${PROJECT} --location ${REGION} --status '*'"
