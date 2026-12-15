# File: 13_Level1_Data.R
# Auth: c.a.k.roberts@soton.ac.uk
# Desc: Organise and Insert Omics Metadata and Level 1 Data for mock dataset.
# Date: 18-May-2026

# connect to database
# The 'cosmosDB_utilities.R' file contains the database connection function
# (it also loads DBI and RMySQL).
source("00_cosmosDB_utilities.R")
con <- cosmos_login(database = 'cosmos_paper_demo')

# --- Study and dataset IDs ---
study_id <- 1 # <--- UPDATE THIS VALUE WITH YOUR TEST STUDY ID

# Look up the dataset created by 12_Populate_Dataset.R for this study.
# idDataset is assigned by MySQL (auto-increment).
dfDatasets <- dbGetQuery(con, sprintf(
  "SELECT idDataset FROM dataset WHERE Study_idStudy = %d ORDER BY idDataset", study_id))
if (nrow(dfDatasets) == 0) {
  stop(sprintf("No dataset found for study %d. Run 12_Populate_Dataset.R first.", study_id))
}
if (nrow(dfDatasets) > 1) {
  warning(sprintf("Study %d has %d datasets (idDataset: %s). Using the most recent. If 12_Populate_Dataset.R was run more than once, remove the extra rows.",
                  study_id, nrow(dfDatasets), paste(dfDatasets$idDataset, collapse = ", ")))
}
dataset_id <- max(dfDatasets$idDataset)
cat(sprintf("Using idDataset = %d for study %d\n", dataset_id, study_id))


exprs_data = read.csv('Dummy/Validation_testing/synthetic_rna_counts_wide.csv')
sample_info = read.csv('Dummy/example/synthetic_rna_metadata.csv')


head(exprs_data)

## read subjects and visit from db
dfDB = dbGetQuery(con, sprintf("select * from subject
inner join
(
select * from clinicaldata
where Type LIKE '%%visit%%' and Study_idStudy = %d
) as sub
on subject.idUnit = sub.Subject_idUnit
where subject.Study_idStudy = %d", study_id, study_id))
                  
head(dfDB)

############

idAnon = dfDB$idAnonymised

visit_number = dfDB$Visit

# Concatenate the strings to build the final format
cSampleName <- paste0("SEQ.F4K", idAnon, ".T", visit_number)

# Optional: Add it as a new column directly to your dataframe so it stays aligned
dfDB$cSampleName <- cSampleName

# Check the results
head(dfDB$cSampleName)

# transpose matrix
exprs_data = t(exprs_data)
head(exprs_data)

dfOmics = data.frame(idAnonymised=as.numeric(idAnon), SampleName=cSampleName)
table(duplicated.data.frame(dfOmics))
table(duplicated(dfOmics$idAnonymised))
head(dfOmics)

## merge the two tables i.e. join subjects from db with omics sample info
## from loaded data
# Merge on BOTH the anonymized ID and the specific sample/visit identifier
dfMerged = merge.data.frame(
  x = dfOmics, 
  y = dfDB, 
  by.x = c('idAnonymised', 'SampleName'), 
  by.y = c('idAnonymised', 'cSampleName')
)

# Check the dimensions
dim(dfMerged)

# Verify the output
head(dfMerged)

## describe the OmicsSample

dbGetQuery(con, 'describe OmicsSample')
dbGetQuery(con, 'select idDataset, Study_idStudy, OmicsDataType, Tissue from dataset')

dfDB_OS = data.frame(Dataset_idDataset=dataset_id,
                     Subject_idUnit=dfMerged$idUnit)

table(duplicated.data.frame(dfDB_OS))
head(dfDB_OS)

# 1. Keep only unique combinations of Dataset and Subject
dfDB_OS_unique <- unique(dfDB_OS)

# 2. Write the data to the OmicsSample table
dbWriteTable(
  conn = con, 
  name = "omicssample", 
  value = dfDB_OS_unique, 
  append = TRUE,        # Append to the existing table
  row.names = FALSE     # Prevent R from writing row names as a column
)

# 3. Verify the insertion
# This will show the newly generated auto-incremented idOmicsSample
head(dbGetQuery(con, "SELECT * FROM OmicsSample"))


# pull info from omicssample table to a new dataframe

dfDB_OS = dbGetQuery(con, sprintf('select * from OmicsSample where Dataset_idDataset=%d', dataset_id))
dim(dfDB_OS)
head(dfDB_OS)
table(duplicated(dfDB_OS$Subject_idUnit))


### merge this with the merged table
head(dfMerged)
dfMerged$Subject_idUnit = dfMerged$idUnit
head(dfMerged)
dfMerged_2 = merge.data.frame(dfDB_OS, dfMerged, 'Subject_idUnit')
dim(dfDB_OS)
dim(dfMerged_2)


## simplify this table 
colnames(dfMerged_2)
head(dfMerged_2)

table(duplicated(dfMerged_2$SampleName))
table(duplicated(dfMerged_2$idOmicsSample))

## Fill out OmicsSampleMetaData table
dbGetQuery(con, 'describe OmicsSampleMetaData')

# Fill out this table using the aligned data in dfMerged_2
dfDB_OSMD = data.frame(
  Type = 'SampleName',
  Value = dfMerged_2$SampleName,                       # Pull from the merged table (120 rows)
  OmicsSample_idOmicsSample = dfMerged_2$idOmicsSample, # Pull from the merged table (120 rows)
  Description = 'Sample ID given to sample'
)

# Check to make sure it built correctly
head(dfDB_OSMD)
dim(dfDB_OSMD) # Should be exactly 120 x 4


# fill this data and get from DB again to update
dbWriteTable(con, name='omicssamplemetadata', value = dfDB_OSMD, append=T, row.names=F)
temp = lapply(dfDB_OSMD$OmicsSample_idOmicsSample, function(x){
  dbGetQuery(con, paste('select * from omicssamplemetadata where OmicsSample_idOmicsSample=',
                        x, 'and Type=\'SampleName\'' ))
})

dfDB_OSMD = do.call(rbind, temp)
dim(dfDB_OSMD)
head(dfDB_OSMD)

dbDisconnect(con)

################################################################################

## Now sort the level 1 data for both T1 and T2

cwd = getwd()

library(Biobase)

con <- cosmos_login(database = 'cosmos_paper_demo')


# Load Expression Data and Format Matrix
dfInput = read.csv('Dummy/Validation_testing/synthetic_rna_counts_wide.csv')

# Set GeneSymbols as row names, then remove the column to keep the matrix numeric
rownames(dfInput) = dfInput$GeneSymbol
dfInput$GeneSymbol = NULL

# Convert to matrix (Rows = Genes, Cols = Samples)
mData = as.matrix(dfInput)

# Create FeatureData matching the matrix rows exactly
dfFeatureData = data.frame(Gene = rownames(mData))
rownames(dfFeatureData) = dfFeatureData$Gene

## Pull Database Metadata
# Use multi-join query to extract data and merge from multiple tables
dfDB = dbGetQuery(con, sprintf("select * from subject
inner join
(select * from clinicaldata where Type like '%%visit%%' and Study_idStudy = %d) as cd_sub
on subject.idUnit = cd_sub.Subject_idUnit
inner join omicssample
on subject.idUnit = omicssample.Subject_idUnit
inner join omicssamplemetadata
on omicssample.idOmicsSample = omicssamplemetadata.OmicsSample_idOmicsSample
where omicssample.Dataset_idDataset = %d
and omicssamplemetadata.Type like 'SampleName'", study_id, dataset_id))

# Extract the visit number ('1', '2', or '3') from the end of the SampleName (Column 16)
sample_timepoint <- gsub(".*\\.T", "", dfDB[,16])

# Keep only the rows where the extracted timepoint perfectly matches the DB 'Visit' column
dfDB <- dfDB[sample_timepoint == as.character(dfDB$Visit), ]


# Now build your sample info table as before
dfSample = data.frame(
  Pt_idAnonymised = dfDB$idAnonymised,
  SampleName = dfDB[,16],               # Pulls the SEQ.F4K... sample names
  TimePoint = dfDB[,7],                 # Pulls the SCR/EOS visit types
  DB_Subject_idUnit = dfDB$Subject_idUnit,
  DB_Omics_Sample_id = dfDB$idOmicsSample
)

# Create a sample info table
dfSample = data.frame(
  Pt_idAnonymised = dfDB$idAnonymised,
  SampleName = dfDB[,16],               # Pulls the SEQ.F4K... sample names
  TimePoint = dfDB[,7],                 # Pulls the SCR/EOS visit types
  DB_Subject_idUnit = dfDB$Subject_idUnit,
  DB_Omics_Sample_id = dfDB$idOmicsSample
)


## Align Metadata to Matrix Columns
# Filter dfSample to keep only samples that actually exist in the CSV count matrix
dfSample = dfSample[!duplicated(dfSample$SampleName), ]

# Find the exact overlap: Samples that exist in BOTH the matrix and the DB
overlapping_samples = intersect(colnames(mData), dfSample$SampleName)

# Subset the expression matrix to keep ONLY those overlapping samples
mData = mData[, overlapping_samples]

# Subset the metadata to keep ONLY those overlapping samples
dfSample_matched = dfSample[dfSample$SampleName %in% overlapping_samples, ]

# Reorder the metadata
dfSample_matched = dfSample_matched[match(colnames(mData), dfSample_matched$SampleName), ]

# set rownames
rownames(dfSample_matched) = dfSample_matched$SampleName
stopifnot(identical(colnames(mData), rownames(dfSample_matched)))

## Create ExpressionSet and Save

oExp = ExpressionSet(
  assayData = mData, 
  phenoData = AnnotatedDataFrame(dfSample_matched), 
  featureData = AnnotatedDataFrame(dfFeatureData)
)


# Save the RDS file (named with the study and dataset IDs so it matches the database record)
rds_file_name <- sprintf('studyID_%d_dataID_%d_RNAseq.rds', study_id, dataset_id)
saveRDS(oExp, file = file.path('Data', rds_file_name))


## Insert Level 1 Record into Database
df_level1 = data.frame(
  Dataset_idDataset = dataset_id,
  FileName = rds_file_name,
  Type = 'R expression set object',
  Location = 'Data',
  ProcessingSteps = 'Raw count matrix from fabricated data. Specifically made to test functionalities of the COSMOS infrastructure.'
)

# Write to database
dbWriteTable(
  conn = con,
  name = 'datalevel1',
  value = df_level1,
  append = TRUE,
  row.names = FALSE
)

dbDisconnect(con)
