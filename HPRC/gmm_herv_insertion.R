library(dplyr)
library(ggplot2)
library(mclust)
# visualize read counts from random regions across 22 chromosomes in box plots
counts <- read.table("/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/all_random_counts.txt",
                     col.names = c("chr", "start", "end", "count", "sample"))

counts$chr <- factor(counts$chr, levels = paste0("chr", 1:22))
rm_chr4_region <- counts %>% filter(count < 2000)
ggplot(rm_chr4_region, aes(x = chr, y = count)) +
  geom_boxplot(fill = "steelblue") +
  labs(x = "Chromosome", y = "Count",
       title = "Read Count for randomly selected 1004bp regions (20 per chr)") +
  theme_minimal() +
  theme(axis.text.x = element_text(angle = 90, hjust = 1))

# take the median for each chromosome and then take the median again across chromosomes
chr_medians <- counts %>%
  group_by(sample, chr) %>%
  summarise(median_count = median(count), .groups = "drop")

# Median across chromosomes per sample
sample_medians <- chr_medians %>%
  group_by(sample) %>%
  summarise(median_random = median(median_count), .groups = "drop")

# merge with custom contig mapped reads and compute normalized depth
bwa_results <- read.csv("/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/custom_mapped_reads.csv")
results <- merge(sample_medians, bwa_results,
                 by.x = "sample", by.y = "Sample")

results$Normalized_Depth <- results$Mapped_Reads / results$median_random
write.csv(results,
          "/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/normalized_results_median.csv",
          row.names = FALSE)

# Gaussian mixture model classification
# Fit with 3 components
gmm <- Mclust(results$Normalized_Depth, G = 3)

# Also check auto-selected number of clusters
gmm_auto <- Mclust(results$Normalized_Depth)
cat("Auto-selected clusters:", gmm_auto$G, "\n\n")

results$cluster <- gmm$classification
results$uncertainty <- gmm$uncertainty

means <- gmm$parameters$mean
cluster_order <- order(means)
labels <- c("absent", "one_haplotype", "both_haplotypes")
results$category <- labels[match(results$cluster, cluster_order)]

# calculate cutoffs 
sorted_means <- sort(means)
cutoff_1 <- (sorted_means[1] + sorted_means[2]) / 2
cutoff_2 <- (sorted_means[2] + sorted_means[3]) / 2

# plot
herv_labels <- c(absent = "0/0", one_haplotype = "0/1", both_haplotypes = "1/1")

results_update <- results %>% filter(!sample %in% c("HG00097", "HG00099", "HG00126")) # these 3 samples without herv is not in the list provided to us
results_update$category <- factor(results_update$category,
                                  levels = c("absent", "one_haplotype", "both_haplotypes"))

p <- ggplot(results_update,
            aes(x = Normalized_Depth,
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
  # same palette as the All of Us histogram (06_normalize_and_gmm_chr6ALT_sum_per_target.R)
  # legend shows genotype-style labels (2026-11-06); the internal category
  # names in the CSV are unchanged
  scale_fill_manual(values = c(
    absent = "gray70",
    one_haplotype = "steelblue",
    both_haplotypes = "darkblue"
  ), labels = herv_labels) +
  scale_color_manual(values = c(
    absent = "gray40",
    one_haplotype = "steelblue4",
    both_haplotypes = "darkblue"
  ), labels = herv_labels) +
  labs(x = "Normalized depth",
       y = "Sample Count",
       fill = "HERV insertion",
       color = "HERV insertion") +
  theme_minimal(base_size = 13)

p

# ---- save at print resolution (added 2026-11-05) ----
FIG_DIR <- "/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/figures"
dir.create(FIG_DIR, showWarnings = FALSE)
ggsave(file.path(FIG_DIR, "hprc_herv_gmm_histogram.png"), p, width = 7, height = 5, dpi = 300)
ggsave(file.path(FIG_DIR, "hprc_herv_gmm_histogram.pdf"), p, width = 7, height = 5)
cat("wrote", file.path(FIG_DIR, "hprc_herv_gmm_histogram.{png,pdf}"), "\n")
