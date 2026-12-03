#!/usr/bin/env Rscript
# 06_normalize_and_gmm_per_target.R
#
# Per-target chr6 ALT sum normalization + two-stage 3-category GMM.
# Called from step6 of run_herv_pipeline_master.q for each target
#
# Stage 1: absent vs present, by hard cutoff absent_threshold=0.1
#          on summed normalized depth.
# Stage 2: G=2 Mclust GMM on the present subset, sorted by mean
#          -> one_haplotype (lower) / both_haplotypes (higher).
#
# Usage:
#   Rscript 06_normalize_and_gmm_per_target.R \
#       <ALT_FILE> <RAND_FILE> <GMM_OUT> <PLOT_OUT> <DOSAGE_OUT> <TARGET>
#
# Args:
#   ALT_FILE   -- merged per-sample chr6 ALT region depth TSV (2 rows/sample)
#   RAND_FILE  -- merged per-sample random-region counts TSV (1 row/sample)
#   GMM_OUT    -- output TSV with category + GMM uncertainty
#   PLOT_OUT   -- output PNG histogram (3 categories + dashed cutoff lines)
#   DOSAGE_OUT -- output 2-col TSV (person_id, herv_dosage in {0,1,2})
#                 one row per participant (person_id, herv_dosage)
#   TARGET     -- label string (e.g. "ra", "sle", "master") for messages/titles


if (!requireNamespace("mclust", quietly = TRUE)) {
  message("mclust not found -- installing from CRAN (one-time, ~30s)")
  install.packages("mclust", repos = "https://cloud.r-project.org")
}

suppressPackageStartupMessages({
  library(tidyverse)
  library(mclust)
})

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 6) {
  stop("Usage: Rscript 06_normalize_and_gmm_per_target.R ",
       "<ALT_FILE> <RAND_FILE> <GMM_OUT> <PLOT_OUT> <DOSAGE_OUT> <TARGET>")
}
ALT_FILE   <- args[1]
RAND_FILE  <- args[2]
GMM_OUT    <- args[3]
PLOT_OUT   <- args[4]
DOSAGE_OUT <- args[5]
TARGET     <- args[6]

# ---- read inputs ----
chr6ALT_reads <- read_tsv(ALT_FILE,
  col_types = cols(sample_id = col_character()))
random_primary <- read_tsv(RAND_FILE,
  col_types = cols(sample_id = col_character())) %>%
  select(sample_id, random_read_count) %>%
  filter(!is.na(random_read_count)) %>%
  distinct(sample_id, .keep_all = TRUE)

all_samples    <- unique(chr6ALT_reads$sample_id)
missing_random <- setdiff(all_samples, random_primary$sample_id)
cat(sprintf("[%s] Samples in chr6 ALT file:      %d\n", TARGET, length(all_samples)))
cat(sprintf("[%s] Samples with random counts:    %d\n", TARGET,
            length(all_samples) - length(missing_random)))
cat(sprintf("[%s] Samples missing random counts: %d (dropped)\n", TARGET,
            length(missing_random)))

# ---- normalize per contig, then sum across the two chr6 ALT contigs ----
chr6ALT_norm <- chr6ALT_reads %>%
  inner_join(random_primary, by = "sample_id") %>%
  mutate(normalized_depth = read_count / random_read_count)

alt_sum <- chr6ALT_norm %>%
  group_by(sample_id) %>%
  summarise(read_count        = sum(read_count),
            random_read_count = first(random_read_count),
            normalized_depth  = sum(normalized_depth),
            .groups = "drop")

# ---- stage 1: absent vs present ----
absent_threshold <- 0.1
df_pres <- alt_sum %>% filter(normalized_depth >= absent_threshold)
df_abs  <- alt_sum %>% filter(normalized_depth <  absent_threshold)
cat(sprintf("[%s] absent  (depth < %.3f): %d\n", TARGET, absent_threshold, nrow(df_abs)))
cat(sprintf("[%s] present (G=2 GMM fit):  %d\n", TARGET, nrow(df_pres)))

# ---- stage 2: G=2 Mclust GMM on present ----
gmm_pres <- Mclust(df_pres$normalized_depth, G = 2)
cluster_order_pres <- order(gmm_pres$parameters$mean)
sorted_means       <- gmm_pres$parameters$mean[cluster_order_pres]
# Midpoint of the two component means as the visual one/both cutoff.
present_midpoint <- mean(sorted_means)

df_pres <- df_pres %>%
  mutate(cluster     = gmm_pres$classification,
         uncertainty = gmm_pres$uncertainty,
         category    = c("one_haplotype", "both_haplotypes")[
                         match(cluster, cluster_order_pres)])
df_abs <- df_abs %>%
  mutate(cluster = NA_integer_, uncertainty = NA_real_, category = "absent")

df_3 <- bind_rows(df_abs, df_pres) %>%
  mutate(category = factor(category,
           levels = c("absent","one_haplotype","both_haplotypes")))

cat(sprintf("\n[%s] GMM 3-category counts:\n", TARGET))
print(table(df_3$category))

# ---- write TSV ----
write_tsv(df_3, GMM_OUT)
cat(sprintf("\n[%s] Wrote: %s  (%d rows)\n", TARGET, GMM_OUT, nrow(df_3)))

# ---- histogram with category fill + dashed cutoff lines ----
p <- ggplot(df_3, aes(x = normalized_depth, fill = category)) +
  geom_histogram(bins = 30, alpha = 0.35, position = "identity",
                 color = "black", linewidth = 0.2) +
  geom_vline(xintercept = c(absent_threshold, present_midpoint),
             linetype = "dashed", color = "red", linewidth = 0.9) +
  # legend shows genotype-style labels (2026-11-06); category names in the
  # GMM_OUT / DOSAGE_OUT tables are unchanged
  scale_fill_manual(values = c(absent          = "gray70",
                               one_haplotype   = "steelblue",
                               both_haplotypes = "darkblue"),
                    labels = c(absent          = "0/0",
                               one_haplotype   = "0/1",
                               both_haplotypes = "1/1")) +
  labs(x = "chr6 ALT sum normalized depth",
       y = "Sample count",
       fill = "HERV insertion") +
  theme_minimal(base_size = 13)
# no title on the figure (manuscript version); the fit parameters go to a
# sidecar TSV next to the plot so the legend numbers are reproducible
write_tsv(tibble(target = TARGET, n = nrow(df_3),
                 n_absent = sum(df_3$category == "absent"),
                 n_one = sum(df_3$category == "one_haplotype"),
                 n_both = sum(df_3$category == "both_haplotypes"),
                 absent_threshold = absent_threshold,
                 mean_one = sorted_means[1], mean_both = sorted_means[2],
                 midpoint = present_midpoint),
          sub("\\.png$", ".fit_params.tsv", PLOT_OUT))
cat(sprintf("[%s] GMM means: one=%.3f both=%.3f midpoint=%.3f\n", TARGET,
            sorted_means[1], sorted_means[2], present_midpoint))

ggsave(PLOT_OUT, plot = p, width = 7, height = 5, dpi = 300)
ggsave(sub("\\.png$", ".pdf", PLOT_OUT), plot = p, width = 7, height = 5)
cat(sprintf("[%s] Wrote: %s\n", TARGET, PLOT_OUT))

# ---- category -> herv_dosage {0,1,2} -> DOSAGE_OUT ----
dosage_map <- c(absent = 0L, one_haplotype = 1L, both_haplotypes = 2L)
dosage <- df_3 %>%
  transmute(person_id   = sample_id,
            herv_dosage = unname(dosage_map[as.character(category)]))

cat(sprintf("\n[%s] herv_dosage distribution:\n", TARGET))
print(table(dosage$herv_dosage, useNA = "ifany"))

write_tsv(dosage, DOSAGE_OUT)
cat(sprintf("[%s] Wrote: %s  (%d rows)\n", TARGET, DOSAGE_OUT, nrow(dosage)))
