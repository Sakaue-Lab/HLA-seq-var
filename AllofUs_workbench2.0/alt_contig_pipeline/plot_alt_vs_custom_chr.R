#!/usr/bin/env Rscript
# plot_alt_vs_custom_chr.R -- the two-panel validation figure: per-participant
# normalized depth on each chr6 ALT region and on the custom contig (left), and
# with the two ALT regions summed (right). Saves 300 dpi PNG + PDF.
#
# Usage (workbench, system R):
#   Rscript plot_alt_vs_custom_chr.R [custom_counts.tsv] [chr6_alt_merged.tsv] [out_dir]
# Defaults are the paths the original interactive script used.
#   custom_counts.tsv : sample_id, custom_read_count, random_read_count  (subset realignment merge)
#   chr6_alt_merged.tsv: sample_id, contig, region, read_count          (05_merge_chr6_alt_region_depth.R)
args <- commandArgs(trailingOnly = TRUE)
CUSTOM_FILE <- if (length(args) >= 1) args[1] else "~/workspace/hg38-custom-ref/subset_cram_nochr6ALT/merged_read_counts_20.tsv"
ALT_FILE    <- if (length(args) >= 2) args[2] else "~/workspace/hg38-custom-ref/chr6_alt_region_depth_merged.tsv"
OUT_DIR     <- if (length(args) >= 3) args[3] else "~/workspace/hg38-custom-ref/figures"
dir.create(path.expand(OUT_DIR), showWarnings = FALSE, recursive = TRUE)
library(tidyverse)

# custom_chr normalized depth (from no-chr6-ALT pipeline)
subset_nochr6ALT <- read_tsv(CUSTOM_FILE, col_types = cols(sample_id = col_character())) %>%
  mutate(normalized_depth = custom_read_count / random_read_count)

# chr6 ALT region normalized depth
random_region_reads <- subset_nochr6ALT %>% select(sample_id, random_read_count)
chr6ALT_reads <- read_tsv(ALT_FILE, col_types = cols(sample_id = col_character()))
chr6ALT_reads_norm <- merge(chr6ALT_reads, random_region_reads, by = "sample_id") %>%
  mutate(normalized_depth = read_count / random_read_count)

# Sample order: sorted by custom_chr normalized depth
sample_order <- subset_nochr6ALT %>%
  mutate(sample_id = as.character(sample_id)) %>%
  arrange(normalized_depth) %>%
  pull(sample_id)

# Shared components
custom_chr <- subset_nochr6ALT %>%
  mutate(sample_id = as.character(sample_id)) %>%
  select(sample_id, normalized_depth) %>%
  mutate(source = "custom_chr")

alt_contigs <- chr6ALT_reads_norm %>%
  mutate(sample_id = as.character(sample_id),
         source = contig) %>%
  select(sample_id, normalized_depth, source)

alt_sum <- chr6ALT_reads_norm %>%
  mutate(sample_id = as.character(sample_id)) %>%
  group_by(sample_id) %>%
  summarise(normalized_depth = sum(normalized_depth), .groups = "drop") %>%
  mutate(source = "chr6_ALT_sum")

# figure width grows with the number of participants so the sample IDs stay
# legible (about 0.1 inch per participant, 7 to 18 inches); beyond 150 the IDs
# are dropped and the x axis is described by its ordering instead
n_s     <- length(sample_order)
fig_w   <- max(7, min(18, 1.5 + 0.1 * n_s))
show_id <- n_s <= 150
pt_size <- if (n_s > 50) 1.8 else 2.5
base_theme <- list(
  labs(x = if (show_id) "Sample ID" else "Participants, ordered by custom-contig depth",
       y = "Normalized Depth", color = "Source"),
  theme_minimal(),
  theme(axis.text.x = if (show_id) element_text(angle = 90, hjust = 1, vjust = 0.5, size = 6) else element_blank(),
        axis.ticks.x = element_blank(), panel.grid.major.x = element_blank(), panel.grid.minor.x = element_blank())
)

# Plot 1: custom_chr + individual ALT contigs
plot_alt_contigs <- bind_rows(custom_chr, alt_contigs) %>%
  mutate(sample_id = factor(sample_id, levels = sample_order)) %>%
  ggplot(aes(x = sample_id, y = normalized_depth, color = source)) +
  geom_point(size = pt_size) +
  scale_color_manual(values = c("custom_chr" = "black",
                                "chr6_GL000252v2_alt" = "#E69F00",
                                "chr6_GL000256v2_alt" = "#56B4E9")) +
  base_theme

# Plot 2: custom_chr + summed ALT contigs
plot_alt_sum <- bind_rows(custom_chr, alt_sum) %>%
  mutate(sample_id = factor(sample_id, levels = sample_order)) %>%
  ggplot(aes(x = sample_id, y = normalized_depth, color = source)) +
  geom_point(size = pt_size) +
  scale_color_manual(values = c("custom_chr" = "black",
                                "chr6_ALT_sum" = "#CC79A7")) +
  base_theme

cat("participants plotted:", n_s, "  figure width (in):", round(fig_w, 1), "\n")
for (nm in c("alt_contigs", "alt_sum")) {
  pl <- get(paste0("plot_", nm))
  ggsave(file.path(OUT_DIR, paste0("herv_depth_", nm, ".png")), pl, width = fig_w, height = 5, dpi = 300)
  ggsave(file.path(OUT_DIR, paste0("herv_depth_", nm, ".pdf")), pl, width = fig_w, height = 5)
}
cat("wrote herv_depth_alt_contigs.{png,pdf} and herv_depth_alt_sum.{png,pdf} in", OUT_DIR, "\n")
