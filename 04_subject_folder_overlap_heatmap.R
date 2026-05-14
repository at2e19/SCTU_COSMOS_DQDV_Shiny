# Name: 04_subject_folder_overlap_heatmap.R
# Auth: u.niazi@soton.ac.uk
# Date: 22/10/2025
# Desc: Create a subject by visit/folder matrix - NERO Trial

# --- R Code (Base R): Part 2 - Construct Ordered Matrix, Heatmap, and Database Export ---
# Objective: Load raw Subject-Folder presence data and the manually provided folder sequence.
# Construct an ordered subject-by-folder matrix, visualize it as a heatmap,
# and prepare a CSV export for populating the COSMOS database.

# --- 0. Sourcing external configuration and logger script ---
source("config.R")

# Initialize the logger object. This creates the log file and HTML report.
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Processing Subject-Folder Overlap Heatmap")
logger$report_paragraph("Loading previously generated data to create a subject-by-folder matrix and a heatmap visualization.")

# IMPORTANT: Adjust paths as necessary
# Use the paths from config.R for robustness
output_dir <- output_dir_path # Standard directory for processed outputs

# --- 1. Load necessary pre-generated data ---
path_raw_presence_rds <- file.path(output_dir, "subject_folder_presence_raw.rds")
path_master_subjects_rds <- file.path(output_dir, "cosmos_master_subjects.rds") # From your initial subject master list script
# IMPORTANT: Update this path if you saved your manually edited sequence file with a new name!
path_manual_sequence_csv <- file.path(output_dir, "folders_to_sequence_MANUAL_EDIT.csv") 

if (!file.exists(path_raw_presence_rds)) {
  logger$log(sprintf("Raw Subject-Folder presence data not found at %s. Aborting.", path_raw_presence_rds), level = "ERROR")
  stop(sprintf("ERROR: Raw Subject-Folder presence data not found at %s. Please ensure Part 1 script was run successfully.", path_raw_presence_rds))
}
df_subject_folder_presence <- readRDS(path_raw_presence_rds)
logger$log(sprintf("Loaded raw Subject-Folder presence data from: %s", path_raw_presence_rds), level = "INFO")

# Load master subjects for heatmap ordering (rows)
if (file.exists(path_master_subjects_rds)) {
  df_master_subjects <- readRDS(path_master_subjects_rds)
  logger$log(sprintf("Loaded master subject list from: %s", path_master_subjects_rds), level = "INFO")
} else {
  df_master_subjects <- NULL # Set to NULL if not found, handling logic below
  logger$log(sprintf("Master subject list not found at %s. Heatmap rows will not be ordered by final status.", path_master_subjects_rds), level = "WARNING")
}

# --- 2. Load the manually edited folder chronological sequence ---
logger$report_header("Folder Sequence and Matrix Construction")
if (!file.exists(path_manual_sequence_csv)) {
  logger$log(sprintf("Manual folder sequence file not found at %s. Aborting.", path_manual_sequence_csv), level = "ERROR")
  stop(sprintf("ERROR: Manual folder sequence file not found at %s.\nPlease ensure you have run Part 1, manually edited the CSV file with sequences, and saved it.", path_manual_sequence_csv))
}
df_folder_sequence <- read.csv(path_manual_sequence_csv, stringsAsFactors = FALSE)

# Basic validation for the sequence file
if (!"Folder_Name" %in% colnames(df_folder_sequence) || !"Sequence" %in% colnames(df_folder_sequence)) {
  logger$log("Manual folder sequence CSV must contain 'Folder_Name' and 'Sequence' columns. Aborting.", level = "ERROR")
  stop("ERROR: Manual folder sequence CSV must contain 'Folder_Name' and 'Sequence' columns.")
}
if (any(is.na(df_folder_sequence$Sequence))) {
  logger$log(" 'Sequence' column in manual folder sequence CSV contains missing values. Please fill all entries. Aborting.", level = "ERROR")
  stop("ERROR: 'Sequence' column in manual folder sequence CSV contains missing values. Please fill all entries.")
}
if (any(duplicated(df_folder_sequence$Sequence))) {
  logger$log("Duplicate sequence numbers found in your folder sequence CSV. This might indicate an error in ordering.", level = "WARNING")
}
if (any(duplicated(df_folder_sequence$Folder_Name))) {
  logger$log("Duplicate folder names found in your folder sequence CSV. Please ensure each folder name is unique.", level = "WARNING")
}

logger$log(sprintf("Loaded folder chronological sequence from: %s", path_manual_sequence_csv), level = "INFO")
logger$log("Folder sequence order as provided:", level = "INFO")
logger$report_table(df_folder_sequence[order(df_folder_sequence$Sequence), ], caption = "Folder sequence order")

# --- 3. Construct the Subject-by-Folder Matrix ---
unique_subjects <- unique(df_subject_folder_presence$Subject_ID)

# Order folders based on the provided sequence from the manual CSV
# Use intersect to ensure we only include folders actually present in df_subject_folder_presence
# and order them according to the sequence file.
ordered_folders_in_data <- intersect(df_folder_sequence$Folder_Name[order(df_folder_sequence$Sequence)], unique(df_subject_folder_presence$Folder))

# Identify and add any folders that are in the data but NOT in the sequence file
folders_not_sequenced <- setdiff(unique(df_subject_folder_presence$Folder), ordered_folders_in_data)
if (length(folders_not_sequenced) > 0) {
  logger$log(sprintf("The following folders are present in your data but NOT in the provided sequence file: %s. They will appear at the end of the heatmap in alphabetical order.", paste(sort(folders_not_sequenced), collapse = ", ")), level = "WARNING")
  # Add these unsequenced folders to the end, sorted alphabetically
  ordered_folders_in_data <- c(ordered_folders_in_data, sort(folders_not_sequenced))
}

# Initialize an empty matrix with FALSE values
subject_folder_matrix <- matrix(
  FALSE,
  nrow = length(unique_subjects),
  ncol = length(ordered_folders_in_data), # Use ordered folders
  dimnames = list(unique_subjects, ordered_folders_in_data)
)

# Populate the matrix with TRUE where a subject-folder pair exists
for (k in 1:nrow(df_subject_folder_presence)) {
  subject <- df_subject_folder_presence[k, "Subject_ID"]
  folder <- df_subject_folder_presence[k, "Folder"]
  
  if (subject %in% unique_subjects && folder %in% ordered_folders_in_data) { # Double check existence in the ordered folder set
    subject_folder_matrix[subject, folder] <- TRUE
  }
}

logger$log("Head of Subject-by-Folder Presence Matrix (TRUE/FALSE, with chronological folders):", level = "INFO")
logger$report_table(head(subject_folder_matrix[, 1:min(ncol(subject_folder_matrix), 5)]), caption = "First 5 columns of presence matrix")

# Convert to 1/0 for heatmap and saving as CSV
subject_folder_numeric_matrix <- as.numeric(subject_folder_matrix)
dim(subject_folder_numeric_matrix) <- dim(subject_folder_matrix)
dimnames(subject_folder_numeric_matrix) <- dimnames(subject_folder_matrix)

logger$log("Head of Subject-by-Folder Presence Matrix (Numeric 1/0):", level = "INFO")
logger$report_table(head(subject_folder_numeric_matrix[, 1:min(ncol(subject_folder_numeric_matrix), 5)]), caption = "First 5 columns of numeric matrix")


# --- 4. Save the ordered matrix as a CSV ---
output_matrix_csv <- file.path(output_dir, "subject_folder_presence_matrix_ordered.csv")
write.csv(subject_folder_numeric_matrix, output_matrix_csv, row.names = TRUE) # Keep row names for Subject_IDs
logger$log(sprintf("Ordered Subject-by-Folder Presence Matrix saved to: %s", output_matrix_csv), level = "INFO")
logger$report_paragraph(sprintf("Ordered Subject-by-Folder Presence Matrix saved to: <br> %s", basename(output_matrix_csv)))


# --- 5. Visualize as a Heatmap ---
logger$report_header("Heatmap Visualization")
# Reorder rows (subjects) by their Final_Subject_Status from df_master_subjects
plot_matrix <- subject_folder_numeric_matrix # Start with the chronologically ordered matrix
if (!is.null(df_master_subjects) && "Final_Subject_Status" %in% colnames(df_master_subjects)) {
  # Create an ordered list of subjects based on their status
  # Sort by Final_Subject_Status then by Subject_ID
  ordered_subjects_by_status <- df_master_subjects[order(df_master_subjects$Final_Subject_Status, df_master_subjects$Subject_ID), "Subject_ID"]
  
  # Filter and reorder the matrix rows based on this ordered list
  # Only include subjects present in the matrix
  subjects_in_matrix <- rownames(plot_matrix)
  ordered_subjects_for_plot <- intersect(ordered_subjects_by_status, subjects_in_matrix)
  
  # Reorder rows of the matrix for plotting
  plot_matrix <- plot_matrix[ordered_subjects_for_plot, , drop = FALSE]
  logger$log("Heatmap rows ordered by Final_Subject_Status.", level = "INFO")
} else {
  logger$log("df_master_subjects not loaded or missing 'Final_Subject_Status'. Heatmap rows not ordered by status.", level = "INFO")
  # Default to alphabetical order if no status to sort by
  plot_matrix <- plot_matrix[order(rownames(plot_matrix)), ]
}


# --- Heatmap Plot ---
# Adjust margins to fit labels if necessary
# Note: R's base heatmap can be finicky with many labels. You might need to adjust 'mar' and 'cex' for clarity.
png_width <- 1200 # Default width, adjust as needed
png_height <- max(800, nrow(plot_matrix) * 10) # Adjust height based on number of subjects
png_height <- min(png_height, 1500) # Cap max height
png_res <- 100 # Resolution

output_heatmap_png <- file.path(output_dir, "subject_folder_heatmap_chronological.png")
png(output_heatmap_png, width = png_width, height = png_height, res = png_res) 
par(mar = c(10, 8, 4, 2) + 0.1) # Set margins for the plot

heatmap(
  plot_matrix,
  Rowv = NA,           # Do not reorder rows (they are pre-ordered by status)
  Colv = NA,           # Do not reorder columns (they are pre-ordered chronologically)
  col = c("white", "darkgreen"), # Color for FALSE (0) and TRUE (1)
  labCol = colnames(plot_matrix), # Show folder names on x-axis
  labRow = rownames(plot_matrix), # Show subject IDs on y-axis
  main = "Subject-Folder Presence Heatmap (Chronological Folders)",
  xlab = "RAVE Folder (Chronological Visit)",
  ylab = "Subject ID (Ordered by Final Status)",
  cexCol = 0.7, # Adjust font size for column labels
  cexRow = 0.7, # Adjust font size for row labels
  scale='none',
  margins = c(7, 7) # Adjust column label margin if too many folders
)
dev.off()
logger$log(sprintf("Chronological Subject-Folder Presence Heatmap saved to: %s", output_heatmap_png), level = "INFO")

# Embed the generated PNG image in the HTML report
logger$report_image(output_heatmap_png, caption = "Subject-Folder Presence Heatmap")

###### updated on 16/10/2025, adding a section to
## create another heatmap where subjects are clustered based on the
## binary pattern of the data presence/absence 
hcSubjects <- hclust(dist(plot_matrix, method='binary'))

output_heatmap_png2 <- file.path(output_dir, "subject_folder_heatmap_chronological_clustered.png")
png(output_heatmap_png2, width = png_width, height = png_height, res = png_res) 
par(mar = c(10, 8, 4, 2) + 0.1) # Set margins for the plot

heatmap(
  plot_matrix[hcSubjects$order, ],
  Rowv = NA, # Do not reorder rows (they are pre-ordered by hierarchical clustering)
  Colv = NA,           # Do not reorder columns (they are pre-ordered chronologically)
  col = c("white", "darkgreen"), # Color for FALSE (0) and TRUE (1)
  labCol = colnames(plot_matrix), # Show folder names on x-axis
  labRow = rownames(plot_matrix)[hcSubjects$order],# Show subject IDs on y-axis
  main = "Subject-Folder Presence Heatmap (Chronological Folders)",
  xlab = "RAVE Folder (Chronological Visit)",
  ylab = "Subject ID (Ordered by Clustering)",
  cexCol = 0.7, # Adjust font size for column labels
  cexRow = 0.7, # Adjust font size for row labels
  scale='none',
  margins = c(7, 7) # Adjust column label margin if too many folders
)

dev.off()
logger$log(sprintf("Clustered Chronological Subject-Folder Presence Heatmap saved to: %s", output_heatmap_png2), level='INFO')
# Embed the generated PNG image in the HTML report
logger$report_image(output_heatmap_png2, caption = "Clustered Subject-Folder Presence Heatmap")

### this step will be done later when we are preparing 
### inputs for COSMOS - we will use the presence matrix we made earlier.
# # --- 6. Generate CSV for COSMOS Database Population ---
# logger$report_header("Database Export")
# logger$report_paragraph("Generating a CSV file containing Subject ID, Folder, and Chronological Order for database population.")
# # This CSV will contain Subject_ID, Folder, and Chronological_Order
# # based on the presence data and the provided sequence.
# df_cosmos_db_export <- merge(
#   df_subject_folder_presence, # All present subject-folder pairs
#   df_folder_sequence[, c("Folder_Name", "Sequence")], # Add sequence info
#   by.x = "Folder",
#   by.y = "Folder_Name",
#   all.x = TRUE # Keep all subject-folder pairs, even if folder not in sequence (will have NA Sequence)
# )
# names(df_cosmos_db_export)[names(df_cosmos_db_export) == "Sequence"] <- "Chronological_Order"
# 
# # Order for readability/database import readiness
# df_cosmos_db_export <- df_cosmos_db_export[order(df_cosmos_db_export$Subject_ID, df_cosmos_db_export$Chronological_Order), ]
# 
# output_cosmos_db_csv <- file.path(output_dir, "cosmos_subjects_visits_export.csv")
# write.csv(df_cosmos_db_export, output_cosmos_db_csv, row.names = FALSE)
# logger$log(sprintf("COSMOS Database export CSV (Subject_ID, Folder, Chronological_Order) saved to: %s", output_cosmos_db_csv), level = "INFO")
# logger$log("First 10 rows of COSMOS DB export:", level = "INFO")
# logger$report_table(head(df_cosmos_db_export, 10), caption = "First 10 rows of COSMOS DB export")
# logger$report_paragraph(sprintf("COSMOS Database export CSV saved to: <br> %s", basename(output_cosmos_db_csv)))


# --- 7. Finalize Logger ---
logger$finalize()
