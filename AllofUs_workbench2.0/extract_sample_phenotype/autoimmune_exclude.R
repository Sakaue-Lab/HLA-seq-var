library(bigrquery)
library(tidyverse)
library(glue)

# Build a union exclusion set of any autoimmune-disease persons.
#
# Terminology note:
#   "Disease group" here means a parent concept in the OMOP/SNOMED
#   hierarchy — e.g., "Rheumatoid arthritis" (4035611) is the parent of
#   31 more specific RA concepts. Nothing to do with genetic ancestry
#   (afr/amr/eur/...); the OMOP column is just named `ancestor_concept_id`.
#
# Strategy:
#   1. Pull all descendants of SNOMED "Autoimmune disease" (concept_id 134442).
#   2. UNION with descendants of a curated list of high-prevalence autoimmune
#      disease groups that have historically been incompletely captured under
#      134442 (T1D, Hashimoto's, Graves', IBD, psoriasis, celiac, etc.).
#   3. Pull all person_ids with any of those concepts in condition_occurrence.
#   4. Write per-disease-group summary counts so gaps are easy to spot.
#
# Output: autoimmune_exclude_persons.tsv       (one row per person_id)
#         autoimmune_disease_group_summary.tsv (one row per disease group)
cdr     <- "wb-silky-artichoke-2408.C2024Q3R8"
billing <- Sys.getenv("GOOGLE_PROJECT")   # AoU workspace billing project
bucket  <- Sys.getenv("USER_BUCKET")      # your GCS bucket, e.g. gs://your-bucket-name
if (!nzchar(billing)) stop("Set GOOGLE_PROJECT env var to your AoU workspace billing project")
if (!nzchar(bucket))  stop("Set USER_BUCKET env var to your GCS bucket (e.g. gs://your-bucket-name)")

# ---- Curated disease-group list ----
# concept_id is the parent ("ancestor") concept in OMOP/SNOMED.
# Verify each with:
#   SELECT concept_name FROM `{cdr}.concept` WHERE concept_id = X
disease_groups <- tibble::tribble(
  ~label,                          ~concept_id,
  "autoimmune_disease",            134442L,     # SNOMED 85828009
  "type_1_diabetes",               201254L,
  "hashimotos_thyroiditis",        140673L,
  "graves_disease",                139727L,
  "crohns_disease",                201606L,
  "ulcerative_colitis",             81893L,
  "psoriasis",                     140168L,
  "celiac_disease",                194992L,
  "ankylosing_spondylitis",       4333330L,
  "sjogrens_syndrome",             254443L,
  "systemic_sclerosis",           4049214L,
  "myasthenia_gravis",             376938L,
  "autoimmune_hepatitis",         4267867L,
  "rheumatoid_arthritis",         4035611L,     # already have dedicated script
  "systemic_lupus_erythematosus",  257628L,
  "multiple_sclerosis",            374919L
)

# ---- Step 1: descendants for each disease group ----
get_descendants <- function(parent_concept_id) {
  sql <- glue("
    SELECT DISTINCT ca.descendant_concept_id AS concept_id,
           c.concept_name
    FROM `{cdr}.concept_ancestor` ca
    JOIN `{cdr}.concept` c ON c.concept_id = ca.descendant_concept_id
    WHERE ca.ancestor_concept_id = {parent_concept_id}
      AND c.standard_concept = 'S'
      AND c.invalid_reason IS NULL
  ")
  tryCatch({
    bq_project_query(billing, sql) %>% bq_table_download()
  }, error = function(e) {
    message(sprintf("  ERROR on parent concept %s: %s", parent_concept_id, e$message))
    tibble(concept_id = integer(0), concept_name = character(0))
  })
}

# Explicit loop (clearer error attribution than map()).
cat("Pulling descendants per disease group...\n")
desc_list <- disease_groups
desc_list$descendants   <- vector("list", nrow(desc_list))
desc_list$n_descendants <- integer(nrow(desc_list))

for (i in seq_len(nrow(desc_list))) {
  cat(sprintf("  [%d/%d] %s (concept_id=%s) ... ",
              i, nrow(desc_list),
              desc_list$label[i],
              desc_list$concept_id[i]))
  d <- get_descendants(desc_list$concept_id[i])
  desc_list$descendants[[i]] <- d
  desc_list$n_descendants[i] <- nrow(d)
  cat(sprintf("%d descendants\n", nrow(d)))
}

print(desc_list %>% select(label, concept_id, n_descendants))

# Flatten to (label, concept_id, concept_name); preserve which disease group
# first contributed each concept (for the summary).
all_concepts <- desc_list %>%
  select(label, descendants) %>%
  unnest(descendants) %>%
  distinct(concept_id, .keep_all = TRUE)     # dedupe: first group wins

cat(sprintf("Total unique concepts across all disease groups: %d\n",
            nrow(all_concepts)))

# ---- Step 2: condition_occurrence -> person_ids ----
# Chunk the ID list if large (BigQuery IN-clause handles ~10k fine).
id_list <- paste(all_concepts$concept_id, collapse = ", ")
person_sql <- glue("
  SELECT co.person_id,
         co.condition_concept_id,
         MIN(co.condition_start_date) AS first_date,
         COUNT(*) AS n_occurrences
  FROM `{cdr}.condition_occurrence` co
  WHERE co.condition_concept_id IN ({id_list})
  GROUP BY co.person_id, co.condition_concept_id
")

cat("Querying condition_occurrence...\n")
cases <- bq_project_query(billing, person_sql) %>% bq_table_download()
cat(sprintf("Rows returned: %d\n", nrow(cases)))

# Annotate rows with which disease-group label contributed the concept
cases <- cases %>%
  left_join(all_concepts %>% select(concept_id, label, concept_name),
            by = c("condition_concept_id" = "concept_id"))

# ---- Step 3: per-disease-group summary counts ----
# Each row = one parent disease. Tells you how many persons were captured
# under each branch of the disease-group tree. Useful QC: a disease group
# with 0 persons likely has a wrong concept_id for this CDR.
summary_tbl <- cases %>%
  group_by(label) %>%
  summarise(n_persons = n_distinct(person_id),
            n_concepts_hit = n_distinct(condition_concept_id),
            .groups = "drop") %>%
  right_join(disease_groups %>% select(label, concept_id), by = "label") %>%
  replace_na(list(n_persons = 0, n_concepts_hit = 0)) %>%
  select(disease_group = label, concept_id, n_persons, n_concepts_hit) %>%
  arrange(desc(n_persons))

cat("\nPer-disease-group summary:\n")
print(summary_tbl)

# Flag any disease group with 0 hits — likely a wrong ID or missing from this CDR
zero_hits <- summary_tbl %>% filter(n_persons == 0)
if (nrow(zero_hits) > 0) {
  cat("\nWARNING: zero persons for these disease groups — verify concept_ids:\n")
  print(zero_hits %>% select(disease_group, concept_id))
}

# ---- Step 4: unique person-level exclusion list ----
exclude_persons <- cases %>%
  group_by(person_id) %>%
  summarise(
    first_date     = min(first_date),
    n_occurrences  = sum(n_occurrences),
    n_concepts     = n_distinct(condition_concept_id),
    disease_groups = paste(sort(unique(label)), collapse = "|"),
    concept_ids    = paste(sort(unique(condition_concept_id)), collapse = ","),
    .groups = "drop"
  )

cat(sprintf("\nUnique persons with any autoimmune condition: %d\n",
            nrow(exclude_persons)))

# ---- Step 5: save ----
sample_list_dir <- "~/workspace/hg38-custom-ref/pheno/sample_list"
dir.create(sample_list_dir, recursive = TRUE, showWarnings = FALSE)
out_persons <- file.path(sample_list_dir, "autoimmune_exclude_persons.tsv")
out_summary <- file.path(sample_list_dir, "autoimmune_disease_group_summary.tsv")
write_tsv(exclude_persons, out_persons)
write_tsv(summary_tbl,     out_summary)
cat(sprintf("Wrote local: %s (%d rows)\n", out_persons, nrow(exclude_persons)))
cat(sprintf("Wrote local: %s\n", out_summary))

system2("gsutil", c("cp", out_persons, paste0(bucket, "/")))
system2("gsutil", c("cp", out_summary, paste0(bucket, "/")))
cat(sprintf("Uploaded to: %s/\n", bucket))

# ---- Usage in downstream control filtering ----
# candidates  <- read_tsv("your_candidate_controls.tsv")
# exclude_ids <- read_tsv("autoimmune_exclude_persons.tsv") %>% pull(person_id)
# controls    <- candidates %>% filter(!person_id %in% exclude_ids)
