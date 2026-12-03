#!/usr/bin/env Rscript
# Merge chr6 ALT region read-count TSVs across samples
#
# Usage: Rscript 05_merge_chr6_alt_region_depth.R [sample_list] [output_file]

library(tidyverse)

args <- commandArgs(trailingOnly = TRUE)
sample_list_file <- ifelse(length(args) >= 1, args[1], "sample_list.txt")
output_file      <- ifelse(length(args) >= 2, args[2], "chr6_alt_region_depth_merged.tsv")

bucket <- Sys.getenv("USER_BUCKET")
if (!nzchar(bucket)) stop("Set USER_BUCKET env var to your GCS bucket (e.g. gs://your-bucket-name)")
counts_dir <- paste0(bucket, "/chr6_alt_region_depth")

# Read sample list 
sample_ids <- read_lines(sample_list_file) %>% str_trim() %>% discard(~.x == "")
n_raw <- length(sample_ids)
sample_ids <- unique(sample_ids)
if (n_raw != length(sample_ids)) {
  cat(sprintf("Note: sample list had %d duplicates; deduplicated to %d unique IDs\n",
              n_raw - length(sample_ids), length(sample_ids)))
}
cat(sprintf("Samples in list: %d\n", length(sample_ids)))

# Download ALL per-sample TSVs with a wildcard, then filter to the cohort in R.
# The old approach (build an explicit path list -> `gsutil -m cp -I` via stdin)
# was fragile: gsutil -I + -m only consumed ~2 paths from a large piped list,
# so only 2/9081 downloaded. These TSVs are tiny (~167 B each; ~3 MB for 20k),
# so pulling the whole directory and filtering is fast AND robust. This mirrors
# the proven random-counts merge (05_merge_random_counts.R).
tmp_dir <- tempdir()
cat("Downloading per-sample TSVs (wildcard, then filter to cohort)...\n")
status <- system2("gsutil",
                  c("-m", "cp", paste0(counts_dir, "/*_alt_region_depth.tsv"), tmp_dir),
                  stderr = FALSE, stdout = FALSE)

# read
files <- list.files(tmp_dir, pattern = "_alt_region_depth\\.tsv$", full.names = TRUE)
cat(sprintf("  Per-sample TSVs downloaded: %d\n", length(files)))

if (length(files) == 0) {
  stop("No per-sample TSVs were downloaded. Check the bucket path and sample IDs.")
}

merged <- files %>%
  map_dfr(~read_tsv(.x,
                    col_types = cols(sample_id  = col_character(),
                                     contig     = col_character(),
                                     region     = col_character(),
                                     read_count = col_integer()),
                    show_col_types = FALSE))

# restrict to cohort sample IDs
merged <- merged %>% filter(sample_id %in% sample_ids)

# which cohort samples are missing
present_ids <- unique(merged$sample_id)
missing_ids <- setdiff(sample_ids, present_ids)
cat(sprintf("Cohort samples with data:    %d\n", length(present_ids)))
cat(sprintf("Cohort samples missing data: %d\n", length(missing_ids)))
if (length(missing_ids) > 0 && length(missing_ids) <= 20) {
  cat("Missing IDs:\n")
  cat(paste("  ", missing_ids), sep = "\n")
} else if (length(missing_ids) > 20) {
  cat(sprintf("(first 20 missing) %s ...\n",
              paste(head(missing_ids, 20), collapse = ", ")))
}

# sort by sample_id for parity with the bash merger
merged <- merged %>% arrange(sample_id, contig)
write_tsv(merged, output_file)
cat(sprintf("Written to: %s (%d rows)\n", output_file, nrow(merged)))
