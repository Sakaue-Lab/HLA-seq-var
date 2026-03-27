#!/usr/bin/env Rscript
# Normalize custom contig read counts and classify HERV insertion via GMM
#
library(tidyverse)
library(mclust)

df <- read_tsv("./workspace/hg38-custom-ref/03_27_2026_completed_herv.tsv",
               col_types = cols(sample_id = col_character()))

df_complete <- df %>%
  filter(!is.na(random_read_count) & !is.na(custom_read_count))
# samples with both counts:
nrow(df_complete)

# normalize: custom_read_count / random_read_count
df_complete <- df_complete %>%
  mutate(normalized_depth = custom_read_count / random_read_count)

# normalized depth range: 
min(df_complete$normalized_depth)
max(df_complete$normalized_depth)

# custom reads range
min(df_complete$custom_read_count)
max(df_complete$custom_read_count)

hist(df_complete$custom_read_count)

# GMM
gmm <- Mclust(df_complete$normalized_depth, G = 3)

# Also check auto-selected number of clusters
gmm_auto <- Mclust(df_complete$normalized_depth)
cat(sprintf("Auto-selected clusters: %d\n", gmm_auto$G))
cat(sprintf("Forced 3-cluster means: %s\n",
            paste(round(sort(gmm$parameters$mean), 3), collapse = ", ")))

# GMM; try 2 clusers
gmm <- Mclust(df_complete$normalized_depth, G = 2)

# Assign clusters and labels
df_complete <- df_complete %>%
  mutate(
    cluster = gmm$classification,
    uncertainty = gmm$uncertainty
  )

# Label clusters by sorted means: lowest = absent, middle = one_haplotype, highest = both
means <- gmm$parameters$mean
cluster_order <- order(means)
labels <- c("absent", "present")
#labels <- c("absent", "one_haplotype", "both_haplotypes")

# cutoff between 2 cluster means
df_complete <- df_complete %>%
  mutate(category = labels[match(cluster, cluster_order)],
         category = factor(category, levels = labels))

sorted_means <- sort(means)
cutoff_1 <- (sorted_means[1] + sorted_means[2]) / 2
cutoff_1

# save
#write_tsv(df_complete, "normalized_gmm_results.tsv")
#cat("\nSaved: normalized_gmm_results.tsv\n")

# GMM histogram

p <- ggplot(df_complete,
            aes(x = normalized_depth,
                fill = category)) +
  geom_histogram(bins = 30,
                 alpha = 0.35,
                 position = "identity",
                 color = "black",
                 linewidth = 0.2) +
  geom_vline(xintercept = cutoff_1,
             linetype = "dashed",
             color = "red",
             linewidth = 0.9) +
  scale_fill_manual(values = c(
    absent = "gray70",
    present = "steelblue"
  )) +
  labs(x = "Custom contig normalized depth",
       y = "Sample Count",
       fill = "Category",
       title = "Gaussian mixture model for HERV insertion (AoU n=198)") +
  theme_minimal(base_size = 13)

# ggsave("normalized_gmm_histogram.pdf", p, width = 10, height = 6)
# cat("Saved: normalized_gmm_histogram.pdf\n")

########## GMM with 3 clusters
gmm3 <- Mclust(df_complete$normalized_depth, G = 3)

cat(sprintf("3-cluster means: %s\n",
            paste(round(sort(gmm3$parameters$mean), 3), collapse = ", ")))

df_complete_3 <- df_complete %>%
  select(-cluster, -uncertainty, -category) %>%
  mutate(
    cluster = gmm3$classification,
    uncertainty = gmm3$uncertainty
  )

# Label: lowest = absent, middle = one_haplotype, highest = both_haplotypes
means3 <- gmm3$parameters$mean
cluster_order3 <- order(means3)
labels3 <- c("absent", "one_haplotype", "both_haplotypes")

df_complete_3 <- df_complete_3 %>%
  mutate(category = labels3[match(cluster, cluster_order3)],
         category = factor(category, levels = labels3))

# cutoffs between cluster means
sorted_means3 <- sort(means3)
cutoff3_1 <- (sorted_means3[1] + sorted_means3[2]) / 2
cutoff3_2 <- (sorted_means3[2] + sorted_means3[3]) / 2
cat(sprintf("3-cluster cutoffs: %.4f, %.4f\n", cutoff3_1, cutoff3_2))

# counts per category (3 clusters)
table(df_complete_3$category)

# GMM 3-cluster histogram
p3 <- ggplot(df_complete_3,
             aes(x = normalized_depth,
                 fill = category)) +
  geom_histogram(bins = 30,
                 alpha = 0.35,
                 position = "identity",
                 color = "black",
                 linewidth = 0.2) +
  geom_vline(xintercept = c(cutoff3_1, cutoff3_2),
             linetype = "dashed",
             color = "red",
             linewidth = 0.9) +
  scale_fill_manual(values = c(
    absent = "gray70",
    one_haplotype = "steelblue",
    both_haplotypes = "darkblue"
  )) +
  labs(x = "Custom contig normalized depth",
       y = "Sample Count",
       fill = "Category",
       title = "GMM 3-cluster classification (AoU n=93)") +
  theme_minimal(base_size = 13)

#ggsave("normalized_gmm_3cluster_histogram.pdf", p3, width = 10, height = 6)
#cat("Saved: normalized_gmm_3cluster_histogram.pdf\n")


########## ancestry
# extract ancestry from AoU ancestry file
ancestry_file <- "gs://vwb-aou-datasets-controlled/v8/wgs/short_read/snpindel/aux/ancestry/echo_v4_r2.ancestry_preds.tsv"

ancestry <- read_tsv(pipe(sprintf("gsutil -u wb-cordial-walnut-9234 cat '%s'", ancestry_file)),
                     col_types = cols(.default = col_character()))

# join ancestry to df_complete by sample_id
ancestry <- ancestry %>%
  select(1, 2) %>%
  rename(sample_id = 1, ancestry = 2) %>%
  mutate(sample_id = str_remove_all(sample_id, "_"))

df_complete_ancestry <- df_complete %>%
  mutate(sample_id = as.character(sample_id)) %>%
  left_join(ancestry, by = "sample_id")

# counts per ancestry
table(df_complete_ancestry$ancestry)

# counts per ancestry x category
table(df_complete_ancestry$ancestry, df_complete_ancestry$category)

##########
# Raw custom read count histogram 
p_raw <- ggplot(df_complete_ancestry,
                aes(x = custom_read_count)) +
  geom_histogram(bins = 30,
                 fill = "steelblue",
                 alpha = 0.7,
                 color = "black",
                 linewidth = 0.2) +
  labs(x = "Custom contig read count",
       y = "Sample Count",
       title = "custom contig read counts (AoU n=198)") +
  theme_minimal(base_size = 13)
p_raw + facet_wrap(~ancestry)

p_random <- ggplot(df_complete,
                   aes(x = random_read_count)) +
  geom_histogram(bins = 30,
                 fill = "steelblue",
                 alpha = 0.7,
                 color = "black",
                 linewidth = 0.2) +
  labs(x = "Random read count",
       y = "Sample Count",
       title = "Random read counts (AoU n=198)") +
  theme_minimal(base_size = 13)

# custom read count histogram colored by ancestry (stacked)
p_raw_ancestry <- ggplot(df_complete_ancestry,
                         aes(x = custom_read_count, fill = ancestry)) +
  geom_histogram(bins = 30,
                 alpha = 0.7,
                 color = "black",
                 linewidth = 0.2,
                 position = "stack") +
  scale_fill_manual(values = c(
    afr = "#E41A1C",
    amr = "#377EB8",
    eas = "#4DAF4A"
  )) +
  labs(x = "Custom contig read count",
       y = "Sample Count",
       fill = "Ancestry",
       title = "Custom contig read counts by ancestry (AoU n=198)") +
  theme_minimal(base_size = 13)

# normalized depth histogram colored by ancestry (stacked)
p_norm_ancestry <- ggplot(df_complete_ancestry,
                          aes(x = normalized_depth, fill = ancestry)) +
  geom_histogram(bins = 30,
                 alpha = 0.7,
                 color = "black",
                 linewidth = 0.2,
                 position = "stack") +
  scale_fill_manual(values = c(
    afr = "#E41A1C",
    amr = "#377EB8",
    eas = "#4DAF4A"
  )) +
  labs(x = "Custom contig normalized depth",
       y = "Sample Count",
       fill = "Ancestry",
       title = "Normalized depth by ancestry (AoU n=198)") +
  theme_minimal(base_size = 13)

