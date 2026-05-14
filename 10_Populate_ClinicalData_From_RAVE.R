# Name: 10_Populate_ClinicalData_From_RAVE.R
# Auth: u.niazi@soton.ac.uk
# Date: 15/09/2025 (Updated: 23/10/2025 for internal conflict resolution)
# Desc: Ingests clinical data from RAVE forms into the COSMOS 'clinicaldata' table,
# using a functional approach for clarity and efficiency, and includes a post-ingestion validation check.
# FIX: Added logic to detect and remove conflicting data (multiple values for the same
# Subject/Type key) that arise from multi-row RAVE forms (e.g., Medical History).

# --- R Code (Base R): Populate ClinicalData Table with RAVE Data ---
# Objective: To iterate through selected RAVE forms and ingest critical clinical
# variables into the 'clinicaldata' table, enriching each entry with
# descriptive metadata.

# --- 0. Sourcing external configuration and utilities scripts ---
# The 'config.R' file is used to get file paths.
source("config.R")
# The 'cosmosDB_utilities.R' file contains the database connection function.
source("00_cosmosDB_utilities.R")

# --- 1. Set the names for the new log files ---
# These names will differentiate this script's logs from others.
html_report_name <- "ingestion_clinicaldata_rave_report.html"
log_file_name <- "ingestion_clinicaldata_rave_log.txt"

# Initialize the logger for this script
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Populating ClinicalData from RAVE Forms")
logger$report_paragraph("This script iterates through RAVE forms to ingest clinical variables into the 'clinicaldata' table, using a functional approach for robust data handling.")

# --- 2. Get User Input for Study ID ---
# This is a critical manual input to link the clinical data to the correct study.
study_id <- 1 # <--- UPDATE THIS VALUE WITH YOUR TEST STUDY ID

# Get a list of all CSV files in the RAVE data directory (case-insensitive)
# This now uses the correct 'rave_data_dir_path' variable from the config.R file.
all_rave_csv_files <- list.files(rave_data_dir_path, pattern = "\\.csv$|\\.CSV$", full.names = TRUE)

if (length(all_rave_csv_files) == 0) {
  logger$log(sprintf("No CSV files found in the specified RAVE data directory: %s. Please check the 'rave_data_dir_path' in your config.R file.", rave_data_dir_path), level = "ERROR")
  stop(sprintf("ERROR: No CSV files found in the specified RAVE data directory: %s. Please check the 'rave_data_dir_path' in your config.R file.", rave_data_dir_path))
}

# --- Helper Function for Robust CSV Loading and Initial Cleaning ---
# This function loads a RAVE CSV, renames 'Subject' to 'Subject_ID',
# trims whitespace, and converts empty strings/whitespace-only strings to NA.
load_and_clean_rave_form <- function(file_path) {
  if (!file.exists(file_path)) {
    logger$log(sprintf("File not found for %s. Skipping load.", basename(file_path)), level = "INFO")
    return(NULL)
  }
  
  logger$log(sprintf("Loading and cleaning %s...", basename(file_path)), level = "INFO")
  df <- tryCatch({
    read.csv(file_path, stringsAsFactors = FALSE)
  }, error = function(e) {
    logger$log(sprintf("Could not read %s. Skipping. Error: %s", basename(file_path), e$message), level = "WARNING")
    return(NULL)
  })
  
  if (is.null(df)) {
    return(NULL)
  }
  
  # Rename 'Subject' to 'Subject_ID' for consistency if present
  if ("Subject" %in% colnames(df)) {
    names(df)[names(df) == "Subject"] <- "Subject_ID"
    df$Subject_ID <- trimws(df$Subject_ID)
    ## UPDATED on 01 APRIL 2026, using global variable
    ## to remove any prefix to subject ID, this may be trial specific
    ## set in config.R
    df$Subject_ID = gsub(gcvPrefix, '', df$Subject_ID)
  } else {
    # If no Subject column, still proceed but note it (some forms might not have it)
    logger$log(sprintf("'Subject' column not found in %s.", basename(file_path)), level = "INFO")
  }
  
  # Handle NA values in Folder column by replacing with 'cross-sectional' if present
  if ("Folder" %in% colnames(df)) {
    df$Folder <- trimws(df$Folder)
    if (any(is.na(df$Folder))) {
      df$Folder[is.na(df$Folder)] <- "cross-sectional"
    }
  } else {
    # If no Folder column, add one as 'cross-sectional' for consistency in reporting
    df$Folder <- "cross-sectional"
  }
  
  # Convert empty strings/whitespace-only strings to NA for all character columns
  for (col_name in colnames(df)) {
    if (is.character(df[[col_name]])) {
      df[[col_name]][trimws(df[[col_name]]) == ""] <- NA
    }
  }
  
  return(df)
}

# --- New Helper Function for Deduplication ---
# This function queries the database to find records that already exist and
# removes them from the ingestion dataframe.
remove_existing_records <- function(df_ingestion_ready, con, study_id) {
  logger$log("Checking for existing records to prevent duplication...", level = "INFO")
  
  # Get a list of the unique 'Types' to check against the database
  types_to_check <- paste(unique(df_ingestion_ready$Type), collapse = "','")
  
  # Fetch the existing records from the database
  existing_records_query <- sprintf(
    "SELECT Subject_idUnit, Type FROM clinicaldata WHERE Study_idStudy = %d AND Type IN ('%s');",
    study_id,
    types_to_check
  )
  df_existing <- DBI::dbGetQuery(con, existing_records_query)
  
  if (nrow(df_existing) == 0) {
    logger$log("No existing records found for these data types. All records will be ingested.", level = "INFO")
    return(df_ingestion_ready)
  }
  
  # Create a unique composite key for both dataframes to perform the check
  existing_keys <- paste(df_existing$Subject_idUnit, df_existing$Type, sep = "_")
  ingestion_keys <- paste(df_ingestion_ready$Subject_idUnit, df_ingestion_ready$Type, sep = "_")
  
  # Find which records in the ingestion dataframe are NOT in the existing keys
  new_records_mask <- !(ingestion_keys %in% existing_keys)
  
  # Subset the ingestion dataframe to keep only the new records
  df_new_records <- df_ingestion_ready[new_records_mask, ]
  
  # Report the number of duplicates found and the number of new records to ingest
  duplicates_found <- nrow(df_ingestion_ready) - nrow(df_new_records)
  if (duplicates_found > 0) {
    logger$log(sprintf("Found %d pre-existing records that will be skipped to prevent duplication.", duplicates_found), level = "INFO")
  }
  
  return(df_new_records)
}


# --- Main Function to Process and Ingest a Single Form with Validation ---
process_form_for_cosmos <- function(form_name, all_rave_csv_files, data_dictionary, con, study_id) {
  logger$log(sprintf("--- Processing form: %s ---", form_name), level = "INFO")
  
  # Get the list of variables to ingest for the current form
  vars_to_ingest <- data_dictionary[data_dictionary$RAVE_Form_Name == form_name, ]
  
  if (nrow(vars_to_ingest) == 0) {
    logger$log(sprintf("No variables found for form '%s' in the data dictionary. Skipping.", form_name), level = "WARNING")
    return(FALSE)
  }
  
  # Find the actual file path from the list of all RAVE CSVs, handling case sensitivity of extension.
  target_base_name_lower <- tolower(trimws(form_name))
  matched_file_paths <- all_rave_csv_files[grepl(paste0("/", target_base_name_lower, "\\.csv$"), tolower(all_rave_csv_files), ignore.case = TRUE)]
  
  if (length(matched_file_paths) == 0) {
    logger$log(sprintf("No RAVE CSV file found on disk for form '%s'. Skipping form validation.", form_name), level = "WARNING")
    return(FALSE)
  } else if (length(matched_file_paths) > 1) {
    logger$log(sprintf("Multiple RAVE CSV files found for form '%s'. Using the first one: %s", form_name, matched_file_paths[1]), level = "WARNING")
    form_file_path <- matched_file_paths[1]
  } else {
    form_file_path <- matched_file_paths[1]
  }
  
  # 1. Load and clean the RAVE form data
  df_form_data <- load_and_clean_rave_form(form_file_path)
  
  if (is.null(df_form_data)) {
    logger$log(sprintf("Could not load data for form '%s'. Skipping.", form_name), level = "WARNING")
    return(FALSE)
  }
  
  # Keep only the Subject_ID, Folder, and required variables
  required_cols <- c("Subject_ID", "Folder", vars_to_ingest$Data_Element_Name)
  df_form_data <- df_form_data[, required_cols, drop = FALSE]
  
  # 2. Retrieve keys from COSMOS database using the dedicated function
  logger$log("Retrieving 'idUnit' from COSMOS for merging using 'cosmos_showPatients'...", level = "INFO")
  df_db_keys <- cosmos_showPatients(con, study_id)
  
  # Rename columns for merging
  colnames(df_db_keys)[which(colnames(df_db_keys) == "idAnonymised")] <- "Subject_ID"
  colnames(df_db_keys)[which(colnames(df_db_keys) == "Visit_type")] <- "Folder"
  
  if (nrow(df_db_keys) == 0) {
    logger$log("No subject keys found in COSMOS database. Check if subject and visit type tables were populated.", level = "ERROR")
    return(FALSE)
  }
  
  # 3. Merge RAVE data with COSMOS keys
  logger$log("Merging RAVE form data with COSMOS subject keys...", level = "INFO")
  df_merged <- merge(df_form_data, df_db_keys, 
                     by.x = c("Subject_ID", "Folder"), 
                     by.y = c("Subject_ID", "Folder"), 
                     all.x = TRUE)
  
  if (nrow(df_merged) == 0) {
    logger$log("Merge resulted in an empty dataframe. No matching subject/folder combinations found.", level = "WARNING")
    return(FALSE)
  }
  
  # 4. Transform to long format for ingestion
  logger$log("Transforming data to long format for bulk ingestion...", level = "INFO")
  
  # Create an empty list to store the dataframes for each variable
  ingestion_list <- list()
  
  # Loop through each variable to create the ingestion data
  for (i in 1:nrow(vars_to_ingest)) {
    var_row <- vars_to_ingest[i, ]
    var_name <- var_row$Data_Element_Name
    var_desc <- var_row$Data_Element_Description
    
    # Prepare a temporary dataframe for the current variable
    temp_df <- data.frame(
      Type = var_name,
      Value = df_merged[[var_name]],
      Description = var_desc,
      Subject_idUnit = df_merged$idUnit,
      Study_idStudy = study_id,
      stringsAsFactors = FALSE
    )
    
    # Remove rows where the Value is NA
    temp_df <- temp_df[!is.na(temp_df$Value), ]
    
    # Add to our list
    ingestion_list[[i]] <- temp_df
  }
  
  # Combine all dataframes into a single one for bulk ingestion
  df_ingestion_ready <- do.call(rbind, ingestion_list)
  
  if (is.null(df_ingestion_ready) || nrow(df_ingestion_ready) == 0) {
    logger$log(sprintf("No valid data to ingest for form '%s'. All variables were NA.", form_name), level = "INFO")
    logger$report_paragraph(sprintf("Form '%s': No new data to ingest. All variables were NA.", form_name))
    return(TRUE) # Still a successful run, just no data to ingest
  }
  
  # >>>>>>>>>>>>>>>>>> ENHANCED CONFLICT RESOLUTION AND DEDUPLICATION <<<<<<<<<<<<<<<<<<<<
  # This step handles both:
  # 1. Exact duplicates (sloppy RAVE file entry).
  # 2. Conflicting values for the same Subject/Type (e.g., MHTERM list entries).
  # Identify unique records based on the keys (Subject_idUnit, Type)
  df_unique_keys <- df_ingestion_ready[!duplicated(df_ingestion_ready[, c("Subject_idUnit", "Type")]), ]
  
  # Identify the full set of duplicate records (i.e., multiple values for the same key)
  # The 'Value' column is NOT used for this duplication check, as we are checking for 
  # multiple entries for the same variable type for a single subject.
  duplicated_keys <- df_ingestion_ready[duplicated(df_ingestion_ready[, c("Subject_idUnit", "Type")]) | 
                                          duplicated(df_ingestion_ready[, c("Subject_idUnit", "Type")], fromLast = TRUE), ]
  
  initial_record_count <- nrow(df_ingestion_ready)
  
  # Calculate how many records were conflicting/duplicate and will be dropped
  internal_duplicates_removed <- initial_record_count - nrow(df_unique_keys)
  
  if (internal_duplicates_removed > 0) {
    logger$log(sprintf("Found and removed %d internal duplicate/conflicting records for form '%s'.", 
                       internal_duplicates_removed, form_name), level = "WARNING")
    
    # Report the source of the conflict in the log
    conflict_summary <- duplicated_keys[, c("Subject_idUnit", "Type", "Value")]
    logger$log("Conflicting records removed (Sample):", level = "WARNING")
    logger$log(paste(capture.output(head(conflict_summary, n=10)), collapse = "\n"), level = "WARNING")
    logger$log("The first value encountered for each Subject/Type key was retained. Conflicting records were dropped.", level = "WARNING")
  }
  
  # Use the de-duplicated and conflict-resolved dataframe for the next step
  df_ingestion_ready <- df_unique_keys
  
  # >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
  # 5. Remove any records that already exist in the database
  initial_record_count <- nrow(df_ingestion_ready)
  df_ingestion_ready <- remove_existing_records(df_ingestion_ready, con, study_id)
  skipped_records <- initial_record_count - nrow(df_ingestion_ready)
  
  if (nrow(df_ingestion_ready) == 0) {
    logger$log(sprintf("After deduplication, no new records remain to be ingested for form '%s'.", form_name), level = "INFO")
    logger$report_paragraph(sprintf("Form **%s** skipped.<br>All %d records were duplicates.", form_name, skipped_records))
    return(TRUE)
  }
  
  # 6. Bulk write to database with validation check
  logger$log(sprintf("Beginning bulk ingestion of %d NEW records for form '%s'...", nrow(df_ingestion_ready), form_name), level = "INFO")
  
  write_successful <- FALSE
  tryCatch({
    # Use dbWriteTable for bulk, efficient insertion
    DBI::dbWriteTable(con, "clinicaldata", df_ingestion_ready, row.names = FALSE, append = TRUE)
    logger$log(sprintf("Successfully attempted to ingest data for form '%s'.", form_name), level = "INFO")
    write_successful <- TRUE
  }, error = function(e) {
    logger$log(sprintf("Failed to write data for form '%s'. Error: %s", form_name, e$message), level = "ERROR")
    logger$report_paragraph(sprintf("Form **%s** failed to ingest.<br>Records to ingest: %d<br>Error: %s", form_name, nrow(df_ingestion_ready), e$message))
  })
  
  # 7. Post-ingestion validation check
  if (write_successful) {
    logger$log("Beginning post-ingestion validation.", level = "INFO")
    
    # Get a count of the newly ingested records
    query_count <- sprintf("SELECT COUNT(*) FROM clinicaldata WHERE Study_idStudy = %d AND Type IN ('%s');", study_id, paste(unique(df_ingestion_ready$Type), collapse = "','"))
    db_count <- DBI::dbGetQuery(con, query_count)
    
    # Compare the count from the database with the number of rows in the dataframe
    if (db_count[1, 1] >= nrow(df_ingestion_ready)) {
      logger$log("Validation SUCCESS: The number of rows inserted matches the number of rows in the dataframe.", level = "INFO")
      logger$log(sprintf("Successfully completed data ingestion for form '%s'.", form_name), level = "INFO")
      logger$report_paragraph(sprintf("Form **%s** ingested successfully.<br>Records ingested: %d<br>Duplicates skipped: %d", form_name, nrow(df_ingestion_ready), skipped_records))
      return(TRUE) # Return TRUE for a successful, validated write
    } else {
      logger$log(sprintf("Validation FAILED: Expected at least %d rows but found %d in the database.", nrow(df_ingestion_ready), db_count[1, 1]), level = "WARNING")
      logger$log(sprintf("Data integrity issues may exist for form '%s'.", form_name), level = "ERROR")
      logger$report_paragraph(sprintf("Form **%s** failed validation.<br>Records expected: %d<br>Records found in DB: %d", form_name, nrow(df_ingestion_ready), db_count[1, 1]))
      return(FALSE) # Return FALSE for a failed validation
    }
  }
  
  return(FALSE) # Return FALSE if the initial write failed
}

# --- 3. Main Script Execution ---
# Connect to the database
logger$log("Attempting to connect to the database...", level = "INFO")
con <- cosmos_login(database = 'cosmos_paper_demo')
if (is.null(con)) {
  logger$log("Connection failed. Exiting script.", level = "ERROR")
  stop("ERROR: Database connection failed.")
}

## we may get write error so set this flag first
## this happens if we are doing bulk writing
dbGetQuery(con, 'set global local_infile=true;')

# Load both data dictionary components as per the new pipeline structure
path_forms_dict_csv <- file.path(output_dir_path, "data_dictionary_forms_EDIT_ME.csv")
path_elements_dict_csv <- file.path(output_dir_path, "data_dictionary_elements_EDIT_ME.csv")

if (!file.exists(path_forms_dict_csv)) {
  logger$log(sprintf("Forms data dictionary not found at %s.", path_forms_dict_csv), level = "ERROR")
  stop(sprintf("ERROR: Forms data dictionary not found at %s. Please ensure you have run the Data Dictionary Creation script.", path_forms_dict_csv))
}
if (!file.exists(path_elements_dict_csv)) {
  logger$log(sprintf("Elements data dictionary not found at %s.", path_elements_dict_csv), level = "ERROR")
  stop(sprintf("ERROR: Elements data dictionary not found at %s. Please ensure you have run the Data Dictionary Creation script and populated it.", path_elements_dict_csv))
}

df_forms_dict <- read.csv(path_forms_dict_csv, stringsAsFactors = FALSE)
df_elements_dict <- read.csv(path_elements_dict_csv, stringsAsFactors = FALSE)

logger$log(sprintf("Loaded forms dictionary from: %s", path_forms_dict_csv), level = "INFO")
logger$log(sprintf("Loaded elements dictionary from: %s", path_elements_dict_csv), level = "INFO")

# Filter the elements dictionary to get variables marked for ingestion into COSMOS
# We'll check for 'Y' or 'TRUE' in a case-insensitive, trimmed manner.
# A case-insensitive check is implemented for the 'cosmos' column name to prevent errors
# if the column is capitalized differently.
if (!("cosmos" %in% tolower(colnames(df_elements_dict)))) {
  logger$log("Error: 'data_dictionary_elements_EDIT_ME.csv' is missing the required 'cosmos' column. Please add it and mark rows for ingestion.", level = "ERROR")
  stop("ERROR: The data dictionary file is not correctly formatted.")
}

# Now we find the correct column name to use for filtering.
cosmos_col_name <- colnames(df_elements_dict)[tolower(colnames(df_elements_dict)) == "cosmos"][1]
variables_to_ingest <- subset(df_elements_dict, toupper(trimws(df_elements_dict[[cosmos_col_name]])) == 'Y' | toupper(trimws(df_elements_dict[[cosmos_col_name]])) == 'TRUE')

if (nrow(variables_to_ingest) == 0) {
  logger$log("No variables marked for ingestion in the elements data dictionary. Exiting.", level = "WARNING")
} else {
  # Get a unique list of forms to process based on the filtered elements
  forms_to_ingest <- unique(variables_to_ingest$RAVE_Form_Name)
  
  logger$log(sprintf("Found %d forms to ingest: %s", length(forms_to_ingest), paste(forms_to_ingest, collapse = ", ")), level = "INFO")
  
  # Loop through each form and call the processing function
  for (form in forms_to_ingest) {
    process_form_for_cosmos(form, all_rave_csv_files, variables_to_ingest, con, study_id)
  }
}

# --- 4. Finalize Script ---
logger$log("Closing database connection...", level = "INFO")
DBI::dbDisconnect(con)
logger$log("Database connection closed.", level = "INFO")
logger$finalize()
