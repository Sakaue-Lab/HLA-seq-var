# regenerate_cohort_histograms.q -- re-draw the per-cohort chr6 ALT-sum GMM from the merged count tables. Seconds per cohort. Does not touch the dosage
W=~/workspace/hg38-custom-ref
MERGE=${W}/merge_herv_status
FIG=${W}/figures; mkdir -p ${FIG}
for t in ms ra sle; do
  ALT=${MERGE}/${t}_chr6_alt_herv.tsv
  RAND=${MERGE}/${t}_random_counts.tsv
  [ -s "${ALT}" ] && [ -s "${RAND}" ] || { echo "[$t] skipped: missing ${ALT} or random-count merge"; continue; }
  Rscript ${W}/06_normalize_and_gmm_chr6ALT_sum_per_target.R \
    "${ALT}" "${RAND}" ${FIG}/herv_gmm_${t}.tsv ${FIG}/herv_gmm_${t}.png ${FIG}/herv_gmm_${t}_dosage_copy.tsv ${t} \
    | grep -E "GMM means|absent|present"
done
ls ${FIG}; cat ${FIG}/herv_gmm_*.fit_params.tsv
