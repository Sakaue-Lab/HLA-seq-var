#!/usr/bin/env Rscript
# Merge random region read counts across samples 
#
# Usage: Rscript 05_merge_random_counts.R [sample_list] [output_file]
#   sample_list: text file with one sample ID per line (default: sample_list.txt)
#   output_file: output TSV path (default: merged_random_counts.tsv)
#
# Random read count = median of per-chromosome medians (autosomes only).

library(tidyverse)

args <- commandArgs(trailingOnly = TRUE)
sample_list_file <- ifelse(length(args) >= 1, args[1], "sample_list.txt")
output_file      <- ifelse(length(args) >= 2, args[2], "merged_random_counts.tsv")

bucket <- Sys.getenv("USER_BUCKET")
if (!nzchar(bucket)) stop("Set USER_BUCKET env var to your GCS bucket (e.g. gs://your-bucket-name)")
counts_dir <- paste0(bucket, "/normalize_depth")

# Download random counts only
tmp_dir <- tempdir()
cat("Downloading random count files...\n")
system2("gsutil", c("-m", "cp", paste0(counts_dir, "/*_random_counts.txt"), tmp_dir),
        stderr = FALSE, stdout = FALSE)

# Read sample list (deduplicate to avoid duplicated rows downstream)
sample_ids <- read_lines(sample_list_file) %>% str_trim() %>% discard(~.x == "")
n_raw <- length(sample_ids)
sample_ids <- unique(sample_ids)
if (n_raw != length(sample_ids)) {
  cat(sprintf("Note: sample list had %d duplicates; deduplicated to %d unique IDs\n",
              n_raw - length(sample_ids), length(sample_ids)))
}
cat(sprintf("Samples in list: %d\n", length(sample_ids)))

# Compute median-of-medians per sample
random_files <- list.files(tmp_dir, pattern = "_random_counts\\.txt$", full.names = TRUE)
cat(sprintf("  Random count files found: %d\n", length(random_files)))

random_counts <- random_files %>%
  map_dfr(~read_tsv(.x, col_names = c("chr", "start", "end", "count", "sample_id"),
                    col_types = "ciiic", show_col_types = FALSE)) %>%
  filter(str_detect(chr, "^chr\\d+$")) %>%     # autosomes only
  group_by(sample_id, chr) %>%
  summarise(chr_median = median(count), .groups = "drop_last") %>%
  summarise(random_read_count = median(chr_median), .groups = "drop") %>%
  distinct(sample_id, .keep_all = TRUE)        # guard against any accidental duplicates

# Merge against sample list; NA for missing
result <- tibble(sample_id = sample_ids) %>%
  left_join(random_counts, by = "sample_id") %>%
  distinct(sample_id, .keep_all = TRUE)

write_tsv(result, output_file)
cat(sprintf("Written to: %s (%d rows, %d with counts)\n",
            output_file, nrow(result), sum(!is.na(result$random_read_count))))
