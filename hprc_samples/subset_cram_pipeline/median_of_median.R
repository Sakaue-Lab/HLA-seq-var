library(tidyverse)

dir <- "/mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm"

# read all per-sample files, extract sample name from filename
counts <- list.files(dir, pattern = "_random_counts.txt", full.names = TRUE) %>%
  map_dfr(~ read_tsv(.x, col_names = c("chr", "start", "end", "count", "sample"), show_col_types = FALSE))

# median of median: median per chromosome, then median across chromosomes
result <- counts %>%
  group_by(sample, chr) %>%
  summarise(med = median(count), .groups = "drop") %>%
  group_by(sample) %>%
  summarise(median_of_median = median(med))

write_tsv(result, file.path(dir, "median_of_median.txt"))
