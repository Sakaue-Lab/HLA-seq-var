library(bigrquery)
library(tidyverse)
library(glue)

# These environment variables are pre-set by the workspace
cdr     <- "wb-silky-artichoke-2408.C2024Q3R8"
billing <- Sys.getenv("GOOGLE_PROJECT")   # AoU workspace billing project
bucket  <- Sys.getenv("USER_BUCKET")      # your GCS bucket, e.g. gs://your-bucket-name
if (!nzchar(billing)) stop("Set GOOGLE_PROJECT env var to your AoU workspace billing project")
if (!nzchar(bucket))  stop("Set USER_BUCKET env var to your GCS bucket (e.g. gs://your-bucket-name)")

# Verify the CDR is accessible
test_sql <- glue("SELECT COUNT(*) as n FROM `{cdr}.condition_occurrence` LIMIT 1")
bq_project_query(billing, test_sql) %>% bq_table_download()

# ---- 1. Build the MS concept set ----
# Ancestor: 374919 "Multiple sclerosis" (SNOMED, standard concept).
# Verify by running: SELECT concept_name FROM `{cdr}.concept` WHERE concept_id = 374919
ms_concept_sql <- glue("
  SELECT DISTINCT ca.descendant_concept_id AS concept_id,
         c.concept_name, c.vocabulary_id, c.concept_code
  FROM `{cdr}.concept_ancestor` ca
  JOIN `{cdr}.concept` c ON c.concept_id = ca.descendant_concept_id
  WHERE ca.ancestor_concept_id = 374919
    AND c.standard_concept = 'S'
    AND c.invalid_reason IS NULL
")

ms_concepts <- bq_project_query(billing, ms_concept_sql) %>% bq_table_download()

# Check what you got
ms_concepts %>% select(concept_id, concept_name) %>% print(n = 50)

# ---- 2. Drop unwanted concepts ----
exclude_ids <- c(37116351, 44811462)
ms_keep <- ms_concepts %>% filter(!concept_id %in% exclude_ids)

cat(sprintf("Kept %d of %d concepts (excluded %s)\n",
            nrow(ms_keep), nrow(ms_concepts),
            paste(exclude_ids, collapse = ", ")))

# ---- 3. Pull persons with any matching condition_occurrence ----
id_list <- paste(ms_keep$concept_id, collapse = ", ")
person_sql <- glue("
  SELECT co.person_id,
         co.condition_concept_id,
         c.concept_name,
         MIN(co.condition_start_date) AS first_date,
         COUNT(*) AS n_occurrences
  FROM `{cdr}.condition_occurrence` co
  JOIN `{cdr}.concept` c ON c.concept_id = co.condition_concept_id
  WHERE co.condition_concept_id IN ({id_list})
  GROUP BY co.person_id, co.condition_concept_id, c.concept_name
")

ms_cases <- bq_project_query(billing, person_sql) %>% bq_table_download()
cat(sprintf("Condition-occurrence rows returned: %d\n", nrow(ms_cases)))

# ---- 4. Collapse to one row per person ----
ms_cases_person <- ms_cases %>%
  group_by(person_id) %>%
  summarise(
    first_date    = min(first_date),
    n_occurrences = sum(n_occurrences),
    n_concepts    = n_distinct(condition_concept_id),
    concept_ids   = paste(sort(unique(condition_concept_id)), collapse = ","),
    concept_names = paste(sort(unique(concept_name)),        collapse = "|"),
    .groups = "drop"
  )

cat(sprintf("Unique persons with MS: %d\n", nrow(ms_cases_person)))

# ---- 5. Save ----
sample_list_dir <- "~/workspace/hg38-custom-ref/pheno/sample_list"
dir.create(sample_list_dir, recursive = TRUE, showWarnings = FALSE)
out_file <- file.path(sample_list_dir, "ms_persons.tsv")
write_tsv(ms_cases_person, out_file)
cat(sprintf("Wrote local: %s\n", out_file))

system2("gsutil", c("cp", out_file, paste0(bucket, "/")))
cat(sprintf("Uploaded to: %s/%s\n", bucket, basename(out_file)))
