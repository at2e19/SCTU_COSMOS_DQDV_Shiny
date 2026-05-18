# File: 12_Populate_Dataset.R
# Auth: c.a.k.roberts@soton.ac.uk
# Desc: Populate first table in MySQL database before inputting Level 1 data.
# Date: 18-May-2026

# 1. Define the dataset metadata
# We omit 'idDataset' so MySQL can auto-increment it.
# We are using Study_idStudy = 1
dfDataset <- data.frame(
  Study_idStudy = 1,
  OmicsDataType = "RNA-Seq",                 # Extracted from your synthetic_rna file name
  Tissue = "Blood",                          # Replace with your actual tissue type
  Git = "https://github.com/charlieakroberts/SCTU_COSMOS_DQDV_Shiny", # Replace with your repo or commit hash (or NA)
  Date = as.character(Sys.Date()),           # Automatically grabs today's date in YYYY-MM-DD
  Instrument = "Illumina NovaSeq EXAMPLE",      # Replace with your actual instrument (or NA)
  ProcessingSteps = "Fabricated count matrix" # Replace or use NA
)

# 2. Append this new row to the 'dataset' table in your database
dbWriteTable(
  conn = con, 
  name = "dataset", 
  value = dfDataset, 
  append = TRUE,        # Adds to existing table rather than overwriting
  row.names = FALSE     # Prevents R from adding a messy row name column
)

# 3. Verify the insertion and fetch the generated idDataset
dbGetQuery(con, "SELECT * FROM dataset")

#################################################################################
