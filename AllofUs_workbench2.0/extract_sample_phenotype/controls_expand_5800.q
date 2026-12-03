EXISTING_CONTROLS=~/workspace/hg38-custom-ref/pheno/sample_list/controls_RA_match_list.txt
SLDIR=~/workspace/hg38-custom-ref/pheno/sample_list
BUCKET_PREFIX=${WORKSPACE_BUCKET}/disease_pheno_master
N_NEW=5800
ANCESTRY_FILE=${CDR_STORAGE_PATH}/wgs/short_read/snpindel/aux/ancestry/echo_v4_r2.ancestry_preds.tsv


# build all_disease_cases.txt (no ancestry filter, deduped) ----
# Includes NA-ancestry cases 
cat ${SLDIR}/ra_seropositive_persons.tsv \
    ${SLDIR}/sle_persons.tsv \
    ${SLDIR}/ms_persons.tsv \
    ${SLDIR}/celiac_persons.tsv \
    ${SLDIR}/t1d_persons.tsv \
  | awk -F'\t' 'tolower($1) == "person_id" { next } NF { print $1 }' \
  | sort -u \
  > ${SLDIR}/all_disease_cases.txt

wc -l ${SLDIR}/all_disease_cases.txt


# compute per-disease max-ancestry pool + 5800 allocation
# 1:1 case:control per disease per ancestry (minimum), reusing controls across diseases. For each ancestry a:
#   required_a  = max over the 5 diseases of cases_a[d]
#   shortfall_a = max(0, required_a - existing_2531_a)
#   surplus_a   = round( buffer * required_a / sum_required ),
#                  where buffer = N_NEW - sum_shortfall
#   NEW_a       = shortfall_a + surplus_a
# The surplus absorbs NA-ancestry cases (assigned to any major group,
# weighted toward where the major-ancestry mass already sits).
gsutil -u ${GOOGLE_PROJECT} cat ${ANCESTRY_FILE} \
  | awk -F'\t' -v sldir="${SLDIR}" -v cfile="${EXISTING_CONTROLS}" -v N=${N_NEW} '
      BEGIN {
        n = split("ra:ra_seropositive_persons.tsv sle:sle_persons.tsv ms:ms_persons.tsv celiac:celiac_persons.tsv t1d:t1d_persons.tsv", entries, " ")
        for (i=1; i<=n; i++) {
          split(entries[i], parts, ":")
          dname[i] = parts[1]
          dfile = sldir "/" parts[2]
          while ((getline x < dfile) > 0) {
            split(x, fields, "\t"); pid = fields[1]
            if (tolower(pid) == "person_id" || pid == "") continue
            d[i,pid] = 1; n_in[i]++
          }
          close(dfile)
        }
        while ((getline x < cfile) > 0) {
          split(x, fields, "\t"); pid = fields[1]
          if (tolower(pid) == "person_id" || pid == "") continue
          is_ctrl[pid] = 1
        }
        close(cfile)
      }
      {
        sid = $1; gsub("_","",sid); anc = $2
        if (!(anc ~ /^(afr|amr|eas|eur|mid|sas)$/)) next
        for (i=1; i<=n; i++) if ((i,sid) in d) c[i,anc]++
        if (sid in is_ctrl) ec[anc]++
      }
      END {
        split("afr amr eas eur mid sas", anc_order, " ")
        printf "%-9s", "ancestry"
        for (i=1; i<=n; i++) printf " %8s", toupper(dname[i])
        printf " %8s %8s %10s %10s\n", "MAX", "EXIST", "SHORTFALL", "NEW"
        sum_req = 0; sum_short = 0
        for (j=1; j<=6; j++) {
          a = anc_order[j]; mx = 0
          for (i=1; i<=n; i++) { v = c[i,a]+0; if (v > mx) mx = v }
          req[a] = mx; sum_req += mx
          sh = mx - (ec[a]+0); if (sh < 0) sh = 0
          short[a] = sh; sum_short += sh
        }
        buffer = N - sum_short
        # proportional surplus split (floor + largest-remainder)
        used = 0
        for (j=1; j<=6; j++) {
          a = anc_order[j]
          surp[a] = int(buffer * req[a] / sum_req)
          used += surp[a]
        }
        leftover = buffer - used
        while (leftover > 0) {
          maxa=""; maxfrac=-1
          for (j=1; j<=6; j++) {
            a = anc_order[j]
            frac = (buffer * req[a] / sum_req) - int(buffer * req[a] / sum_req)
            if (frac > maxfrac && !bumped[a]) { maxfrac = frac; maxa = a }
          }
          if (maxa == "") break
          surp[maxa]++; bumped[maxa]=1; leftover--
        }
        # print table rows
        for (j=1; j<=6; j++) {
          a = anc_order[j]
          printf "%-9s", a
          for (i=1; i<=n; i++) printf " %8d", c[i,a]+0
          new_a = short[a] + surp[a]
          printf " %8d %8d %10d %10d\n", req[a], ec[a]+0, short[a], new_a
          NEW[a] = new_a
        }
        printf "\nbuffer (N - sum_shortfall) = %d  (absorbs NA-ancestry cases)\n", buffer
        printf "max NA across diseases must be <= buffer for full 1:1 NA coverage.\n"
        printf "\nPaste these into Stage C:\n"
        s = 0
        for (j=1; j<=6; j++) { a = anc_order[j]; printf "  NEW_%s=%d\n", toupper(a), NEW[a]; s += NEW[a] }
        printf "  (sum=%d, target=%d)\n", s, N
      }'

# set per-ancestry counts from previous step
NEW_AFR=1745
NEW_AMR=1230
NEW_EAS=50
NEW_EUR=2701
NEW_MID=22
NEW_SAS=52


# build combined exclude (autoimmune + 5 diseases + existing 2531) 
cat ${SLDIR}/autoimmune_exclude_persons.tsv \
    ${SLDIR}/ra_seropositive_persons.tsv \
    ${SLDIR}/sle_persons.tsv \
    ${SLDIR}/ms_persons.tsv \
    ${SLDIR}/celiac_persons.tsv \
    ${SLDIR}/t1d_persons.tsv \
    ${EXISTING_CONTROLS} \
  | awk -F'\t' 'tolower($1) == "person_id" { next } NF { print $1 }' \
  | sort -u \
  > ${SLDIR}/exclude_for_new_controls.txt

wc -l ${SLDIR}/exclude_for_new_controls.txt


# pick 5800 new controls per ancestry
bash ~/workspace/hg38-custom-ref/pheno/01_create_sample_list_6ancestry.bash \
  --afr ${NEW_AFR} --amr ${NEW_AMR} --eas ${NEW_EAS} \
  --eur ${NEW_EUR} --mid ${NEW_MID} --sas ${NEW_SAS} \
  --exclude ${SLDIR}/exclude_for_new_controls.txt \
  --out ${SLDIR}/new_controls_5800.txt

wc -l ${SLDIR}/new_controls_5800.txt   # expect 5800


# combine new 5800 + existing 2531 -> controls_8331.txt
cat ${EXISTING_CONTROLS} ${SLDIR}/new_controls_5800.txt \
  | awk -F'\t' 'tolower($1) == "person_id" { next } NF { print $1 }' \
  | sort -u \
  > ${SLDIR}/controls_8331.txt

wc -l ${SLDIR}/controls_8331.txt        # expect 8331


# build master sample list (all cases + 8331 controls)
cat ${SLDIR}/all_disease_cases.txt ${SLDIR}/controls_8331.txt \
  | sort -u \
  | awk '{ print $1 "\t" $1 }' \
  > ${SLDIR}/master_sample_list.txt

wc -l ${SLDIR}/master_sample_list.txt

# stage master list to bucket ----
gsutil cp ${SLDIR}/master_sample_list.txt ${BUCKET_PREFIX}/master_sample_list.txt
gsutil ls -l ${BUCKET_PREFIX}/master_sample_list.txt
