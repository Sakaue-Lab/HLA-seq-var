library(tidyverse)

# Assembly-BLAST HERV calls restricted to each haplotype's chr6 scaffold
# (the scaffold carrying HLA-DQB1 in the Immuannot calls).
# Haplotype labels carried through as-is (mat/pat or hap1/hap2).
#
# Output: herv_calls.tsv  ->  sample, haplotype, herv_status (present/absent)
# Console: genotype summary (hom_present / het / hom_absent)

DIR <- "/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast"
IMM <- "/mmfs1/gscratch/stergachislab/HPRC/HLA/Immuannot"
query_len <- 1004

blast <- read_tsv(file.path(DIR, "blast_results.txt"), show_col_types = FALSE)
pa    <- read_tsv(file.path(DIR, "presence_absence.txt"), show_col_types = FALSE)

hla <- c("HLAcalls_10_24_25_all.csv", "HLAcalls_newsamples.csv") %>%
  file.path(IMM, .) %>%
  keep(file.exists) %>%
  map_dfr(read_csv, show_col_types = FALSE) %>%
  mutate(filename = str_trim(filename)) %>%
  distinct()

# chr6 scaffold per haplotype from the HLA-DQB1 entry
chr6_scaffolds <- hla %>%
  filter(gene_name == "HLA-DQB1") %>%
  transmute(
    sample    = str_extract(filename, "^[^_]+"),
    haplotype = str_extract(filename, "(?<=_)(mat|pat|hap1|hap2)(?=_)"),
    scaffold  = contig_id
  ) %>%
  drop_na() %>%
  distinct()

# present = a hit on the chr6 scaffold with pident >= 99 and qcov >= 90
chr6_present <- blast %>%
  inner_join(chr6_scaffolds, by = c("sample", "haplotype", "scaffold"),
             relationship = "many-to-many") %>%
  filter(pident >= 99, (length / query_len) * 100 >= 90) %>%
  distinct(sample, haplotype) %>%
  mutate(herv_status = "present")

herv_calls <- pa %>%
  select(sample, haplotype) %>%
  left_join(chr6_present, by = c("sample", "haplotype")) %>%
  mutate(herv_status = replace_na(herv_status, "absent")) %>%
  arrange(sample, haplotype)

write_tsv(herv_calls, file.path(DIR, "herv_calls.tsv"))

# --- genotype summary ---
genotypes <- herv_calls %>%
  group_by(sample) %>%
  summarise(n_present = sum(herv_status == "present"), n_haps = n(), .groups = "drop") %>%
  mutate(genotype = case_when(
    n_haps < 2     ~ "incomplete",
    n_present == 2 ~ "hom_present",
    n_present == 1 ~ "het",
    TRUE           ~ "hom_absent"
  ))

cat("Samples:", nrow(genotypes), "  Haplotypes:", nrow(herv_calls), "\n")
cat("HERV allele frequency:", round(sum(herv_calls$herv_status == "present") / nrow(herv_calls), 3), "\n\n")
print(count(genotypes, genotype), n = Inf)

# haplotypes with no Immuannot DQB1 call: chr6 scaffold undefined, so called absent
no_anchor <- anti_join(herv_calls, chr6_scaffolds, by = c("sample", "haplotype"))
cat("\nHaplotypes without an Immuannot DQB1 anchor (called absent):", nrow(no_anchor), "\n")
if (nrow(no_anchor) > 0) print(no_anchor, n = Inf)
