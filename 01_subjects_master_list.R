# Name: 01_subjects_master_list.R ---
# Auth: u.niazi@soton.ac.uk
# Date: 21/10/2025
# Desc: Extracting a subject master list for trial and performing checks - AMADEUS Trial data example

# --- 0. Sourcing external configuration and logger script ---
# This file now contains all file paths and the logger utility functions.
source("config.R")

# Initialize the logger object. This creates the log file and HTML report.
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))

# --- 1. Helper Function for Robust CSV Loading and Date Parsing ---
# This function centralizes the logic for loading CSVs and parsing dates.
# It uses the logger object for reporting.
load_rave_form_base_r <- function(file_path, relevant_cols, date_cols = NULL) {
  if (!file.exists(file_path)) {
    logger$log(sprintf("File not found for %s. Skipping load.", basename(file_path)), level = "INFO")
    return(NULL) # Return NULL if file does not exist
  }
  
  logger$log(sprintf("Loading %s...", basename(file_path)), level = "INFO")
  # Read CSV with default settings, disable stringsAsFactors
  df <- read.csv(file_path, stringsAsFactors = FALSE)
  
  # Select only the relevant columns and rename 'Subject' to 'Subject_ID'
  if (!"Subject" %in% colnames(df)) {
    logger$log(sprintf("Error: 'Subject' column not found in %s", basename(file_path)), level = "ERROR")
    stop(sprintf("Error: 'Subject' column not found in %s", basename(file_path)))
  }
  
  names(df)[names(df) == "Subject"] <- "Subject_ID"
  
  df$Subject_ID <- trimws(df$Subject_ID)
  
  cols_to_select <- unique(c("Subject_ID", relevant_cols))
  df <- df[, intersect(cols_to_select, colnames(df)), drop = FALSE]
  
  if (!is.null(date_cols)) {
    for (col_name in date_cols) {
      if (col_name %in% colnames(df)) {
        # Using strptime to parse 'DDMONYYYY:HH:MM:SS.ms' and then as.Date to get just the date
        # It's important that the format matches *exactly* the input string structure
        # even if we discard parts. The %H:%M:%S.%OS part handles the time and milliseconds.
        # Alternatively, if we are SURE time is always present, we could substr, but this is safer.
        df[[col_name]] <- as.Date(strptime(df[[col_name]], format = "%d%b%Y:%H:%M:%OS"))
      } else {
        logger$log(sprintf("Date column '%s' not found in %s.", col_name, basename(file_path)), level = "WARNING")
      }
    }
  }
  
  return(df)
}

# --- 2. Load Core Forms and Report Initial Status ---
logger$report_header("Data Loading and Initial Merge")
logger$report_paragraph("Starting the process of loading core trial forms: Primary Record and Eligibility.")

# Primary Record
df_primary_record <- load_rave_form_base_r(
  path.expand(file.path(rave_data_dir_path, "default.csv")),
  relevant_cols = c("Site", "MinCreated"),
  date_cols = "MinCreated"
)

if (!is.null(df_primary_record)) {
  names(df_primary_record)[names(df_primary_record) == "MinCreated"] <- "Primary_Record_Date"
  logger$report_paragraph(sprintf("Primary Record form loaded. Found %d records.", nrow(df_primary_record)))
}

# Eligibility
df_eligibility <- load_rave_form_base_r(
  path.expand(file.path(rave_data_dir_path, "ie_2.csv")),
  relevant_cols = c("Site", "Folder", "MinCreated", "IEYN"),
  date_cols = "MinCreated"
)
if (!is.null(df_eligibility)) {
  names(df_eligibility)[names(df_eligibility) == "MinCreated"] <- "Eligibility_Form_Date"
  df_eligibility$IEYN <- ifelse(
    toupper(trimws(df_eligibility$IEYN)) == "YES", "Eligible",
    ifelse(toupper(trimws(df_eligibility$IEYN)) == "NO", "Not Eligible", "Unknown Eligibility")
  )
  
  if (any(duplicated(df_eligibility$Subject_ID))) {
    warning_subjects_eligibility <- unique(df_eligibility$Subject_ID[duplicated(df_eligibility$Subject_ID)])
    logger$log(sprintf("Found duplicate Subject_IDs in the Eligibility form before consolidation. Subject_IDs affected: %s. Taking the latest record for these subjects based on Eligibility_Form_Date.", paste(warning_subjects_eligibility, collapse = ", ")), level = "WARNING")
  }
  # Ensure each subject has only one eligibility record (taking the latest by date)
  # This part aggregates, but 'IEYN' column needs to be renamed for clarity AFTER processing, before merge.
  df_eligibility_unique <- df_eligibility[order(df_eligibility$Subject_ID, df_eligibility$Eligibility_Form_Date, decreasing = TRUE), ]
  df_eligibility_unique <- df_eligibility_unique[!duplicated(df_eligibility_unique$Subject_ID), ]
  
  # RENAME IEYN to Eligibility_Status *after* value processing and before merge
  names(df_eligibility_unique)[names(df_eligibility_unique) == "IEYN"] <- "Eligibility_Status"
}


# --- 3. Initialize Master Subject List and Merge Eligibility ---
if (is.null(df_primary_record)) {
  logger$log("Primary Record file is mandatory but could not be loaded. Aborting.", level = "ERROR")
  stop("ERROR: Primary Record file is mandatory but could not be loaded. Aborting.")
}
df_master_subjects <- df_primary_record[, c("Subject_ID", "Site", "Primary_Record_Date")]

if (is.null(df_eligibility)) {
  logger$log("Eligibility file is mandatory but could not be loaded. Aborting.", level = "ERROR")
  stop("ERROR: Eligibility file is mandatory but could not be loaded. Aborting.")
}
df_master_subjects <- merge(
  df_master_subjects,
  df_eligibility_unique[, c("Subject_ID", "Eligibility_Status", "Eligibility_Form_Date")],
  by = "Subject_ID",
  all.x = TRUE
)



# --- 4. Conditionally Load and Merge Optional Forms ---
logger$report_header("Loading and Merging Optional Forms")

# Randomisation Form
df_randomisation <- load_rave_form_base_r(
  path.expand(file.path(rave_data_dir_path, "rd.csv")),
  relevant_cols = c("Site", "Folder", "MinCreated", "RDDAT"),
  date_cols = c("MinCreated", "RDDAT")
)
if (!is.null(df_randomisation)) {
  names(df_randomisation)[names(df_randomisation) == "MinCreated"] <- "Randomisation_Form_Date"
  names(df_randomisation)[names(df_randomisation) == "RDDAT"] <- "Randomisation_Date"
  names(df_randomisation)[names(df_randomisation) == "Folder"] <- "Randomisation_Folder"
  df_master_subjects <- merge(
    df_master_subjects,
    df_randomisation[, c("Subject_ID", "Randomisation_Date", "Randomisation_Form_Date", "Randomisation_Folder")],
    by = "Subject_ID",
    all.x = TRUE
  )
} else {
  logger$log("Randomisation form not found or loaded. Randomisation-related columns will be NA.", level = "INFO")
  # Add columns as NA to ensure consistent structure for next steps, if they don't exist
  if (!"Randomisation_Date" %in% colnames(df_master_subjects)) df_master_subjects$Randomisation_Date <- as.Date(NA)
  if (!"Randomisation_Form_Date" %in% colnames(df_master_subjects)) df_master_subjects$Randomisation_Form_Date <- as.Date(NA)
  if (!"Randomisation_Folder" %in% colnames(df_master_subjects)) df_master_subjects$Randomisation_Folder <- NA_character_
}


# End of Study Form
df_end_of_study <- load_rave_form_base_r(
  path.expand(file.path(rave_data_dir_path, "eos.csv")),
  relevant_cols = c("Site", "MinCreated", "DSDECOD"),
  date_cols = "MinCreated"
)
if (!is.null(df_end_of_study)) {
  names(df_end_of_study)[names(df_end_of_study) == "MinCreated"] <- "EOS_Form_Date"
  names(df_end_of_study)[names(df_end_of_study) == "DSDECOD"] <- "EOS_Reason"
  df_master_subjects <- merge(
    df_master_subjects,
    df_end_of_study[, c("Subject_ID", "EOS_Reason", "EOS_Form_Date")],
    by = "Subject_ID",
    all.x = TRUE
  )
} else {
  logger$log("End of Study form not found or loaded. EOS-related columns will be NA.", level = "INFO")
  # Add columns as NA for consistent structure
  if (!"EOS_Reason" %in% colnames(df_master_subjects)) df_master_subjects$EOS_Reason <- NA_character_
  if (!"EOS_Form_Date" %in% colnames(df_master_subjects)) df_master_subjects$EOS_Form_Date <- as.Date(NA)
}

# --- Ensure Site column is consistent - take from primary record if multiple exist after merge ---
# If 'Site' was joined from multiple forms, there might be 'Site.x', 'Site.y'
# For simplicity in quick win, let's ensure one 'Site' column, prioritizing Primary Record's site
if ("Site.x" %in% colnames(df_master_subjects)) {
  df_master_subjects$Site <- df_master_subjects$Site.x
  df_master_subjects <- df_master_subjects[, !colnames(df_master_subjects) %in% c("Site.x", "Site.y")]
}

# --- 5. Derive Final_Subject_Status ---
# This is a critical step to get a single, definitive status for each subject.
# Hierarchy: End of Study > Eligibility Not Eligible > Randomized > Consented
df_master_subjects$Final_Subject_Status <- NA_character_
# 1. Highest priority: End of Study Status
df_master_subjects$Final_Subject_Status <- ifelse(!is.na(df_master_subjects$EOS_Reason), "Completed/Withdrawn (EOS)", df_master_subjects$Final_Subject_Status)
# 2. Next priority: Eligibility Status "Not Eligible" (overrides randomization if present but status is 'No')
df_master_subjects$Final_Subject_Status <- ifelse(is.na(df_master_subjects$Final_Subject_Status) & df_master_subjects$Eligibility_Status == "Not Eligible", "Screen Failed (Eligibility)", df_master_subjects$Final_Subject_Status)
# 3. Next priority: Randomized (if Randomisation_Date exists and not already failed/completed)
df_master_subjects$Final_Subject_Status <- ifelse(is.na(df_master_subjects$Final_Subject_Status) & !is.na(df_master_subjects$Randomisation_Date), "Randomized", df_master_subjects$Final_Subject_Status)
# 4. Next priority: Consented (if primary record exists and no other status yet)
df_master_subjects$Final_Subject_Status <- ifelse(is.na(df_master_subjects$Final_Subject_Status) & !is.na(df_master_subjects$Primary_Record_Date), "Consented", df_master_subjects$Final_Subject_Status)
# 5. Default/Unknown status for anything not caught
df_master_subjects$Final_Subject_Status <- ifelse(is.na(df_master_subjects$Final_Subject_Status), "Unknown/No Clear Status", df_master_subjects$Final_Subject_Status)

# --- Arrange columns for readability ---
df_master_subjects <- df_master_subjects[, c(
  "Subject_ID", "Site", "Final_Subject_Status",
  "Primary_Record_Date", "Eligibility_Form_Date", "Eligibility_Status",
  "Randomisation_Form_Date", "Randomisation_Date", "Randomisation_Folder",
  "EOS_Form_Date", "EOS_Reason"
)]
# Sort by Subject_ID for easy inspection
df_master_subjects <- df_master_subjects[order(df_master_subjects$Subject_ID), ]


# --- 6. Initial Validation and Deduplication of Master Subject List ---
logger$report_header("Deduplication and Validation Checks")
logger$log("Initial Validation of Consolidated Master Subject List", level = "INFO")

# Store original row index before sorting for stable tie-breaking if dates are identical
df_master_subjects$original_row_idx <- 1:nrow(df_master_subjects)
# Sort to determine which record to "keep" for duplicate Subject_IDs
# Prioritize earlier Primary_Record_Date, then original order for ties
df_master_subjects <- df_master_subjects[order(df_master_subjects$Subject_ID, df_master_subjects$Primary_Record_Date, df_master_subjects$original_row_idx), ]

# Identify all Subject_IDs that have at least one duplicate
all_duplicated_ids <- unique(df_master_subjects$Subject_ID[duplicated(df_master_subjects$Subject_ID) | duplicated(df_master_subjects$Subject_ID, fromLast = TRUE)])
# Initialize Duplicate_Status column
df_master_subjects$Duplicate_Status <- "Unique Subject"
removed_subjects_info <- data.frame()

if (length(all_duplicated_ids) > 0) {
  # Mark the *first* occurrence of each duplicated Subject_ID as "Kept Duplicate"
  df_master_subjects$Duplicate_Status[!duplicated(df_master_subjects$Subject_ID) & df_master_subjects$Subject_ID %in% all_duplicated_ids] <- "Kept Duplicate"
  # Mark *all other* occurrences of duplicated Subject_IDs as "Removed Duplicate"
  df_master_subjects$Duplicate_Status[duplicated(df_master_subjects$Subject_ID) & df_master_subjects$Subject_ID %in% all_duplicated_ids] <- "Removed Duplicate"
  # Store a list of the removed duplicates for reporting/logging
  removed_subjects_info <- df_master_subjects[df_master_subjects$Duplicate_Status == "Removed Duplicate", c("Subject_ID", "Primary_Record_Date", "Final_Subject_Status", "Eligibility_Status", "EOS_Reason")]
  logger$log(sprintf("Found and handled %d duplicate Subject_IDs (total records removed: %d).", length(all_duplicated_ids), nrow(removed_subjects_info)), level = "INFO")
  
  logger$report_paragraph(sprintf("Found and removed %d duplicate Subject_IDs.", nrow(removed_subjects_info)))
  logger$report_header("Removed Duplicate Records")
  logger$report_table(removed_subjects_info)
} else {
  logger$log("No duplicate Subject_IDs found in the master list. All subjects are unique.", level = "INFO")
  logger$report_paragraph("No duplicate Subject_IDs found in the master list. All subjects are unique.")
}
# Now, filter df_master_subjects to keep only "Unique Subject" and "Kept Duplicate"
df_master_subjects <- df_master_subjects[df_master_subjects$Duplicate_Status != "Removed Duplicate", ]
df_master_subjects$original_row_idx <- NULL
df_master_subjects <- df_master_subjects[order(df_master_subjects$Subject_ID), ]

num_unique_subjects_master_after_dedup <- length(unique(df_master_subjects$Subject_ID))
if (num_unique_subjects_master_after_dedup == nrow(df_master_subjects)) {
  logger$log("After deduplication, all Subject_IDs in the master list are unique.", level = "INFO")
  logger$report_paragraph("<strong>SUCCESS:</strong> All Subject_IDs in the master list are unique after deduplication.")
} else {
  logger$log(sprintf("Duplicate Subject_IDs still present after deduplication! Investigation needed. Remaining duplicates: %d", nrow(df_master_subjects) - num_unique_subjects_master_after_dedup), level = "ERROR")
  logger$report_paragraph(sprintf("<strong>ERROR:</strong> Duplicate Subject_IDs still present after deduplication! Remaining duplicates: %d", nrow(df_master_subjects) - num_unique_subjects_master_after_dedup))
}

# Date Logic Checks (Basic Temporal Validity)
# Randomisation_Date should be after Eligibility_Form_Date (if both exist and eligible)
invalid_random_elig_date_logic <- subset(df_master_subjects, !is.na(Randomisation_Date) & !is.na(Eligibility_Form_Date) & Eligibility_Status == "Eligible" & Randomisation_Date < Eligibility_Form_Date)
if (nrow(invalid_random_elig_date_logic) > 0) {
  logger$log(sprintf("Found %d subjects where Randomisation_Date is BEFORE Eligibility_Form_Date for eligible subjects.", nrow(invalid_random_elig_date_logic)), level = "WARNING")
  logger$report_paragraph("<strong>WARNING:</strong> Found records where Randomisation_Date is before Eligibility_Form_Date.")
  logger$report_table(invalid_random_elig_date_logic[, c("Subject_ID", "Eligibility_Form_Date", "Randomisation_Date")])
} else {
  logger$log("All Randomisation_Dates are after Eligibility_Form_Date for eligible subjects (where both exist).", level = "INFO")
  logger$report_paragraph("<strong>SUCCESS:</strong> All Randomisation Dates are after Eligibility Dates for eligible subjects.")
}

# EOS_Form_Date should be after Randomisation_Date (for randomized subjects with EOS)
invalid_eos_random_date_logic <- subset(df_master_subjects, !is.na(EOS_Form_Date) & !is.na(Randomisation_Date) & EOS_Form_Date < Randomisation_Date)
if (nrow(invalid_eos_random_date_logic) > 0) {
  logger$log(sprintf("Found %d subjects where EOS_Form_Date is BEFORE Randomisation_Date.", nrow(invalid_eos_random_date_logic)), level = "WARNING")
  logger$report_paragraph("<strong>WARNING:</strong> Found records where EOS_Form_Date is before Randomisation_Date.")
  logger$report_table(invalid_eos_random_date_logic[, c("Subject_ID", "Randomisation_Date", "EOS_Form_Date")])
} else {
  logger$log("All EOS_Form_Dates are after Randomisation_Dates (where both exist).", level = "INFO")
  logger$report_paragraph("<strong>SUCCESS:</strong> All EOS Form Dates are after Randomisation Dates.")
}

# Consistency Check: Screen Failed subjects should not be Randomized
inconsistent_screen_randomized <- subset(df_master_subjects, Final_Subject_Status == "Screen Failed (Eligibility)" & !is.na(Randomisation_Date))
if (nrow(inconsistent_screen_randomized) > 0) {
  logger$log(sprintf("Found %d subjects who are 'Screen Failed' but have a Randomisation_Date.", nrow(inconsistent_screen_randomized)), level = "WARNING")
  logger$report_paragraph("<strong>WARNING:</strong> Found subjects marked as 'Screen Failed' who also have a Randomisation Date.")
  logger$report_table(inconsistent_screen_randomized[, c("Subject_ID", "Final_Subject_Status", "Randomisation_Date")])
} else {
  logger$log("Screen failed subjects are not inconsistently marked as randomized.", level = "INFO")
  logger$report_paragraph("<strong>SUCCESS:</strong> No inconsistencies found between Screen Failed and Randomized statuses.")
}


# --- 7. Save the Master Subject List ---
logger$report_header("Final Output")
saveRDS(df_master_subjects, path.expand(file.path(output_dir_path, master_subjects_filename)))
logger$log(sprintf("Master subject list created and saved to: %s", file.path(output_dir_path, master_subjects_filename)), level = "INFO")
write.csv(df_master_subjects, path.expand(file.path(output_dir_path, master_subjects_csv_filename)), row.names = FALSE)
logger$log(sprintf("CSV version of master subject list saved to: %s", file.path(output_dir_path, master_subjects_csv_filename)), level = "INFO")


logger$report_paragraph(sprintf("Master subject list created and saved. Total subjects: %d", nrow(df_master_subjects)))
logger$report_paragraph("Displaying head of the master subject list:")
logger$report_table(head(df_master_subjects, 10), caption = "First 10 Rows of Master Subject List")


# --- 8. Finalize Logger ---
# This step writes the accumulated log and HTML content to their respective files.
logger$finalize()
