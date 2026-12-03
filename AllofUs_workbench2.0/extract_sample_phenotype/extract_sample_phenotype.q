# Build the sample list + case list + demographics for a disease cohort.
#   1. ancestry-only sample list   -- for HERV depth-counting (any cohort, agnostic to disease)
#   2. disease cohort sample list  -- cases + ancestry-matched controls (see controls_expand_5800.q)
#

cd ~/workspace/hg38-custom-ref/extract_sample_phenotype

# AoU env sanity
echo "GOOGLE_PROJECT=${GOOGLE_PROJECT}"
echo "CDR_STORAGE_PATH=${CDR_STORAGE_PATH}"


### step1 ###
# (a) ancestry-only sample list, e.g. 35 per AFR/AMR/EAS = 105 total
# Output: sample_list.txt
bash 01_create_sample_list_by_ancestry.bash 35


### step1b (optional) ###
# Re-run excluding samples that already have custom-contig counts in the bucket
bash 01_create_sample_list_by_ancestry.bash 35 completed_custom_reads_ids.txt


### step2 ###
# Disease cohort sample list (cases + ancestry-matched controls).
# See controls_expand_5800.q for the 1:1 case-control allocation logic across
# all five diseases (RA / SLE / MS / Celiac / T1D). That .q is self-contained.
# After it runs you have:
#   gs://${WORKSPACE_BUCKET}/disease_pheno_master/master_sample_list.txt
bash controls_expand_5800.q   # (copy-paste, not directly runnable)


### step3 ###
# Demographics pull (age/sex/ancestry/PCs/DRAGEN sex) for the cohort
DISEASE=ra
bash pull_demographics_for_pheno.bash   # cache genomics_metrics_min.tsv (DRAGEN sex)
Rscript demographics.R ${DISEASE}
# expected output: <disease>_pca_demographics.tsv at ~/workspace/hg38-custom-ref/pheno/sample_list/


### step4 ###
# Case list (disease-specific, e.g. RA seropositive)
