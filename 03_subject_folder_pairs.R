# Name: 03_subject_folder_pairs.R
# Auth: u.niazi@soton.ac.uk
# Date: 22/10/2025
# Desc: assess all time points for each subject - creating a comprehensive list - NERO Trial

# --- R Code (Base R): Part 1 - Extract Subject-Folder Pairs and Generate Unique Folders List ---
# Objective: Scan all RAVE form CSVs to extract Subject_ID and Folder (time point/visit) pairs.
# Save these raw pairs and generate a CSV of unique folder names for manual chronological ordering.

# --- 0. Sourcing external configuration and logger script ---
# This file contains all file paths and the logger utility functions.
source("config.R")

# Initialize the logger object. This creates the log file and HTML report.
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Processing Subject-Folder Pairs")
logger$report_paragraph("Scanning RAVE form CSVs to extract Subject and Folder pairs for all time points and visits.")

# IMPORTANT: Adjust this to your actual RAVE data dump directory
# We will use the path from config.R for robustness.
rave_data_dir <- rave_data_dir_path 

# Ensure the output directory exists
if (!dir.exists(output_dir_path)) {
  dir.create(output_dir_path, recursive = TRUE)
}

# Get a list of all CSV files in the RAVE data directory
rave_csv_files <- list.files(rave_data_dir, pattern = "\\.csv$|\\.CSV$", full.names = TRUE)

# Initialize an empty list to store Subject_ID and Folder pairs from each form
all_subject_folder_pairs <- list()
i <- 1 # Counter for list elements

logger$log("Scanning RAVE CSVs for Subject and Folder information...", level = "INFO")
if (length(rave_csv_files) == 0) {
  logger$log(sprintf("No CSV files found in the specified RAVE data directory: %s. Aborting.", rave_data_dir), level = "ERROR")
  stop(sprintf("ERROR: No CSV files found in the specified RAVE data directory: %s. Please check the 'rave_data_dir' path.", rave_data_dir))
}


for (file_path in rave_csv_files) {
  # Read CSV, trying to be robust to potential errors
  df_form <- tryCatch({
    read.csv(file_path, stringsAsFactors = FALSE)
  }, error = function(e) {
    logger$log(sprintf("Could not read %s. Skipping. Error: %s", basename(file_path), e$message), level = "WARNING")
    return(NULL)
  })
  
  if (is.null(df_form)) {
    next # Skip to next file if reading failed
  }
  
  # Check for 'Subject' and 'Folder' columns
  # These warnings are less critical as many forms might not have both.
  # We only proceed if both are present in a given form.
  if (!"Subject" %in% colnames(df_form)) {
    # logger$log(sprintf("'Subject' column not found in %s. Skipping this file for folder extraction.", basename(file_path)), level = "INFO")
    next
  }
  if (!"Folder" %in% colnames(df_form)) {
    # logger$log(sprintf("'Folder' column not found in %s. Skipping this file for folder extraction.", basename(file_path)), level = "INFO")
    next
  }
  
  # Extract Subject_ID and Folder, rename Subject to Subject_ID, trim whitespace
  current_pairs <- data.frame(
    Subject_ID = trimws(df_form$Subject),
    Folder = trimws(df_form$Folder),
    stringsAsFactors = FALSE
  )
  
  # Store unique pairs for this form to avoid redundant entries
  all_subject_folder_pairs[[i]] <- unique(current_pairs)
  i <- i + 1
}

# Combine all pairs into a single data frame
# Check if any pairs were found before attempting rbind
if (length(all_subject_folder_pairs) == 0) {
  logger$log("No Subject-Folder pairs could be extracted from any CSV files. Aborting.", level = "ERROR")
  stop("ERROR: No Subject-Folder pairs could be extracted from any CSV files. Ensure 'Subject' and 'Folder' columns exist in your RAVE exports.")
}
df_all_subject_folder_raw <- do.call(rbind, all_subject_folder_pairs)

# --- Updated: Handle NA values in Folder column by replacing with 'cross-sectional' ---
initial_rows <- nrow(df_all_subject_folder_raw)
rows_with_na_folder <- sum(is.na(df_all_subject_folder_raw$Folder))
if (rows_with_na_folder > 0) {
  df_all_subject_folder_raw$Folder[is.na(df_all_subject_folder_raw$Folder)] <- "cross-sectional"
  logger$log(sprintf("Replaced %d NA values in the 'Folder' column with 'cross-sectional'.", rows_with_na_folder), level = "INFO")
}

# Remove duplicates across all forms (a subject might have data for same folder in multiple forms)
df_subject_folder_presence <- unique(df_all_subject_folder_raw[, c("Subject_ID", "Folder")])

logger$log(sprintf("Total unique Subject_ID-Folder pairs found across all forms: %d", nrow(df_subject_folder_presence)), level = "INFO")
logger$log("First 10 unique Subject_ID-Folder pairs:", level = "INFO")
logger$report_table(head(df_subject_folder_presence, 10), caption = "First 10 unique Subject_ID-Folder pairs")

# --- Save the raw subject-folder presence data ---
output_raw_presence_rds <- file.path(output_dir_path, "subject_folder_presence_raw.rds")
saveRDS(df_subject_folder_presence, output_raw_presence_rds)
logger$log(sprintf("Raw Subject-Folder presence data saved to: %s", output_raw_presence_rds), level = "INFO")
logger$report_paragraph(sprintf("Raw Subject-Folder presence data saved to: <br> %s", basename(output_raw_presence_rds)))


# --- Generate CSV with Unique Folders and an empty 'Sequence' column for manual filling ---
unique_folders_found <- unique(df_subject_folder_presence$Folder)
if (length(unique_folders_found) == 0) {
  logger$log("No unique folders found in the RAVE data. Cannot generate folders_to_sequence_MANUAL_EDIT.csv. Aborting.", level = "ERROR")
  stop("ERROR: No unique folders found in the RAVE data. Cannot generate folders_to_sequence_MANUAL_EDIT.csv.")
}

df_folders_for_sequence <- data.frame(
  Folder_Name = unique_folders_found,
  Sequence = NA_integer_, # Empty column for you to fill manually
  stringsAsFactors = FALSE
)

# Sort alphabetically for easier manual review
df_folders_for_sequence <- df_folders_for_sequence[order(df_folders_for_sequence$Folder_Name), ]

output_folders_sequence_csv <- file.path(output_dir_path, "folders_to_sequence_MANUAL_EDIT.csv")
write.csv(df_folders_for_sequence, output_folders_sequence_csv, row.names = FALSE)

logger$log(sprintf("Generated list of unique folders for chronological ordering (PLEASE EDIT MANUALLY): %s", output_folders_sequence_csv), level = "INFO")
logger$report_paragraph("Generated list of unique folders for chronological ordering (PLEASE EDIT MANUALLY):<br>--> <b>folders_to_sequence_MANUAL_EDIT.csv</b>")

logger$report_paragraph("<b>*** IMPORTANT NEXT STEP ***</b><br>Please open this CSV file, manually fill in the 'Sequence' column from 1 to N based on your trial protocol's chronological visit order, and save it. This file is crucial for the next script to correctly order the heatmap and database export.")

# --- Finalize Logger ---
logger$finalize()
