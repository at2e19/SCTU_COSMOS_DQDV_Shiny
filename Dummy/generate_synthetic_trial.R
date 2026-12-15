# Name: generate_synthetic_trial.R
# Desc: Builds the synthetic RAVE-style demonstration dataset used to validate the
#       DQ&DV pipeline. A clean trial is simulated first, then a documented catalogue
#       of known errors is injected. Every injected error is written to an answer key
#       so that pipeline output can be compared against ground truth.
#
# Run from the project root:  Rscript Dummy/generate_synthetic_trial.R
#
# Outputs
#   Dummy/example/                     RAVE-style form exports (one CSV per eCRF form)
#     default.csv  Primary Record        ie_2.csv  Eligibility (one row per criterion)
#     dm.csv       Demographics          rd.csv    Randomisation
#     vs.csv       Vital signs (per visit)  ae.csv  Adverse events (log form)
#     eos.csv      End of Study
#   Dummy/Validation_testing/ALS_Forms_to_CSVs.csv, ALS_Data_Elements.csv
#                                      ALS-style inputs for 02_Data_Dictionary_from_ALS.R
#   Dummy/manual_edit_reference/       The files a user would produce at the manual
#                                      steps (Critical / COSMOS flags, visit sequence)
#   Dummy/ground_truth/injected_errors_key.csv
#                                      One row per injected error (the answer key)
#


if (!file.exists("config.R")) stop("Run this script from the project root (the folder containing config.R).")

set.seed(20261215)
today <- as.Date("2026-12-15")   # data cut-off date for the synthetic trial

dir_raw <- "Dummy/example"
dir_val <- "Dummy/Validation_testing"
dir_ref <- "Dummy/manual_edit_reference"
dir_key <- "Dummy/ground_truth"
for (d in c(dir_raw, dir_val, dir_ref, dir_key)) dir.create(d, showWarnings = FALSE, recursive = TRUE)

# ---------------------------------------------------------------------------------
# 1. Helpers
# ---------------------------------------------------------------------------------
MON <- c("JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC")
d_y <- function(d) as.integer(format(d, "%Y"))
d_m <- function(d) as.integer(format(d, "%m"))
d_d <- function(d) as.integer(format(d, "%d"))
fmt_dt  <- function(d) ifelse(is.na(d), "", sprintf("%02d%s%04d:00:00:00", d_d(d), MON[d_m(d)], d_y(d)))
fmt_raw <- function(d) ifelse(is.na(d), "", sprintf("%02d %s %04d", d_d(d), MON[d_m(d)], d_y(d)))
fmt_int <- function(d) ifelse(is.na(d), "", format(d, "%Y%m%d"))
rint <- function(a, b) a + sample.int(b - a + 1, 1) - 1          # one random integer in [a, b]

# RAVE exports each date field as a block of six columns
date_block <- function(prefix, d) {
  out <- list(fmt_dt(d), fmt_raw(d), fmt_int(d),
              ifelse(is.na(d), "", d_y(d)), ifelse(is.na(d), "", d_m(d)), ifelse(is.na(d), "", d_d(d)))
  names(out) <- paste0(prefix, c("", "_RAW", "_INT", "_YYYY", "_MM", "_DD"))
  as.data.frame(out, stringsAsFactors = FALSE, check.names = FALSE)
}

# Standard RAVE record header shared by every form export
rave_header <- function(s, min_created, instance_name, record_position = 0) {
  data.frame(
    projectid = "84FAKE312", project = "84FAKE312", studyid = "84FAKE312",
    environmentName = "Prod", StudySiteId = s$SiteNumber, SubjectSDVTier = "100%",
    siteid = s$siteid, Site = s$Site, SiteNumber = s$SiteNumber, SiteGroup = "World",
    SUBJINIT = s$SUBJINIT, Subject = s$Subject, TRIALCODE = "F4K",
    SITENO = s$SiteNumber, SITENO_RAW = s$SiteNumber,
    SUBJNO = sub("F4K-", "", s$Subject), SUBJNO_RAW = sub("F4K-", "", s$Subject),
    RecordId = s$RecordId, RecordPosition = record_position,
    MinCreated = fmt_dt(min_created), MaxUpdated = fmt_dt(min_created + 11), SaveTS = fmt_dt(min_created + 11),
    CODER_HIERARCHY = "", StudyEnvSiteNumber = paste0("84FAKE312_Prod_", s$SiteNumber),
    InstanceName = instance_name, stringsAsFactors = FALSE)
}

# ---------------------------------------------------------------------------------
# 2. Subjects
# ---------------------------------------------------------------------------------
subj <- read.csv(text = "
Subject,SiteNumber,SUBJINIT,RecordId,consent,status
F4K-1004001,1004,BSY,1599192,2025-01-19,COMPLETED
F4K-1004004,1004,NYR,6651272,2025-05-09,COMPLETED
F4K-1004014,1004,JTZ,3159417,2025-04-08,ADVERSE EVENT
F4K-1004015,1004,LWA,1707731,2025-05-13,COMPLETED
F4K-1004019,1004,CDI,5912199,2025-08-07,COMPLETED
F4K-1004020,1004,ORH,3761459,2025-11-02,WITHDRAWAL BY SUBJECT
F4K-1004021,1004,SSW,7328006,2025-11-26,WITHDRAWAL BY SUBJECT
F4K-1004025,1004,DIM,5120423,2024-07-22,WITHDRAWAL BY SUBJECT
F4K-1004028,1004,SRM,6610392,2024-11-21,COMPLETED
F4K-1004031,1004,SAN,4837908,2026-02-21,WITHDRAWAL BY SUBJECT
F4K-1004040,1004,OEO,5660127,2025-05-27,WITHDRAWAL BY SUBJECT
F4K-1004045,1004,RVU,3821995,2024-05-26,ADVERSE EVENT
F4K-1004047,1004,UWJ,4174701,2024-07-21,WITHDRAWAL BY SUBJECT
F4K-1004048,1004,INY,6325324,2024-06-26,WITHDRAWAL BY SUBJECT
F4K-1004049,1004,RCH,4908321,2024-07-07,ADVERSE EVENT
F4K-1004050,1004,OJR,1747946,2025-11-21,WITHDRAWAL BY SUBJECT
F4K-1005007,1005,RHH,2505525,2025-12-21,WITHDRAWAL BY SUBJECT
F4K-1005008,1005,DJU,2675414,2025-10-12,WITHDRAWAL BY SUBJECT
F4K-1005009,1005,XMF,4342416,2024-11-19,COMPLETED
F4K-1005011,1005,BCR,5363860,2024-06-12,COMPLETED
F4K-1005012,1005,YFT,5039416,2026-04-05,ADVERSE EVENT
F4K-1005016,1005,TAR,4304507,2024-05-07,COMPLETED
F4K-1005017,1005,HGN,5004408,2025-04-13,COMPLETED
F4K-1005022,1005,NUI,8677942,2025-11-04,ADVERSE EVENT
F4K-1005024,1005,ZYU,7002254,2025-10-05,COMPLETED
F4K-1005027,1005,AEV,3498582,2024-09-14,ADVERSE EVENT
F4K-1005030,1005,IKD,4969948,2026-03-04,COMPLETED
F4K-1005032,1005,SKV,5508758,2026-04-11,COMPLETED
F4K-1005033,1005,UWY,5553848,2025-11-30,ADVERSE EVENT
F4K-1005034,1005,DYQ,7190056,2026-03-05,ADVERSE EVENT
F4K-1005036,1005,EBN,5074536,2024-10-20,ADVERSE EVENT
F4K-1005038,1005,TOP,9941549,2024-07-31,WITHDRAWAL BY SUBJECT
F4K-1005041,1005,ZKX,7570994,2024-07-16,WITHDRAWAL BY SUBJECT
F4K-1005042,1005,VQA,4900542,2024-10-20,COMPLETED
F4K-1006002,1006,RGJ,2071820,2024-07-24,ADVERSE EVENT
F4K-1006003,1006,SJR,7342040,2024-08-03,WITHDRAWAL BY SUBJECT
F4K-1006005,1006,YXK,8501839,2024-05-06,WITHDRAWAL BY SUBJECT
F4K-1006006,1006,CFQ,5096814,2026-01-21,ADVERSE EVENT
F4K-1006010,1006,COH,7059816,2025-06-17,COMPLETED
F4K-1006013,1006,MBK,6102617,2024-10-28,COMPLETED
F4K-1006018,1006,VGP,7191568,2025-03-15,COMPLETED
F4K-1006023,1006,RCW,3222445,2025-02-13,WITHDRAWAL BY SUBJECT
F4K-1006026,1006,ERW,2116320,2025-04-05,WITHDRAWAL BY SUBJECT
F4K-1006029,1006,QYB,1576842,2025-09-17,COMPLETED
F4K-1006035,1006,AEJ,3467957,2025-09-19,WITHDRAWAL BY SUBJECT
F4K-1006037,1006,RDU,3172071,2025-11-23,WITHDRAWAL BY SUBJECT
F4K-1006039,1006,SRX,5474935,2025-09-09,COMPLETED
F4K-1006043,1006,FOE,3682682,2026-03-19,WITHDRAWAL BY SUBJECT
F4K-1006044,1006,LNA,5747153,2024-04-26,COMPLETED
F4K-1006046,1006,PQJ,3185743,2025-05-05,ADVERSE EVENT
F4K-1004051,1004,,,2026-06-03,SCREEN FAILURE
F4K-1005052,1005,,,2026-06-22,SCREEN FAILURE
F4K-1006053,1006,,,2026-07-14,SCREEN FAILURE
F4K-1004054,1004,,,2026-08-05,SCREEN FAILURE
F4K-1005055,1005,,,2026-09-01,SCREEN FAILURE
F4K-1006056,1006,,,2026-09-14,ONGOING
F4K-1004057,1004,,,2026-09-22,ONGOING
F4K-1005058,1005,,,2026-10-01,ONGOING
F4K-1006059,1006,,,2026-10-08,ONGOING
F4K-1004060,1004,,,2026-10-19,ONGOING
", stringsAsFactors = FALSE, colClasses = "character")

sites <- data.frame(SiteNumber = c("1004", "1005", "1006"), siteid = c("31", "32", "33"),
                    Site = c("St James University Hospital", "General Hospital", "City Clinic"),
                    stringsAsFactors = FALSE)
subj <- merge(subj, sites, by = "SiteNumber", sort = FALSE)
new_rows <- subj$SUBJINIT == ""
subj$SUBJINIT[new_rows] <- replicate(sum(new_rows), paste(sample(LETTERS, 3, replace = TRUE), collapse = ""))
subj$RecordId[new_rows] <- as.character(sample(1000000:9999999, sum(new_rows)))
subj$consent <- as.Date(subj$consent)
subj <- subj[order(subj$Subject), ]
rownames(subj) <- NULL

subj$randomised <- subj$status != "SCREEN FAILURE"
subj$bl   <- subj$consent + 14;  subj$bl[!subj$randomised] <- NA
subj$wk4  <- subj$bl + 28
subj$wk12 <- subj$bl + 84
subj$eos  <- as.Date(NA)
for (i in seq_len(nrow(subj))) {
  if (subj$status[i] == "COMPLETED") subj$eos[i] <- subj$bl[i] + rint(90, 96)
  if (subj$status[i] %in% c("ADVERSE EVENT", "WITHDRAWAL BY SUBJECT")) subj$eos[i] <- subj$bl[i] + rint(10, 80)
}
stopifnot(all(subj$eos[!is.na(subj$eos)] <= today))
S <- function(id) subj[subj$Subject == id, , drop = FALSE]

# ---------------------------------------------------------------------------------
# 3. Clean forms
# ---------------------------------------------------------------------------------
forms <- new.env()

## default.csv - Primary Record (one row per subject)
make_default <- function(s, created) {
  h <- rave_header(s, created, "Eligibility & Safety")
  h$InstanceName <- NULL
  cbind(h,
        data.frame(instanceId = sample(30000:49999, nrow(s)), InstanceName = "Eligibility & Safety",
                   InstanceRepeatNumber = 1, folderid = sample(1000:4999, nrow(s)), Folder = "SCR",
                   FolderName = "Screening", FolderSeq = "0.04", TargetDays = 0,
                   DataPageId = sample(500000:599999, nrow(s)), DataPageName = "Primary Record",
                   PageRepeatNumber = 1, RecordDate = fmt_dt(created + 1), stringsAsFactors = FALSE),
        date_block("NOW1", created + 1))
}
forms$default <- make_default(subj, subj$consent)

## ie_2.csv - Eligibility (one row per criterion; screen failures fail criterion IE01)
ie <- do.call(rbind, lapply(1:3, function(k) {
  yn <- ifelse(k == 1 & subj$status == "SCREEN FAILURE", "No", "Yes")
  cbind(rave_header(subj, subj$consent, "Eligibility"),
        data.frame(IEPROT = "Protocol V2", IEPROT_RAW = "Protocol V2", IEYN = yn,
                   IEYN_STD = substr(yn, 1, 1), IETESTCD = sprintf("IE%02d", k),
                   IETEST = sprintf("Criteria %d Description", k), stringsAsFactors = FALSE),
        date_block("IEDAT", subj$consent), Folder = "SCR", stringsAsFactors = FALSE)
}))
forms$ie_2 <- ie[order(ie$Subject, ie$IETESTCD), ]

## dm.csv - Demographics (one row per subject, screening)
age <- sample(25:75, nrow(subj), replace = TRUE)
brth <- subj$consent - round(age * 365.25) - sample(30:330, nrow(subj), replace = TRUE)
forms$dm <- cbind(rave_header(subj, subj$consent, "Screening"),
                  date_block("BRTHDAT", brth),
                  data.frame(AGE = age, SEX = sample(c("Male", "Female"), nrow(subj), replace = TRUE),
                             Folder = "SCR", stringsAsFactors = FALSE))

## rd.csv - Randomisation (randomised subjects only, baseline visit)
r <- subj[subj$randomised, ]
forms$rd <- cbind(rave_header(r, r$bl, "Baseline"), date_block("RDDAT", r$bl),
                  data.frame(ARM = sample(c("Treatment A", "Placebo"), nrow(r), replace = TRUE),
                             Folder = "BL", stringsAsFactors = FALSE))

## vs.csv - Vital signs (one row per subject per visit)
# Clean values are kept within roughly +/-2.2 SD of the population mean so that
# the only statistical outliers in the dataset are the injected ones.
visit_names <- c(SCR = "Screening", BL = "Baseline", WK4 = "Week 4", WK12 = "Week 12")
clamp <- function(x, lo, hi) pmin(pmax(x, lo), hi)
vs_rows <- list()
for (i in seq_len(nrow(subj))) {
  s <- subj[i, ]
  v <- c(SCR = s$consent)
  if (s$randomised) {
    v["BL"] <- s$bl
    if (is.na(s$eos) || s$eos > s$wk4) if (s$wk4 <= today) v["WK4"] <- s$wk4
    if (!is.na(s$eos) && s$eos > s$wk12) v["WK12"] <- s$wk12
  }
  m_sbp <- rnorm(1, 125, 10); m_dbp <- rnorm(1, 78, 7); m_hr <- rnorm(1, 72, 7)
  m_tmp <- rnorm(1, 36.7, 0.2); m_wt <- rnorm(1, 78, 13)
  for (f in names(v)) {
    d <- as.Date(v[[f]], origin = "1970-01-01")
    vs_rows[[length(vs_rows) + 1]] <- cbind(
      rave_header(s, d, visit_names[[f]]), date_block("VSDAT", d),
      data.frame(SYSBP = round(clamp(m_sbp + rnorm(1, 0, 6), 100, 150)),
                 DIABP = round(clamp(m_dbp + rnorm(1, 0, 4), 62, 95)),
                 HR    = round(clamp(m_hr + rnorm(1, 0, 5), 55, 90)),
                 TEMP  = sprintf("%.1f", clamp(m_tmp + rnorm(1, 0, 0.15), 36.2, 37.2)),
                 WEIGHT = sprintf("%.1f", clamp(m_wt + rnorm(1, 0, 1.5), 50, 106)),
                 Folder = f, stringsAsFactors = FALSE))
  }
}
forms$vs <- do.call(rbind, vs_rows)

## ae.csv - Adverse events (log form, unscheduled folder)
ae_terms <- c("Fatigue", "Headache", "Nausea", "Rash", "Dizziness", "Diarrhoea", "Cough")
ae_rows <- list(); term_i <- 0
for (i in which(subj$randomised)) {
  s <- subj[i, ]
  n_ae <- if (s$status == "ADVERSE EVENT") rint(1, 2) else sample(0:2, 1, prob = c(0.45, 0.35, 0.20))
  end <- if (is.na(s$eos)) today else s$eos
  for (k in seq_len(n_ae)) {
    onset <- s$bl + rint(3, as.integer(end - s$bl) - 1)
    term_i <- term_i + 1
    sev <- if (s$status == "ADVERSE EVENT" && k == 1) sample(c("MODERATE", "SEVERE"), 1) else
      sample(c("MILD", "MODERATE", "SEVERE"), 1, prob = c(0.5, 0.35, 0.15))
    ae_rows[[length(ae_rows) + 1]] <- cbind(
      rave_header(s, onset + 2, "Adverse Events", record_position = k),
      data.frame(AETERM = ae_terms[(term_i - 1) %% length(ae_terms) + 1], AESEV = sev,
                 AEREL = sample(c("NOT RELATED", "POSSIBLY RELATED", "RELATED"), 1),
                 AESER = ifelse(sev == "SEVERE" & runif(1) < 0.7, "Yes", "No"),
                 stringsAsFactors = FALSE),
      date_block("AESTDAT", onset), Folder = "UNS", stringsAsFactors = FALSE)
  }
}
forms$ae <- do.call(rbind, ae_rows)

## eos.csv - End of Study (subjects who have completed or withdrawn)
e <- subj[!is.na(subj$eos), ]
is_comp <- e$status == "COMPLETED"
forms$eos <- cbind(rave_header(e, e$eos, "End of Study"),
                   data.frame(DSDECOD = e$status, DSDECOD_STD = e$status, DSDETERM = e$status,
                              DSDETERM_CoderDictName = "MedDRA", DSDETERM_CoderDictVersion = "25.0",
                              DSDETERM_SOC = ifelse(e$status == "ADVERSE EVENT", "General disorders", ""),
                              DSOT = "", stringsAsFactors = FALSE),
                   date_block("DSDAT", e$eos),
                   date_block("DSCOMPDAT", ifelse(is_comp, e$eos, NA) + as.Date("1970-01-01")),
                   date_block("DSWTHDAT", ifelse(!is_comp, e$eos, NA) + as.Date("1970-01-01")),
                   Folder = "EOS", stringsAsFactors = FALSE)

# Make every column character so injected values can be placed in any cell
for (f in ls(forms)) forms[[f]][] <- lapply(forms[[f]], function(x) ifelse(is.na(x), "", as.character(x)))

# ---------------------------------------------------------------------------------
# 4. Inject known errors and record them in the answer key
# ---------------------------------------------------------------------------------
key <- list()
add_key <- function(scenario, mode, form, subject, folder, element, clean, injected, script, issue, desc) {
  key[[length(key) + 1]] <<- data.frame(
    Scenario = scenario, Detection_Mode = mode, Form = form, Source_File = paste0(form, ".csv"),
    Subject_ID = subject, Folder = folder, Data_Element = element,
    Clean_Value = clean, Injected_Value = injected, Expected_Script = script,
    Expected_Issue_Type = issue, Description = desc, stringsAsFactors = FALSE)
}
row_of <- function(form, subject, folder, pos = NULL, testcd = NULL) {
  df <- forms[[form]]
  idx <- which(df$Subject == subject & df$Folder == folder)
  if (!is.null(pos))    idx <- idx[df$RecordPosition[idx] == pos]
  if (!is.null(testcd)) idx <- idx[df$IETESTCD[idx] == testcd]
  if (length(idx) != 1) stop(sprintf("Injection target not unique/found: %s %s %s", form, subject, folder))
  idx
}
set_val <- function(form, idx, field, value) forms[[form]][idx, field] <- value
set_date <- function(form, idx, prefix, d) {
  b <- date_block(prefix, d)
  for (cn in names(b)) forms[[form]][idx, cn] <- b[[cn]]
}
# Overwrite a cell with an injected value; invalid date strings blank the derived date columns
inject <- function(form, subject, folder, field, value, scenario, mode, script, issue, desc,
                   pos = NULL, testcd = NULL, clean = NULL) {
  idx <- row_of(form, subject, folder, pos, testcd)
  if (!is.null(clean)) set_val(form, idx, field, clean)
  clean_val <- forms[[form]][idx, field]
  set_val(form, idx, field, value)
  if (paste0(field, "_RAW") %in% names(forms[[form]])) {
    set_val(form, idx, paste0(field, "_RAW"), value)
    for (sfx in c("_INT", "_YYYY", "_MM", "_DD")) set_val(form, idx, paste0(field, sfx), "")
  }
  add_key(scenario, mode, form, subject, folder, field, clean_val, value, script, issue, desc)
}

AUTO <- "Automated"; VIS <- "Visual (heatmap / bar plot)"; NEG <- "Not expected (negative control)"
I_MISS <- "Missing Mandatory Data"; I_TYPE <- "Invalid Data Type/Format"; I_DATE <- "Invalid Date/Time Format"
I_RANGE <- "Value Out of Expected Range"; I_OUT <- "Potential Outlier (Numeric)"
I_CODE <- "Invalid Coded Value"; I_FREQ <- "Uncommon Coded Value (Potential Typo/New Code)"
I_BOOL <- "Invalid Boolean Value"

## --- 4a. Subject-level / cross-form errors (01_subjects_master_list.R) ---
dup <- make_default(S("F4K-1005011"), S("F4K-1005011")$consent + 30)
dup$RecordId <- "8812734"
dup[] <- lapply(dup, as.character)
forms$default <- rbind(forms$default, dup)
add_key("Duplicate subject record", AUTO, "default", "F4K-1005011", "SCR", "Subject", "1 Primary Record",
        "2 Primary Records", "01", "Duplicate Subject_ID removed",
        "Subject registered twice; second Primary Record created 30 days after the first.")

for (id in c("F4K-1004015", "F4K-1006018")) {
  idx <- row_of("rd", id, "BL"); clean <- forms$rd$RDDAT[idx]; d <- S(id)$consent - 5
  set_date("rd", idx, "RDDAT", d)
  add_key("Randomised before eligibility assessed", AUTO, "rd", id, "BL", "RDDAT", clean, fmt_dt(d), "01",
          "Randomisation_Date before Eligibility_Form_Date",
          "Randomisation date entered 5 days before the eligibility form date.")
}
for (id in c("F4K-1005017", "F4K-1006029")) {
  idx <- row_of("eos", id, "EOS"); clean <- forms$eos$MinCreated[idx]; d <- S(id)$bl - 10
  set_date("eos", idx, "DSDAT", d); set_val("eos", idx, "MinCreated", fmt_dt(d))
  add_key("End of study before randomisation", AUTO, "eos", id, "EOS", "MinCreated / DSDAT", clean, fmt_dt(d),
          "01", "EOS_Form_Date before Randomisation_Date",
          "End of Study form dated 10 days before the randomisation date.")
}
sf <- S("F4K-1005052")
rd_sf <- cbind(rave_header(sf, sf$consent + 14, "Baseline"), date_block("RDDAT", sf$consent + 14),
               data.frame(ARM = "Placebo", Folder = "BL", stringsAsFactors = FALSE))
rd_sf[] <- lapply(rd_sf, as.character)
forms$rd <- rbind(forms$rd, rd_sf)
add_key("Screen failure randomised", AUTO, "rd", "F4K-1005052", "BL", "RDDAT", "(no record)",
        fmt_dt(sf$consent + 14), "01", "Screen Failed subject with Randomisation_Date",
        "Subject failed eligibility criterion IE01 but has a randomisation record.")

## --- 4b. Visit-structure errors (03 / 04 / 05) ---
idx <- row_of("vs", "F4K-1004028", "WK4"); set_val("vs", idx, "Folder", "WK04")
add_key("Visit (folder) code typo", AUTO, "vs", "F4K-1004028", "WK04", "Folder", "WK4", "WK04", "03 / 04 / 05 / 10",
        paste("03: listed in folders_to_sequence_MANUAL_EDIT.csv (manual review);",
              "04/05: WARNING folder not in provided sequence file;",
              "10: Validation FAILED for form vs (5 values not ingested; no reason given)"),
        paste("Visit code mistyped. Caught by eye at 03 and by warning at 04/05 when the protocol sequence file is used.",
              "If ingestion proceeds, 08 creates no subject row for WK04 and the 5 vital signs are rejected at 10.",
              "Correct handling: query the site, fix the folder in RAVE, re-export."))
for (id in c("F4K-1004001", "F4K-1005009", "F4K-1006044")) {
  forms$vs <- forms$vs[-row_of("vs", id, "WK12"), ]
  add_key("Missed scheduled visit", VIS, "vs", id, "WK12", "(whole visit)", "present", "absent", "04 / 05",
          "Gap in subject-folder heatmap", "Completed subject with no Week 12 vital signs record.")
}
orph <- data.frame(Subject = "F4K-1006099", SiteNumber = "1006", siteid = "33", Site = "City Clinic",
                   SUBJINIT = "QXZ", RecordId = "6620981", stringsAsFactors = FALSE)
orph_ae <- cbind(rave_header(orph, as.Date("2025-07-02"), "Adverse Events", 1),
                 data.frame(AETERM = "Headache", AESEV = "MILD", AEREL = "NOT RELATED", AESER = "No",
                            stringsAsFactors = FALSE),
                 date_block("AESTDAT", as.Date("2025-06-30")), Folder = "UNS", stringsAsFactors = FALSE)
orph_ae[] <- lapply(orph_ae, as.character)
forms$ae <- rbind(forms$ae, orph_ae)
add_key("Orphan record (subject not registered)", "Manual review (presence matrix CSV only)", "ae", "F4K-1006099",
        "UNS", "Subject", "(no record)", "AE record", "03 / 04",
        "Row with UNS only in subject_folder_presence_matrix_ordered.csv; absent from 04 heatmap",
        paste("AE recorded against a subject ID with no Primary Record. Dropped silently by 01;",
              "04 heatmap omits subjects not in the master list, so it is visible only in the matrix CSV;",
              "08 then loads it into the subject table without warning."))

## --- 4c. Field-level errors (06_Focused_Data_Quality_Checks.R) ---
for (id in c("F4K-1004019", "F4K-1006039")) for (fld in c("SYSBP", "DIABP", "HR", "TEMP", "WEIGHT"))
  inject("vs", id, "WK4", fld, "", "Sparse visit (most fields blank)", AUTO, "06 (+05 visual)", I_MISS,
         "Visit page saved with only the date completed.")
inject("ae", "F4K-1006006", "UNS", "AESEV", "", "Missing mandatory value", AUTO, "06", I_MISS, "AE severity left blank.", pos = 1)
inject("dm", "F4K-1004021", "SCR", "SEX", "", "Missing mandatory value", AUTO, "06", I_MISS, "Sex left blank.")
inject("rd", "F4K-1006013", "BL", "ARM", "", "Missing mandatory value", AUTO, "06", I_MISS, "Treatment arm left blank.")
idx <- row_of("eos", "F4K-1005024", "EOS"); set_val("eos", idx, "DSDECOD_STD", ""); set_val("eos", idx, "DSDETERM", "")
inject("eos", "F4K-1005024", "EOS", "DSDECOD", "", "Missing mandatory value", AUTO, "06", I_MISS, "Disposition event left blank.")

inject("vs", "F4K-1005030", "BL",   "HR",     "seventy", "Non-numeric value in numeric field", AUTO, "06", I_TYPE, "Heart rate typed as a word.")
inject("vs", "F4K-1004040", "SCR",  "WEIGHT", "82kg",    "Non-numeric value in numeric field", AUTO, "06", I_TYPE, "Unit typed into a numeric field.")
inject("vs", "F4K-1006010", "WK12", "SYSBP",  "12O",     "Non-numeric value in numeric field", AUTO, "06", I_TYPE, "Letter O typed instead of zero.")

inject("vs", "F4K-1006023", "BL",  "VSDAT",   "30FEB2025:00:00:00", "Invalid date", AUTO, "06", I_DATE, "Impossible calendar date.")
inject("vs", "F4K-1005041", "SCR", "VSDAT",   "UNK",                "Invalid date", AUTO, "06", I_DATE, "Date recorded as unknown.")
inject("dm", "F4K-1004047", "SCR", "BRTHDAT", "1968-13-04",         "Invalid date", AUTO, "06", I_DATE, "Month 13 in an ISO-format date.")

inject("dm", "F4K-1004048", "SCR", "AGE", "0", "Age out of range", AUTO, "06", I_RANGE, "Age recorded as zero.")
cl <- forms$dm$AGE[row_of("dm", "F4K-1006037", "SCR")]
inject("dm", "F4K-1006037", "SCR", "AGE", paste0("1", cl), "Age out of range", AUTO, "06", I_RANGE, "Extra leading digit typed.")

inject("vs", "F4K-1005022", "BL", "SYSBP", "310", "Implausible numeric value (outlier)", AUTO, "06", I_OUT, "Systolic BP transcription error.")
cl <- forms$vs$TEMP[row_of("vs", "F4K-1006035", "SCR")]
inject("vs", "F4K-1006035", "SCR", "TEMP", sprintf("%.2f", as.numeric(cl) / 10), "Implausible numeric value (outlier)", AUTO, "06", I_OUT, "Decimal point misplaced.")
cl <- forms$vs$WEIGHT[row_of("vs", "F4K-1005042", "WK4")]
inject("vs", "F4K-1005042", "WK4", "WEIGHT", sprintf("%.0f", as.numeric(cl) * 10), "Implausible numeric value (outlier)", AUTO, "06", I_OUT, "Decimal point dropped.")
cl <- forms$vs$DIABP[row_of("vs", "F4K-1005016", "WK12")]
inject("vs", "F4K-1005016", "WK12", "DIABP", substr(cl, 1, 1), "Implausible numeric value (outlier)", AUTO, "06", I_OUT, "Second digit dropped.")

both <- paste(I_CODE, I_FREQ, sep = "; ")
inject("ae", "F4K-1004014", "UNS", "AESEV", "MODERTE", "Coded value typo", AUTO, "06", both, "Misspelt severity.", pos = 1, clean = "MODERATE")
inject("ae", "F4K-1005027", "UNS", "AESEV", "mild", "Coded value wrong case", AUTO, "06", both, "Lower-case entry of a coded value.", pos = 1, clean = "MILD")
inject("ae", "F4K-1005033", "UNS", "AEREL", "RELATD", "Coded value typo", AUTO, "06", both, "Misspelt causality.", pos = 1, clean = "RELATED")
inject("ae", "F4K-1006002", "UNS", "AETERM", "Nausae", "Free-text typo", AUTO, "06", I_FREQ, "Misspelt AE term in a free-text field.", pos = 1, clean = "Nausea")
inject("ae", "F4K-1005034", "UNS", "AESER", "Maybe", "Invalid Boolean", AUTO, "06", paste(I_BOOL, I_CODE, I_FREQ, sep = "; "), "Non-Yes/No answer to a Yes/No question.", pos = 1)
inject("dm", "F4K-1004020", "SCR", "SEX", "M", "Coded value abbreviation", AUTO, "06", both, "Abbreviation instead of the coded value.", clean = "Male")
inject("eos", "F4K-1004050", "EOS", "DSDECOD", "LOST TO FOLLOW-UP", "Code not in codelist", AUTO, "06", both, "Disposition not in the ALS codelist.")
inject("rd", "F4K-1004049", "BL", "ARM", "Treatmnet A", "Coded value typo", AUTO, "06", both, "Misspelt treatment arm.", clean = "Treatment A")
inject("ie_2", "F4K-1006005", "SCR", "IEYN", "Y", "Coded value abbreviation", AUTO, "06", both, "Abbreviation on criterion IE02.", testcd = "IE02")

## --- 4d. Negative controls: realistic errors the pipeline is NOT designed to detect ---
inject("ie_2", "F4K-1004004", "SCR", "IEYN", "No", "Ineligible subject randomised", NEG, "none", "-",
       "Criterion IE03 not met but subject randomised. 01 derives eligibility from the first criterion row only.", testcd = "IE03")
idx <- row_of("ae", "F4K-1005012", "UNS", pos = 1); clean <- forms$ae$AESTDAT[idx]; d <- S("F4K-1005012")$consent - 10
set_date("ae", idx, "AESTDAT", d)
add_key("AE onset before consent", NEG, "ae", "F4K-1005012", "UNS", "AESTDAT", clean, fmt_dt(d), "none", "-",
        "AE start date precedes informed consent. No cross-form date check exists.")
idx <- row_of("dm", "F4K-1006043", "SCR"); d <- S("F4K-1006043")$consent - round(36 * 365.25) - 100
set_date("dm", idx, "BRTHDAT", d)
inject("dm", "F4K-1006043", "SCR", "AGE", "63", "Age inconsistent with date of birth", NEG, "none", "-",
       "Digits transposed (36 -> 63); value plausible and no AGE/BRTHDAT consistency check exists.", clean = "36")
cl_wt <- "78.4"
inject("vs", "F4K-1004031", "BL", "WEIGHT", "87.4", "Plausible but wrong value", NEG, "none", "-",
       "Digits transposed (78.4 -> 87.4); within the population range so not an outlier.", clean = cl_wt)

key <- do.call(rbind, key)
key <- cbind(Error_ID = sprintf("E%02d", seq_len(nrow(key))), key)

# ---------------------------------------------------------------------------------
# 5. Sanity checks on the clean data
# ---------------------------------------------------------------------------------
# Every legitimate categorical value must occur >= 3 times so that 06's frequency
# check only flags the injected values.
freq_fields <- list(ie_2 = c("IEYN", "IETESTCD"), dm = "SEX", rd = "ARM",
                    ae = c("AETERM", "AESEV", "AEREL", "AESER"), eos = "DSDECOD")
for (f in names(freq_fields)) for (fld in freq_fields[[f]]) {
  tb <- table(forms[[f]][[fld]][forms[[f]][[fld]] != ""])
  rare <- setdiff(names(tb)[tb < 3], key$Injected_Value)
  if (length(rare) > 0) stop(sprintf("Clean value(s) occurring < 3 times in %s$%s: %s", f, fld, paste(rare, collapse = ", ")))
}
if (any(grepl(",", unlist(lapply(ls(forms), function(f) unlist(forms[[f]])))))) stop("Comma found in a data value.")

# ---------------------------------------------------------------------------------
# 6. Write the form exports
# ---------------------------------------------------------------------------------
visit_order <- c(SCR = 1, BL = 2, WK4 = 3, WK04 = 3, WK12 = 4, UNS = 5, EOS = 6)
for (f in ls(forms)) {
  df <- forms[[f]]
  testcd <- if ("IETESTCD" %in% names(df)) df$IETESTCD else rep("", nrow(df))
  if (f != "default") df <- df[order(df$SUBJNO, visit_order[df$Folder], df$RecordPosition, testcd), ]
  write.csv(df, file.path(dir_raw, paste0(f, ".csv")), row.names = FALSE, quote = FALSE, na = "")
}

# ---------------------------------------------------------------------------------
# 7. ALS-style dictionary inputs and the reference manual edits
# ---------------------------------------------------------------------------------
# Data types follow RAVE control types handled by 06 (Text, Integer, Decimal,
# DateTime, DropDownList, Boolean). IsMandatory is TRUE/FALSE. Codelists use ';'.
als <- read.csv(text = "
FormName|FieldName|Description|DataType|IsMandatory|CodedValues|Critical|COSMOS
default|projectid|Project ID|Text|TRUE||N|N
default|Subject|Subject ID|Text|TRUE||N|N
default|SiteNumber|Site Number|Integer|TRUE||N|N
default|RecordDate|Record Date|DateTime|TRUE||Y|N
default|NOW1|Visit Date|DateTime|TRUE||N|N
ie_2|Subject|Subject ID|Text|TRUE||N|N
ie_2|IETESTCD|Criteria Code|DropDownList|TRUE|IE01;IE02;IE03|Y|N
ie_2|IETEST|Criteria Description|Text|TRUE||N|N
ie_2|IEYN|Criteria Met?|DropDownList|TRUE|Yes;No|Y|N
ie_2|IEDAT|Assessment Date|DateTime|TRUE||Y|N
dm|Subject|Subject ID|Text|TRUE||N|N
dm|BRTHDAT|Date of Birth|DateTime|TRUE||Y|N
dm|AGE|Age (years)|Integer|TRUE||Y|Y
dm|SEX|Sex|DropDownList|TRUE|Male;Female|Y|Y
rd|Subject|Subject ID|Text|TRUE||N|N
rd|RDDAT|Randomisation Date|DateTime|TRUE||Y|Y
rd|ARM|Treatment Arm|DropDownList|TRUE|Treatment A;Placebo|Y|Y
vs|Subject|Subject ID|Text|TRUE||N|N
vs|VSDAT|Vital Signs Date|DateTime|TRUE||Y|N
vs|SYSBP|Systolic Blood Pressure (mmHg)|Integer|TRUE||Y|Y
vs|DIABP|Diastolic Blood Pressure (mmHg)|Integer|TRUE||Y|Y
vs|HR|Heart Rate (beats/min)|Integer|TRUE||Y|Y
vs|TEMP|Temperature (C)|Decimal|TRUE||Y|Y
vs|WEIGHT|Weight (kg)|Decimal|TRUE||Y|Y
ae|Subject|Subject ID|Text|TRUE||N|N
ae|AETERM|Adverse Event Term|Text|TRUE||Y|N
ae|AESEV|Severity|DropDownList|TRUE|MILD;MODERATE;SEVERE|Y|N
ae|AEREL|Causality / Relationship|DropDownList|TRUE|NOT RELATED;POSSIBLY RELATED;RELATED|Y|N
ae|AESER|Serious?|Boolean|TRUE|Yes;No|Y|N
ae|AESTDAT|AE Start Date|DateTime|TRUE||Y|N
eos|Subject|Subject ID|Text|TRUE||N|N
eos|DSDECOD|Disposition Event|DropDownList|TRUE|COMPLETED;ADVERSE EVENT;WITHDRAWAL BY SUBJECT|Y|Y
eos|DSOT|Other Reason Specify|Text|FALSE||N|N
eos|DSDAT|End of Study Date|DateTime|TRUE||Y|Y
", sep = "|", stringsAsFactors = FALSE, colClasses = "character")

form_list <- c("default", "ie_2", "dm", "rd", "vs", "ae", "eos")

# Inputs to 02_Data_Dictionary_from_ALS.R (as exported from the ALS)
write.csv(data.frame(FormName = form_list, CSVFileName = form_list),
          file.path(dir_val, "ALS_Forms_to_CSVs.csv"), row.names = FALSE)
write.csv(als[, c("FormName", "FieldName", "Description", "DataType", "IsMandatory", "CodedValues")],
          file.path(dir_val, "ALS_Data_Elements.csv"), row.names = FALSE)

# Reference versions of the manually edited files (what a user would produce)
elements_ref <- data.frame(RAVE_Form_Name = als$FormName, Data_Element_Name = als$FieldName,
                           Data_Element_Description = als$Description, Data_Element_Type = als$DataType,
                           Is_Mandatory = als$IsMandatory, Allowed_Coded_Values = als$CodedValues,
                           Critical = als$Critical, COSMOS = als$COSMOS, stringsAsFactors = FALSE)
forms_ref <- data.frame(RAVE_Form_Name = form_list, RAVE_CSV_File_Name = form_list,
                        Critical = "Y", stringsAsFactors = FALSE)
seq_ref <- data.frame(Folder_Name = c("SCR", "BL", "WK4", "WK12", "UNS", "EOS"), Sequence = 1:6,
                      Description = c("Screening", "Baseline", "Week 4", "Week 12", "Unscheduled", "End of Study"),
                      stringsAsFactors = FALSE)
write.csv(elements_ref, file.path(dir_ref, "data_dictionary_elements_EDIT_ME.csv"), row.names = FALSE)
write.csv(forms_ref,    file.path(dir_ref, "data_dictionary_forms_EDIT_ME.csv"),    row.names = FALSE)
write.csv(seq_ref,      file.path(dir_ref, "folders_to_sequence_MANUAL_EDIT.csv"),  row.names = FALSE)

# ---------------------------------------------------------------------------------
# 8. Answer key
# ---------------------------------------------------------------------------------
write.csv(key, file.path(dir_key, "injected_errors_key.csv"), row.names = FALSE)

cat(sprintf("Synthetic trial written: %d subjects (+1 orphan ID), forms: %s\n",
            nrow(subj), paste(form_list, collapse = ", ")))
for (f in form_list) cat(sprintf("  %-8s %4d rows\n", f, nrow(forms[[f]])))
cat(sprintf("Injected errors: %d (%s)\n", nrow(key),
            paste(sprintf("%s: %d", names(table(key$Detection_Mode)), table(key$Detection_Mode)), collapse = "; ")))
