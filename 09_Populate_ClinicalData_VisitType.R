# Name: 09_Populate_ClinicalData_VisitType.R
# Auth: u.niazi@soton.ac.uk
# Date: 24/11/2025
# Desc: Loads data files, creates a dataframe for the 'clinicaldata' table,
#       and populates it with 'Visit_type' entries in the local COSMOS database.
#       Now includes a deduplication check to prevent re-ingestion on multiple runs.
#       -- NERO Trial
# --- R Code (Base R): Populate ClinicalData (Visit_type) Table ---
# Objective: To ingest the descriptive 'Visit_type' data for each subject and
#            visit into the COSMOS database's 'clinicaldata' table.

# --- 0. Sourcing external configuration and utilities scripts ---
# The 'config.R' file is used to get file paths.
source("config.R")
# The 'cosmosDB_utilities.R' file contains the database connection function.
source("00_cosmosDB_utilities.R")

# --- 1. Set the names for the new log files ---
# These names will differentiate this script's logs from others.
html_report_name <- "ingestion_clinicaldata_report.html"
log_file_name <- "ingestion_clinicaldata_log.txt"

# Initialize the logger for this script
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Populating 'Visit_type' in the COSMOS ClinicalData Table")
logger$report_paragraph("This script loads folder sequencing data to create and ingest 'Visit_type' entries for each subject and visit in the 'clinicaldata' table. The script now includes a deduplication check to safely handle multiple runs.")

# --- 2. Get User Input for Study ID ---
# This is a critical manual input to link the clinical data to the correct study.
# Please manually enter the Study ID from your test database.
study_id <- 1 # <--- UPDATE THIS VALUE WITH YOUR TEST STUDY ID

# --- 3. Load and Prepare Dataframes ---
logger$log("Loading raw subject folder presence data...", level = "INFO")
# Load the subject folder presence data from the .rds file
df_subject_presence <- readRDS(file.path(output_dir_path, "subject_folder_presence_raw.rds"))

logger$log("Loading manual folder sequencing data...", level = "INFO")
# Load the manually edited folder sequencing data from the .csv file
# make sure to add a manual Description column
df_folders_to_sequence <- read.csv(file.path(output_dir_path, "folders_to_sequence_MANUAL_EDIT.csv"), stringsAsFactors = FALSE)

# Check if the required 'Description' column is present in the sequencing file
if (!any(colnames(df_folders_to_sequence) %in% 'Description')) {
  stop('Error: The "folders_to_sequence_MANUAL_EDIT.csv" file is missing the required "Description" column.')
}

# Check if required files were loaded successfully
if (is.null(df_subject_presence) || nrow(df_subject_presence) == 0) {
  logger$log("Error: 'subject_folder_presence_raw.rds' is empty or not found.", level = "ERROR")
  stop("ERROR: The subject presence file could not be loaded.")
}
if (is.null(df_folders_to_sequence) || nrow(df_folders_to_sequence) == 0) {
  logger$log("Error: 'folders_to_sequence_MANUAL_EDIT.csv' is empty or not found.", level = "ERROR")
  stop("ERROR: The folder sequence file could not be loaded.")
}

# --- 4. Create the Dataframe for Ingestion ---
logger$log("Creating dataframe for 'clinicaldata' table ingestion...", level = "INFO")

# Merge the two dataframes to get the Visit and Visit_type for each subject folder
df_merged <- merge(df_subject_presence, df_folders_to_sequence, by.x = "Folder", by.y = "Folder_Name")

# Create a dataframe with the necessary columns for the clinicaldata table
df_visit_ingest <- data.frame(
  idAnonymised = df_merged$Subject_ID,
  Visit = df_merged$Sequence, # Use the numeric sequence for the database join
  Value = df_merged$Folder, # Use the descriptive name for the Value column
  Description = df_merged$Description, # description column
  stringsAsFactors = FALSE
)

# Sanity check for duplicate subject-folder combinations
# A unique combination of idAnonymised and Folder (Value) should exist
df_check <- data.frame(idAnonymised = df_visit_ingest$idAnonymised, Value = df_visit_ingest$Value)
if (nrow(df_check) != nrow(unique(df_check))) {
  stop('Sanity Check Failed: Duplicated subject:folder combinations detected. This is not expected.')
}

# Remove any duplicate rows that might arise from the join
df_visit_ingest <- unique(df_visit_ingest)

logger$log(sprintf("Dataframe created with %d rows, ready for ingestion.", nrow(df_visit_ingest)), level = "INFO")
logger$report_table(head(df_visit_ingest), caption = "First 6 rows of the 'Visit_type' dataframe to be ingested")

# --- 5. Connect to Database and Get Subject IDs ---
# Use the provided login function to connect to the database.
logger$log("Attempting to connect to the database...", level = "INFO")
con <- cosmos_login(database = 'cosmos_paper_demo')

logger$log("Connection successful. Retrieving 'idUnit' from 'subject' table.", level = "INFO")

# Query the subject table to get the idUnit and join it with our dataframe
query_subject_ids <- sprintf("
    SELECT idUnit, idAnonymised, Visit
    FROM subject
    WHERE Study_idStudy = %d;", study_id)
df_db_subjects <- DBI::dbGetQuery(con, query_subject_ids)

## EDIT for NERO Trial
## subject IDs have a prefix NE2-
## UPDATED on 30 March 2026, moved this to global variable
## set in config.R
df_db_subjects$idAnonymised = paste0(gcvPrefix, df_db_subjects$idAnonymised)
## sanity check
head(df_db_subjects)

# Merge our dataframe with the subject table data to get the idUnit for each record
df_ingestion_ready <- merge(df_visit_ingest, df_db_subjects, by.x = c("idAnonymised", "Visit"), by.y = c("idAnonymised", "Visit"))

# Check if the merge was successful
if (nrow(df_ingestion_ready) == 0) {
  logger$log("Error: No matching records found in the 'subject' table. The previous script may not have run correctly.", level = "ERROR")
  stop("ERROR: Could not find matching subjects and visits in the database.")
}

# --- 6. Deduplication Check ---
logger$log("Checking for existing 'Visit_type' records to prevent duplication...", level = "INFO")

# Query the database for existing 'Visit_type' records
existing_records_query <- sprintf(
  "SELECT Subject_idUnit, Value FROM clinicaldata WHERE Study_idStudy = %d AND Type = 'Visit_type';",
  study_id
)
df_existing <- DBI::dbGetQuery(con, existing_records_query)

# If there are existing records, remove them from our ingestion dataframe
if (nrow(df_existing) > 0) {
  # Create a unique composite key for both dataframes to perform the check
  existing_keys <- paste(df_existing$Subject_idUnit, df_existing$Value, sep = "_")
  ingestion_keys <- paste(df_ingestion_ready$idUnit, df_ingestion_ready$Value, sep = "_")
  
  # Find which records in the ingestion dataframe are NOT in the existing keys
  new_records_mask <- !(ingestion_keys %in% existing_keys)
  
  # Subset the ingestion dataframe to keep only the new records
  initial_record_count <- nrow(df_ingestion_ready)
  df_ingestion_ready <- df_ingestion_ready[new_records_mask, ]
  skipped_records <- initial_record_count - nrow(df_ingestion_ready)
  
  if (skipped_records > 0) {
    logger$log(sprintf("Found %d existing records that will be skipped to prevent duplication.", skipped_records), level = "INFO")
  }
} else {
  logger$log("No existing 'Visit_type' records found. All records will be ingested.", level = "INFO")
  skipped_records <- 0
}

# --- 7. Populate the ClinicalData Table with a Bulk Write ---
if (nrow(df_ingestion_ready) > 0) {
  logger$log(sprintf("Beginning bulk insertion of %d NEW records into 'clinicaldata' table...", nrow(df_ingestion_ready)), level = "INFO")
  
  # Select only the columns needed for insertion and rename 'idUnit' to 'Subject_idUnit'
  df_to_insert <- data.frame(
    Type = "Visit_type",
    Value = df_ingestion_ready$Value,
    Description = df_ingestion_ready$Description,
    Subject_idUnit = df_ingestion_ready$idUnit,
    Study_idStudy = study_id,
    stringsAsFactors = FALSE
  )
  
  # Use dbWriteTable for bulk, efficient insertion
  DBI::dbWriteTable(con, "clinicaldata", df_to_insert, row.names = FALSE, append = TRUE)
  
  logger$log("Insertion process complete.", level = "INFO")
  
} else {
  logger$log("No new records to insert. Exiting insertion process.", level = "INFO")
}

# --- 8. Validation and Reporting ---
# Query the database to get the count of all 'Visit_type' rows
query_count <- sprintf("SELECT COUNT(*) FROM clinicaldata WHERE Study_idStudy = %d AND Type = 'Visit_type';", study_id)
db_count <- DBI::dbGetQuery(con, query_count)

# Compare the count from the database with the number of rows that were ready for insertion
expected_count <- nrow(df_ingestion_ready)
if (db_count[1, 1] == (expected_count + skipped_records)) {
  logger$log("Validation SUCCESS: The total number of 'Visit_type' rows matches the expected count (new + skipped).", level = "INFO")
  logger$report_paragraph("<b>SUCCESS:</b> The total number of 'Visit_type' rows in the 'clinicaldata' table matches the number of rows that were processed. This confirms the write operation was successful and duplicates were correctly handled.")
} else {
  logger$log(sprintf("Validation FAILED: Expected a total of %d rows but found %d in the database.", expected_count + skipped_records, db_count[1, 1]), level = "WARNING")
  logger$report_paragraph(sprintf("<b>WARNING:</b> Validation Failed. Expected %d new rows but found %d in the 'clinicaldata' table. Data integrity issues may exist.", expected_count, db_count[1, 1]))
}

# --- 9. Finalize Script ---
logger$log("Closing database connection...", level = "INFO")
DBI::dbDisconnect(con)
logger$log("Database connection closed.", level = "INFO")
logger$finalize()
