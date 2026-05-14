# Name: 08_Populate_Subject_Table.R
# Auth: u.niazi@soton.ac.uk; c.a.k.roberts@soton.ac.uk
# Date: 24/11/2025
# Desc: Loads data files, creates a dataframe for the 'subject' table,
#       and populates it in the local COSMOS database.
#       
# --- R Code (Base R): Populate Subject Table ---
# Objective: To create and ingest the subject-level data into the
#            COSMOS database's 'subject' table.


### This script assumes you have already set up the COSMOS database locally 
### using the SQL script.

### This also assumes you have inserted study 1 into the database prior to running
### this code. That can be done within MySQL using this query:
#INSERT INTO `study` 
#(`idStudy`, `StudyName`, `Disease`, `Treatment`) 
#VALUES 
#(1, 'FAKE Trial', 'Oncology', 'Investigational Drug');


# --- 0. Sourcing external configuration and utilities scripts ---
# The 'config.R' file is used to get file paths.
source("config.R")
# The 'cosmosDB_utilities.R' file contains the database connection function.
source("00_cosmosDB_utilities.R")

# --- 1. Set the names for the new log files ---
# These names will differentiate this script's logs from others.
html_report_name <- "ingestion_report.html"
log_file_name <- "ingestion_log.txt"

# Initialize the logger for this script
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Populating the COSMOS 'subject' Table")
logger$report_paragraph("This script loads the subject and folder data to create a dataframe for ingestion into the 'subject' table, ensuring that the subject and visit information is correctly logged in the database.")

# --- 2. Get User Input for Study ID ---
# This is a critical manual input to link the subjects to the correct study.
# Please manually enter the Study ID from your test database.
study_id <- 1 # <--- UPDATE THIS VALUE WITH YOUR TEST STUDY ID

# --- 3. Load and Prepare Dataframes ---
logger$log("Loading raw subject folder presence data...", level = "INFO")
# Load the subject folder presence data from the .rds file
df_subject_presence <- readRDS(file.path(output_dir_path, "subject_folder_presence_raw.rds"))

logger$log("Loading manual folder sequencing data...", level = "INFO")
# Load the manually edited folder sequencing data from the .csv file
df_folders_to_sequence <- read.csv(file.path(output_dir_path, "folders_to_sequence_MANUAL_EDIT.csv"), stringsAsFactors = FALSE)

# Check if required files were loaded successfully
if (is.null(df_subject_presence) || nrow(df_subject_presence) == 0) {
  logger$log("Error: 'subject_folder_presence_raw.rds' is empty or not found.", level = "ERROR")
  stop("ERROR: The subject presence file could not be loaded.")
}
if (is.null(df_folders_to_sequence) || nrow(df_folders_to_sequence) == 0) {
  logger$log("Error: 'folders_to_sequence_MANUAL_EDIT.csv' is empty or not found.", level = "ERROR")
  stop("ERROR: The folder sequence file could not be loaded.")
}

# --- 4. Create the Subject Table Dataframe ---
logger$log("Creating dataframe for subject table ingestion...", level = "INFO")

# Merge the two dataframes to get the visit number for each subject folder
df_merged <- merge(df_subject_presence, df_folders_to_sequence, by.x = "Folder", by.y = "Folder_Name")

# Create the final dataframe with columns matching the COSMOS schema
df_subject_ingest <- data.frame(
  idAnonymised = df_merged$Subject_ID,
  Visit = df_merged$Sequence,
  Study_idStudy = study_id,
  stringsAsFactors = FALSE
)


# Remove any duplicate rows that might arise from the join
df_subject_ingest <- unique(df_subject_ingest)

# sanity check
if (nrow(df_subject_ingest) != nrow(df_merged)) stop('#sanity check - duplicated subject:folder combinations, not expected')

logger$log(sprintf("Dataframe created with %d rows, ready for ingestion.", nrow(df_subject_ingest)), level = "INFO")
logger$report_table(head(df_subject_ingest), caption = "First 6 rows of the dataframe to be ingested")

### For NERO Trial - subject id has some prefix letters - remove those and leave only numbers
# cvPrefix = 'NE2-'
## UPDATED on 30 March 2026, moved this to global variable
## set in config.R
df_subject_ingest$idAnonymised = gsub(gcvPrefix, '', df_subject_ingest$idAnonymised)

# --- 5. Connect to Database and Write Data ---
# Use the provided login function to connect to the database.
logger$log("Attempting to connect to the database...", level = "INFO")
con <- cosmos_login(database = 'cosmos_paper_demo')

logger$log("Connection successful. Writing dataframe to 'subject' table.", level = "INFO")

## we may get write error so set this flag first 
dbGetQuery(con, 'set global local_infile=true;')

# Write the dataframe to the 'subject' table. The append=TRUE ensures new rows are added.
tryCatch({
  DBI::dbWriteTable(con, "subject", df_subject_ingest, row.names = FALSE, append = TRUE)
  logger$log("Successfully wrote data to 'subject' table.", level = "INFO")
}, error = function(e) {
  logger$log(sprintf("Failed to write to database. Error: %s", e$message), level = "ERROR")
  stop("ERROR: Failed to write to the 'subject' table.")
})

# --- 6. Basic Validation Check ---
logger$log("Performing a basic validation check on the inserted data...", level = "INFO")
# Query the database to get the count of newly inserted rows
query_count <- sprintf("SELECT COUNT(*) FROM subject WHERE Study_idStudy = %d;", study_id)
db_count <- DBI::dbGetQuery(con, query_count)

if (db_count[1, 1] == nrow(df_subject_ingest)) {
  logger$log("Validation SUCCESS: The number of rows inserted matches the number of rows in the dataframe.", level = "INFO")
  logger$report_paragraph("<b>SUCCESS:</b> The number of rows in the 'subject' table matches the number of rows in the dataframe that was written. This confirms the write operation was successful.")
} else {
  logger$log(sprintf("Validation FAILED: Expected %d rows but found %d in the database.", nrow(df_subject_ingest), db_count[1, 1]), level = "WARNING")
  logger$report_paragraph(sprintf("<b>WARNING:</b> Validation Failed. Expected %d rows in the 'subject' table but found %d. Data integrity issues may exist.", nrow(df_subject_ingest), db_count[1, 1]))
}

# --- 7. Finalize Script ---
logger$log("Closing database connection...", level = "INFO")
DBI::dbDisconnect(con)
logger$log("Database connection closed.", level = "INFO")
logger$finalize()
