#!/usr/bin/env Rscript
# Pull demographics for any list of person_ids.
#
# Input:  a text file with one person_id per line, OR a TSV with a `person_id` column.
# Output: TSV with person_id, year_of_birth, sex_at_birth, dragen_sex_ploidy, ancestry, age_now. (sex_at_birth is the AoU Basics survey self-report; kept for audit but the downstream phenotype builder uses dragen_sex_ploidy (genetic) for `is_male`.
# AoU pre-analyzed genetic ancestry from echo_v4_r2.ancestry_preds.tsv

suppressPackageStartupMessages({
  library(bigrquery)
  library(tidyverse)
  library(glue)
})

cdr     <- "wb-silky-artichoke-2408.C2024Q3R8"
billing <- Sys.getenv("GOOGLE_PROJECT")   # AoU workspace billing project
if (!nzchar(billing)) stop("Set GOOGLE_PROJECT env var to your AoU workspace billing project")

sample_list_dir <- "~/workspace/hg38-custom-ref/pheno/sample_list"
dir.create(sample_list_dir, recursive = TRUE, showWarnings = FALSE)

args <- commandArgs(trailingOnly = TRUE)
in_file  <- ifelse(length(args) >= 1, args[1], stop("Provide an input file"))
out_file <- ifelse(length(args) >= 2, args[2],
                   file.path(sample_list_dir, "demographics.tsv"))

# Accept TSV (with person_id column) or one-ID-per-line txt
ids <- if (str_detect(in_file, "\\.tsv$")) {
  read_tsv(in_file, col_types = cols(person_id = col_character()))$person_id
} else {
  read_lines(in_file) %>% str_trim() %>% discard(~.x == "")
}
ids <- unique(ids)
cat(sprintf("Input person_ids: %d\n", length(ids)))

# Chunk IN-lists: BQ accepts very large IN() but 10k per chunk is comfortable.
chunk_size <- 10000L
chunks <- split(ids, ceiling(seq_along(ids) / chunk_size))

pull_chunk <- function(chunk) {
  id_list <- paste(chunk, collapse = ", ")
  sql <- glue("
    SELECT p.person_id,
           p.year_of_birth,
           sc.concept_name AS sex_at_birth
    FROM `{cdr}.person` p
    LEFT JOIN `{cdr}.concept` sc ON sc.concept_id = p.sex_at_birth_concept_id
    WHERE p.person_id IN ({id_list})
  ")
  bq_project_query(billing, sql) %>% bq_table_download()
}

cat(sprintf("Querying in %d chunk(s)...\n", length(chunks)))
demo <- map_dfr(chunks, pull_chunk)

# Add age as of the current year (person.birth_datetime is often censored in
# AoU; year_of_birth is the safest available granularity).
demo <- demo %>%
  mutate(person_id = as.character(person_id),
         age_now   = as.integer(format(Sys.Date(), "%Y")) - year_of_birth)

cat(sprintf("Demographics returned: %d / %d persons\n",
            nrow(demo), length(ids)))

# Report missingness
missing <- setdiff(ids, demo$person_id)
if (length(missing) > 0) {
  cat(sprintf("WARNING: %d person_ids had no `person` row (first 10):\n",
              length(missing)))
  print(head(missing, 10))
}

# ---- Genetic ancestry from AoU echo_v4_r2 ----
# Same file used in 01_create_sample_list_by_ancestry.bash and
# 06_normalize_and_gmm_chr6ALT_sum.R. Column 1 = sample_id (may contain
# underscores), column 2 = ancestry label (afr/amr/eas/eur/mid/sas/oth).
#
# Streamed via `gsutil cat` (same pattern as the other scripts in this repo).
# Streaming is more reliable than `gsutil cp` against the controlled-access
# bucket and sidesteps the tmpfs write issues.
#
# On first run the streamed TSV is written to a local cache (trimmed to just
# the two columns we use, ~a few MB instead of ~800 MB). Subsequent runs read
# the cache directly. Set FORCE_ANCESTRY_REFRESH=1 to re-stream.
ancestry_gcs   <- "gs://vwb-aou-datasets-controlled/v8/wgs/short_read/snpindel/aux/ancestry/echo_v4_r2.ancestry_preds.tsv"
ancestry_cache <- path.expand(file.path(sample_list_dir, "ancestry_preds_min.tsv"))

force_refresh <- isTRUE(nchar(Sys.getenv("FORCE_ANCESTRY_REFRESH")) > 0 &&
                       Sys.getenv("FORCE_ANCESTRY_REFRESH") != "0")

if (!file.exists(ancestry_cache) || force_refresh) {
  cat(sprintf("\nStreaming ancestry from controlled-access source:\n  %s\n",
              ancestry_gcs))
  ancestry <- read_tsv(
      pipe(sprintf("gsutil -u %s cat '%s'", billing, ancestry_gcs)),
      col_types = cols(.default = col_character())
    ) %>%
    select(1, 2) %>%
    rename(person_id = 1, ancestry = 2) %>%
    mutate(person_id = str_remove_all(person_id, "_"))
  write_tsv(ancestry, ancestry_cache)
  cat(sprintf("Cached trimmed ancestry (%d rows) -> %s\n",
              nrow(ancestry), ancestry_cache))
} else {
  cat(sprintf("\nUsing local cached ancestry file: %s\n", ancestry_cache))
  ancestry <- read_tsv(ancestry_cache,
                       col_types = cols(person_id = col_character(),
                                        ancestry  = col_character()))
}

demo <- demo %>% left_join(ancestry, by = "person_id")

# ---- DRAGEN genetic sex from AoU genomics_metrics ----
# Per-sample DRAGEN QC dump in the same controlled-access aux/ tree. Has
# research_id, sex_at_birth (redundant with `person`), dragen_sex_ploidy
# (XX/XY/XXY/...), coverage, contamination metrics. We only keep the two
# columns we use here. Cached to disk like the ancestry table; refresh with
# FORCE_GENMETRICS_REFRESH=1.
genmetrics_gcs   <- "gs://vwb-aou-datasets-controlled/v8/wgs/short_read/snpindel/aux/qc/genomics_metrics_Dec142023_1859_02_tz0000.tsv"
genmetrics_cache <- path.expand(file.path(sample_list_dir, "genomics_metrics_min.tsv"))

force_gm_refresh <- isTRUE(nchar(Sys.getenv("FORCE_GENMETRICS_REFRESH")) > 0 &&
                          Sys.getenv("FORCE_GENMETRICS_REFRESH") != "0")

if (!file.exists(genmetrics_cache) || force_gm_refresh) {
  cat(sprintf("\nStreaming genomics metrics (DRAGEN sex ploidy) from:\n  %s\n",
              genmetrics_gcs))
  gm <- read_tsv(
      pipe(sprintf("gsutil -u %s cat '%s'", billing, genmetrics_gcs)),
      col_types = cols(.default = col_character())
    ) %>%
    select(person_id = research_id, dragen_sex_ploidy) %>%
    mutate(person_id = as.character(person_id))
  write_tsv(gm, genmetrics_cache)
  cat(sprintf("Cached trimmed genomics metrics (%d rows) -> %s\n",
              nrow(gm), genmetrics_cache))
} else {
  cat(sprintf("\nUsing local cached genomics metrics: %s\n", genmetrics_cache))
  gm <- read_tsv(genmetrics_cache,
                 col_types = cols(person_id = col_character(),
                                  dragen_sex_ploidy = col_character()))
}

demo <- demo %>% left_join(gm, by = "person_id")

cat("\nSex at birth (self-reported) distribution:\n")
print(table(demo$sex_at_birth, useNA = "ifany"))
cat("\nDRAGEN sex ploidy (genetic) distribution:\n")
print(table(demo$dragen_sex_ploidy, useNA = "ifany"))
cat("\nReported vs genetic concordance (Male/Female only):\n")
print(table(self = demo$sex_at_birth, dragen = demo$dragen_sex_ploidy,
            useNA = "ifany"))
cat("\nAncestry distribution:\n")
print(table(demo$ancestry, useNA = "ifany"))
cat("\nAge summary:\n")
print(summary(demo$age_now))

write_tsv(demo, out_file)
cat(sprintf("\nWrote: %s\n", out_file))
