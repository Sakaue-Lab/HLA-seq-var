#!/usr/bin/env Rscript

# Sequencing depth normalization and Gaussian Mixture Model classification
# inputs (from merge_read_counts.bash): all_random_counts.txt; custom_mapped_reads.txt 

library(dplyr)
library(ggplot2)
library(mclust)

# config, input files
dir <- "/home/rstudio/herv_seq/normalize_depth"
options(scipen = 999)

random_counts <- file.path(dir, "all_random_counts.txt")
custom_counts  <- file.path(dir, "custom_mapped_reads.txt")
ran_counts <- read.table(random_counts, header = T)
cust_counts <- read.table(custom_counts, header = T)
ran_counts$chr <- factor(ran_counts$chr, levels = paste0("chr", 1:22))

# normalize depth: median of median
# median count per chromosome per sample
chr_medians <- ran_counts %>%
  group_by(sample, chr) %>%
  summarise(median_count = median(count), .groups = "drop")

# median across chromosomes for each sample (median read depth for each sample)
sample_medians <- chr_medians %>%
  group_by(sample) %>%
  summarise(median_random = median(median_count), .groups = "drop")

# merge with custom_chr mapped reads
results <- merge(sample_medians, cust_counts, by = "sample")

# normalize: custom_chr reads / median random region reads
results$normalized_depth <- results$mapped_reads / results$median_random

# GMM 
# fit with 3 components (absent, one_haplotype, both_haplotypes)
gmm <- Mclust(results$normalized_depth, G = 3)

# auto-select number of clusters
# gmm_auto <- Mclust(results$normalized_depth)
# cat("  Auto-selected clusters:", gmm_auto$G, "\n")

# classify samples
results$cluster <- gmm$classification
results$uncertainty <- gmm$uncertainty

# Label clusters by ascending mean
means <- gmm$parameters$mean
cluster_order <- order(means)
labels <- c("absent", "one_haplotype", "both_haplotypes")
results$category <- labels[match(results$cluster, cluster_order)]

# Calculate cutoffs between clusters (midpoint between adjacent means)
sorted_means <- sort(means)
cutoff_1 <- (sorted_means[1] + sorted_means[2]) / 2
cutoff_2 <- (sorted_means[2] + sorted_means[3]) / 2

cat("  GMM means:", round(sorted_means, 2), "\n")
cat("  Cutoff 1 (absent/one_haplotype):", round(cutoff_1, 2), "\n")
cat("  Cutoff 2 (one_haplotype/both_haplotypes):", round(cutoff_2, 2), "\n")


results$category <- factor(results$category,
                           levels = c("absent", "one_haplotype", "both_haplotypes"))

# GMM histogram
p_hist <- ggplot(results,
                 aes(x = normalized_depth,
                     fill = category,
                     color = category)) +
  geom_histogram(bins = 30,
                 alpha = 0.35,
                 position = "identity",
                 color = "black",
                 linewidth = 0.2) +
  geom_vline(xintercept = cutoff_1,
             linetype = "dashed",
             color = "red",
             linewidth = 0.9) +
  geom_vline(xintercept = cutoff_2,
             linetype = "dashed",
             color = "red",
             linewidth = 0.9) +
  scale_fill_manual(values = c(
    absent = "gray70",
    one_haplotype = "steelblue",
    both_haplotypes = "darkgreen"
  )) +
  scale_color_manual(values = c(
    absent = "gray40",
    one_haplotype = "steelblue4",
    both_haplotypes = "darkgreen"
  )) +
  labs(x = "Normalized depth",
       y = "Sample Count",
       fill = "Category",
       color = "Category",
       title = "Gaussian mixture model for HERV insertion") +
  theme_minimal(base_size = 13)