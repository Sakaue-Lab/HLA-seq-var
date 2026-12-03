library(seqinr)
library(ggplot2)
library(reshape2)
library(RColorBrewer)
library(grid)
library(gridExtra)

seqvar_dir <- Sys.getenv("SEQVAR_DIR", "~/seq-var")   # same folder as HERV_sequence_analysis.bash
aln_file <- file.path(seqvar_dir, "out_fa", "combined.aln.fa")

seqs_raw <- seqinr::read.fasta(aln_file, seqtype = "DNA", forceDNAtolower = TRUE)
seq_names <- names(seqs_raw)
# Shorten names for plotting: keep sample ID + haplotype
short_names <- sub("\\..*", "", seq_names)

# Build character matrix (rows = sequences, cols = positions)
aln_mat <- do.call(rbind, lapply(seqs_raw, function(s) toupper(as.character(s))))
rownames(aln_mat) <- short_names
n_seq <- nrow(aln_mat)
n_pos <- ncol(aln_mat)

# majority rule consensus
consensus <- character(n_pos)
consensus_support <- numeric(n_pos)  # fraction supporting the consensus call

for (j in seq_len(n_pos)) {
  col <- aln_mat[, j]
  # Count all characters including gaps; majority rules
  freq <- sort(table(col), decreasing = TRUE)
  consensus[j] <- names(freq)[1]
  consensus_support[j] <- as.numeric(freq[1]) / n_seq
}

consensus_seq <- paste(consensus, collapse = "")

# write consensus into fa file
consensus_out <- file.path(dirname(aln_file), "consensus_majority.fa")
writeLines(c(">consensus_majority", consensus_seq), consensus_out)

# mismatch variant positions
is_variant <- apply(aln_mat, 2, function(col) length(unique(col)) > 1)
variant_positions <- which(is_variant)

# match/mismatch matrix:
match_mat <- matrix("Match", nrow = n_seq, ncol = n_pos)
for (i in seq_len(n_seq)) {
  for (j in seq_len(n_pos)) {
    if (aln_mat[i, j] == consensus[j]) {
      match_mat[i, j] <- "Match"
    } else if (aln_mat[i, j] == "-") {
      match_mat[i, j] <- "Gap"
    } else {
      match_mat[i, j] <- "Mismatch"
    }
  }
}
rownames(match_mat) <- short_names

# figure showing match/mismatch
df_full <- match_mat %>%
  as_tibble(.name_repair = ~as.character(seq_len(n_pos))) %>%
  mutate(Sequence = short_names) %>%
  pivot_longer(-Sequence, names_to = "Position", values_to = "Status") %>%
  mutate(
    Position = as.integer(Position),
    Sequence = factor(Sequence, levels = rev(short_names))
  )

colors_status <- c("Match" = "#2166AC", "Mismatch" = "#D6604D", "Gap" = "#F0F0F0")

sample_borders <- seq(0.5, n_seq + 0.5, by = 1)
p_overview <- df_full %>%
  ggplot(aes(x = Position, y = Sequence, fill = Status)) +
  geom_raster() +
  geom_hline(yintercept = sample_borders, color = "white", linewidth = 0.4) +
  scale_fill_manual(values = colors_status) +
  scale_x_continuous(expand = c(0, 0),
                     breaks = seq(0, n_pos, by = 100)) +
  labs(title = "Alignment Matches & Mismatches vs. Consensus",
       subtitle = sprintf("%d sequences | %d bases | %d variant sites",
                          n_seq, n_pos, length(variant_positions)),
       x = "Alignment Position",
       y = "Samples", fill = NULL) +
  theme_minimal(base_size = 11) +
  theme(
    plot.title = element_text(face = "bold", size = 14),
    axis.text.y = element_text(size = 7, family = "mono"),
    panel.grid = element_blank(),
    legend.position = "top"
  )


ggsave(
  filename = file.path(seqvar_dir, "out_fa", "alignment_consensus.png"),
  plot = p_overview,
  width = 14,
  height = 6,
  units = "in",
  dpi = 300
)

# figure showing variation positions
# df with only positions with variation
cons_label <- "CONSENSUS SEQ"

df_var <- aln_mat[, variant_positions, drop = FALSE] %>%
  `colnames<-`(variant_positions) %>%
  as_tibble(.name_repair = ~as.character(variant_positions)) %>%
  mutate(Sequence = short_names) %>%
  # Add consensus as an extra row
  bind_rows(
    tibble(
      Sequence = cons_label,
      !!!setNames(as.list(consensus[variant_positions]), as.character(variant_positions))
    )
  ) %>%
  mutate(Sequence = factor(Sequence, levels = c(rev(short_names), cons_label))) %>%
  pivot_longer(-Sequence, names_to = "Position", values_to = "Base") %>%
  mutate(Position = factor(Position, levels = as.character(variant_positions)))

base_colors <- c("A" = "#E41A1C", "T" = "#377EB8",
                 "G" = "#4DAF4A", "C" = "#984EA3",
                 "-" = "#F0F0F0")

p_variant <- df_var %>%
  ggplot(aes(x = Position, y = Sequence, fill = Base)) +
  geom_tile(color = "white", linewidth = 0.3) +
  geom_text(aes(label = Base), size = 2.8, color = "white", fontface = "bold") +
  scale_fill_manual(values = base_colors, na.value = "grey80") +
  labs(
    title = "Variant Positions",
    x = "Alignment Position",
    y = "Samples", fill = NULL
  ) +
  theme_minimal(base_size = 11) +
  theme(
    plot.title = element_text(face = "bold", size = 14),
    axis.text.y = element_text(size = 7, family = "mono"),
    axis.text.x = element_text(hjust = 1, size = 7),
    panel.grid = element_blank(),
    legend.position = "top"
  )

ggsave(
  filename = file.path(seqvar_dir, "out_fa", "variation_position.png"),
  plot = p_overview,
  width = 14,
  height = 6,
  units = "in",
  dpi = 300
)