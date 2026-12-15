# File: 12_Populate_Dataset.R
# Auth: c.a.k.roberts@soton.ac.uk
# Desc: Populate first table in MySQL database before inputting Level 1 data.
# Date: 18-May-2026
# NOTE: Run once per dataset. Each run appends a new row to the 'dataset' table,
#       and 13_Level1_Data.R expects this dataset to have idDataset = 1.

# Connect to the database
source("00_cosmosDB_utilities.R")
con <- cosmos_login(database = 'cosmos_paper_demo')

## Define the dataset metadata
# We omit 'idDataset' so MySQL can auto-increment it.
# We are using Study_idStudy = 1
dfDataset <- data.frame(
  Study_idStudy = 1,
  OmicsDataType = "RNA-Seq",                 # Extracted from your synthetic_rna file name
  Tissue = "Blood",                          # Replace with your actual tissue type
  Git = "https://github.com/at2e19/SCTU_COSMOS_DQDV_Shiny", # Replace with your repo or commit hash (or NA)
  Date = as.character(Sys.Date()),           # Automatically grabs today's date in YYYY-MM-DD
  Instrument = "Illumina NovaSeq EXAMPLE",      # Replace with your actual instrument (or NA)
  ProcessingSteps = "Fabricated count matrix" # Replace or use NA
)

# Append this new row to the 'dataset' table in your database
dbWriteTable(
  conn = con, 
  name = "dataset", 
  value = dfDataset, 
  append = TRUE,        # Adds to existing table rather than overwriting
  row.names = FALSE     # Prevents R from adding a messy row name column
)

##  Verify the insertion and fetch the generated idDataset
dbGetQuery(con, "SELECT * FROM dataset")

# Close the database connection
dbDisconnect(con)

#################################################################################
