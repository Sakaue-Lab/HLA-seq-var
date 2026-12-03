# Count mapped reads in random autosomal 1004bp regions for sequencing-depth normalization.
# Output: per-sample _random_counts.txt in GCS, merged into one TSV via the R script.
# Used as the denominator for normalizing chr6-ALT or custom-contig read counts.
#
# Required inputs:
#   sample_list.txt                          # one IID per line (from extract_sample_phenotype/)
#   hg38_custom.fa.fai                       # at ${USER_BUCKET}/hg38-custom/hg38_custom.fa.fai
#   AoU CRAM manifest (auto, hardcoded in submit scripts)
#
cd ~/workspace/hg38-custom-ref/random_region_normalization

# AoU sets GOOGLE_PROJECT
echo "GOOGLE_PROJECT=${GOOGLE_PROJECT}"
echo "USER_BUCKET=${USER_BUCKET:?Set USER_BUCKET to your GCS bucket (e.g. gs://your-bucket-name)}"

SAMPLE_LIST=~/ra_pca_out/ra_herv_sample_list.txt
wc -l ${SAMPLE_LIST}


### step0 (one-time) ###
# generate the random_regions.bed (10 regions x 22 autosomes = 220 by default)
# uploads to gs://.../normalize_depth/random_regions.bed
# only re-run if you want a different region count or different seed
bash generate_random_regions.bash


### step1 ###
# skip samples already in the bucket (writes <SAMPLE_LIST>_randompending.txt)
bash filter_random_region_done_samples.bash ${SAMPLE_LIST}

PENDING=${SAMPLE_LIST%.txt}_randompending.txt
wc -l ${PENDING}


### step2 ###
# submit dsub jobs (one norm-<id> per sample)
nohup bash 02_submit_seq_depth_norm.bash ${PENDING} \
  > submit_seq_depth_norm.log 2>&1 &

tail -f submit_seq_depth_norm.log

# monitor
dstat --provider google-batch \
      --project ${GOOGLE_PROJECT} \
      --location us-central1 \
      --status '*' \
      --jobs 'norm-*' | head -50


### step3 ###
# merge per-sample counts -> median-of-per-chromosome-medians per sample
# IMPORTANT: pass the FULL sample list, not the pending list
# (samples missing a count file end up as NA in the merged TSV)
mkdir -p ~/workspace/hg38-custom-ref/merge_herv_status
Rscript 05_merge_random_counts.R \
  ${SAMPLE_LIST} \
  ~/workspace/hg38-custom-ref/merge_herv_status/random_counts.tsv

wc -l ~/workspace/hg38-custom-ref/merge_herv_status/random_counts.tsv

# next: combine with chr6_alt_herv.tsv -> GMM (alt_contig_pipeline/06_normalize_and_gmm_chr6ALT_sum_per_target.R)
