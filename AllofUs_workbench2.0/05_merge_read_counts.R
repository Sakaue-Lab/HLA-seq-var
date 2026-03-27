#!/usr/bin/env Rscript
# Merge custom contig read counts and random region read counts into one TSV
#
# Usage: Rscript 05_merge_read_counts.R [sample_list] [output_file]
#   sample_list:  text file with one sample ID per line (default: sample_list.txt)
#   output_file:  output TSV path (default: merged_read_counts.tsv)
#
# Random read count = median of per-chromosome medians (autosomes only)

library(tidyverse)

args <- commandArgs(trailingOnly = TRUE)
sample_list_file <- ifelse(length(args) >= 1, args[1], "sample_list.txt")
output_file <- ifelse(length(args) >= 2, args[2], "merged_read_counts.tsv")

bucket <- "gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234"
counts_dir <- paste0(bucket, "/normalize_depth")

# download files to temp directory
tmp_dir <- tempdir()
cat("Downloading count files...\n")
system2("gsutil", c("-m", "cp", paste0(counts_dir, "/*_random_counts.txt"), tmp_dir),
        stderr = FALSE, stdout = FALSE)
system2("gsutil", c("-m", "cp", paste0(counts_dir, "/*_custom_reads_subset.txt"), tmp_dir),
        stderr = FALSE, stdout = FALSE)

# read sample list
sample_ids <- read_lines(sample_list_file) %>% str_trim() %>% discard(~.x == "")
cat(sprintf("Samples in list: %d\n", length(sample_ids)))

# random counts
random_files <- list.files(tmp_dir, pattern = "_random_counts\\.txt$", full.names = TRUE)

random_counts <- random_files %>%
  map_dfr(~read_tsv(.x, col_names = c("chr", "start", "end", "count", "sample_id"),
                    col_types = "ciiic", show_col_types = FALSE)) %>%
  filter(str_detect(chr, "^chr\\d+$")) %>%        # autosomes only
  group_by(sample_id, chr) %>%
  summarise(chr_median = median(count), .groups = "drop_last") %>%
  summarise(random_read_count = median(chr_median), .groups = "drop")

cat(sprintf("  Random count files found: %d\n", length(random_files)))

# custom read counts
custom_files <- list.files(tmp_dir, pattern = "_custom_reads_subset\\.txt$", full.names = TRUE)

custom_counts <- custom_files %>%
  map_dfr(~read_tsv(.x, col_names = c("sample_id", "custom_read_count"),
                    col_types = "ci", show_col_types = FALSE))

cat(sprintf("  Custom count files found: %d\n", length(custom_files)))

# merge: keep all samples; NA for missing
result <- tibble(sample_id = sample_ids) %>%
  left_join(random_counts, by = "sample_id") %>%
  left_join(custom_counts, by = "sample_id")
write_tsv(result, output_file)
