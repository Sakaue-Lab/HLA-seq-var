# make_validation_figs.q -- rebuild the custom-contig count table for the
# ALT-vs-custom-contig validation set and draw the two-panel figure at print
# resolution, for the 126-participant set and the 26-participant subset.
#
W=~/workspace/hg38-custom-ref
D=${W}/subset_cram_nochr6ALT
cd ${W}

# 1. per-participant custom counts + random denominator -> one table
cat ${D}/custom126/*.txt \
  | awk -F'\t' 'NR==FNR{r[$1]=$2; next} ($1 in r){print $1"\t"$2"\t"r[$1]}' ${D}/merged_random_counts_1126.tsv - \
  | awk 'BEGIN{print "sample_id\tcustom_read_count\trandom_read_count"} {print}' \
  > ${D}/merged_read_counts_126.tsv
echo "126-set rows (expect 127 incl. header): $(wc -l < ${D}/merged_read_counts_126.tsv)"

# 2. the 26-participant subset = participants present in the 26 ALT table
awk -F'\t' 'NR==FNR{k[$1]; next} FNR==1 || ($1 in k)' \
  ${D}/chr6_alt_region_depth_merged_26.tsv ${D}/merged_read_counts_126.tsv \
  > ${D}/merged_read_counts_26.tsv
echo "26-set rows (expect 27 incl. header): $(wc -l < ${D}/merged_read_counts_26.tsv)"

# 3. figures -> figures/validation_126/ and figures/validation_26/
Rscript plot_alt_vs_custom_chr.R ${D}/merged_read_counts_126.tsv ${D}/chr6_alt_region_depth_merged_126.tsv figures/validation_126
Rscript plot_alt_vs_custom_chr.R ${D}/merged_read_counts_26.tsv  ${D}/chr6_alt_region_depth_merged_26.tsv  figures/validation_26
ls figures/validation_126 figures/validation_26
