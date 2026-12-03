#!/bin/bash
set -euo pipefail

# Remove chr6_GL000256v2_alt and chr6_GL000252v2_alt from hg38_custom.fa
# and upload the new reference + BWA-MEM2 index to GCS

BUCKET="${USER_BUCKET:?Set USER_BUCKET to your GCS bucket (e.g. gs://your-bucket-name)}"
DOCKER_IMAGE="us.gcr.io/broad-gotc-prod/samtools-bwa-mem-2:1.0.0-2.2.1_x64-linux-1685469504"
PROJECT="${GOOGLE_PROJECT}"
SERVICE_ACCOUNT=$(curl -s -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/email)
REGION="us-central1"

dsub \
  --provider google-batch \
  --project "${PROJECT}" --user-project "${PROJECT}" \
  --regions "${REGION}" \
  --machine-type n1-highmem-16 --disk-size 200 --disk-type pd-ssd \
  --image "${DOCKER_IMAGE}" \
  --service-account "${SERVICE_ACCOUNT}" \
  --use-private-address \
  --network "projects/${PROJECT}/global/networks/network" \
  --subnetwork "projects/${PROJECT}/regions/${REGION}/subnetworks/subnetwork" \
  --logging "${BUCKET}/logs/remove_chr6_alt" \
  --input INPUT_FA="${BUCKET}/hg38-custom/hg38_custom.fa" \
  --input INPUT_FAI="${BUCKET}/hg38-custom/hg38_custom.fa.fai" \
  --output OUTPUT_FA="${BUCKET}/hg38-custom-no-alt/hg38_custom_no_chr6alt.fa" \
  --output OUTPUT_FAI="${BUCKET}/hg38-custom-no-alt/hg38_custom_no_chr6alt.fa.fai" \
  --output OUTPUT_0123="${BUCKET}/hg38-custom-no-alt/hg38_custom_no_chr6alt.fa.0123" \
  --output OUTPUT_AMB="${BUCKET}/hg38-custom-no-alt/hg38_custom_no_chr6alt.fa.amb" \
  --output OUTPUT_ANN="${BUCKET}/hg38-custom-no-alt/hg38_custom_no_chr6alt.fa.ann" \
  --output OUTPUT_BWT="${BUCKET}/hg38-custom-no-alt/hg38_custom_no_chr6alt.fa.bwt.2bit.64" \
  --output OUTPUT_PAC="${BUCKET}/hg38-custom-no-alt/hg38_custom_no_chr6alt.fa.pac" \
  --script remove_chr6_alt_worker.bash \
  --name "rm-chr6alt"

echo "Submitted. New reference will be at: ${BUCKET}/hg38-custom-no-alt/"
echo "Check status: dstat --provider google-batch --project ${PROJECT} --location ${REGION} --status '*'"
