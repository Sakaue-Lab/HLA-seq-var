# pipeline for counting reads in the HERV-homologous regions on the two chr6
# ALT contigs 
#
# Required inputs:
#   sample_list.txt   # one participant_id per line; from extract_sample_phenotype/

cd ~/workspace/hg38-custom-ref/alt_contig_pipeline

# AoU sets GOOGLE_PROJECT
echo "GOOGLE_PROJECT=${GOOGLE_PROJECT}"
export USER_BUCKET="${USER_BUCKET:?Set USER_BUCKET to your GCS bucket (e.g. gs://your-bucket-name)}"

# Cohort sample list: one IID per line.
SAMPLE_LIST=~/ra_pca_out/ra_herv_sample_list.txt
wc -l ${SAMPLE_LIST}
head -3 ${SAMPLE_LIST}

### step1 ###
# skip samples already in the bucket (prior cohorts / restarts);
# writes <SAMPLE_LIST>_pending.txt next to the input list.
bash filter_chr6_alt_done_samples.bash ${SAMPLE_LIST}

PENDING=${SAMPLE_LIST%.txt}_pending.txt
wc -l ${PENDING}


### step2 ###
# count the pending samples on the HOST (streaming samtools, ~3s/sample).
# arg2 = parallelism. Writes each per-sample TSV to
# ${USER_BUCKET}/chr6_alt_region_depth/<id>_alt_region_depth.tsv (same path
# the old dsub worker used, so the merge below is unchanged). Resumable.
#
# NOTE: GCS_OAUTH_TOKEN (gcloud auth print-access-token) lasts ~1 h. For a
# multi-thousand-sample cohort (e.g. T1D), chunk the pending list and re-run
# (skip-check makes it safe), or refresh the token between chunks.
bash count_chr6_alt_host.bash ${PENDING} 8

# confirm nothing left pending before merging
bash filter_chr6_alt_done_samples.bash ${SAMPLE_LIST}
wc -l ${PENDING}   # expect 0


### step3 ###
# merge per-sample TSVs into one cohort table (system R; reads USER_BUCKET).
mkdir -p ~/workspace/hg38-custom-ref/merge_herv_status
Rscript 05_merge_chr6_alt_region_depth.R \
  ${SAMPLE_LIST} \
  ~/workspace/hg38-custom-ref/merge_herv_status/chr6_alt_herv.tsv

# check
wc -l ~/workspace/hg38-custom-ref/merge_herv_status/chr6_alt_herv.tsv
head -5 ~/workspace/hg38-custom-ref/merge_herv_status/chr6_alt_herv.tsv

# next: random-region normalization (random_region_normalization/) -> GMM
#   (06_normalize_and_gmm_chr6ALT_sum_per_target.R). Per-disease drivers that
#   chain all of this live in ../per_disease_drivers/run_<disease>_herv_dosage.q
