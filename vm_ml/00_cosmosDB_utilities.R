# Name: 00_cosmosDB_utilities.R
# Auth: u.niazi@soton.ac.uk
# Date: 28/05/2024
# Desc: a collection of utility functions that can be make it easier to query the db

## copied from https://github.com/uhkniazi/SCTU_COSMIC_DB/blob/d1bc64d3119d99b1107ce0ad62ddd712847bde61/00_cosmosDB_utilities.R#L1
## updated on 11-DEC-2024
## note: added get all clinical data query

## updated on 09-DEC-2025
## added new functions for login via DSN or user and pw options
## these are for using on VM or Testing of Shiny Apps on workstation

#### please see here if you get some errors like
# Error: nanodbc/nanodbc.cpp:3170: 07009
# [Microsoft][ODBC SQL Server Driver]Invalid Descriptor Index 
# Warning message:
#   In dbClearResult(rs) : Result already cleared
## https://stackoverflow.com/questions/45001152/r-dbi-odbc-error-nanodbc-nanodbc-cpp3110-07009-microsoftodbc-driver-13-fo
## you can work around it by changing the index of the longer columns to be towards the end of the query

### log in
## new login methods when using VM or Testing
### DSN Login Function
# Uses the system-defined DSN (e.g., on the VM) for automatic connection.
# Returns the connection object or throws an error.
cosmos_login_dsn = function(dsnName = "sql-cosmos"){
  library(DBI)
  library(odbc)
  
  con = DBI::dbConnect(odbc::odbc(),
                       DSN = dsnName) 
  
  return(con)
}

### User/Pass Login Function
# Uses explicit user ID and password from the Shiny UI.
cosmos_login_userpass = function(user, pass, database = gcDatabaseName){
  library(DBI)
  library(odbc)
  
  # Ensure user and pass are provided before connecting
  if (is.null(user) || is.null(pass) || user == "" || pass == "") {
    stop("User ID and Password are required for manual connection.")
  }
  
  # Note: Retained Trusted_Connection for flexibility if required by the driver setup
  con = DBI::dbConnect(odbc::odbc(),
                       driver = "SQL Server",
                       server = 'sqlatlas.soton.ac.uk',
                       database = database, 
                       uid = user, 
                       pwd = pass, 
                       Trusted_Connection = "True") 
  
  return(con)
}



## original version
# Modified to accept user and password as arguments from the Shiny UI
cosmos_login = function(database = 'cosmos', 
                        user = NULL, 
                        pass = NULL){
  
  # Load required packages
  library(DBI)
  library(odbc)
  
  # Determine UID and PWD source
  if (is.null(user)) {
    # Fallback to RStudio prompt if arguments are NULL (for local testing)
    login_uid = rstudioapi::askForPassword("Database user")
    login_pwd = rstudioapi::askForPassword("Database password")
  } else {
    # Use arguments provided by the Shiny UI/Server
    login_uid = user
    login_pwd = pass
  }
  
  # The Trusted_Connection is often set to 'No' or omitted 
  # when explicit uid/pwd are provided, but for compatibility, we'll keep 
  # it as 'No' since we are explicitly logging in.
  con = DBI::dbConnect(odbc::odbc(),
                       driver = "SQL Server",
                       server = 'sqlatlas.soton.ac.uk',
                       database = database, 
                       uid = login_uid,
                       pwd = login_pwd,
                       Trusted_Connection = "True") # Change to "No" for explicit login
  
  return(con)
}
### log in
## this has been commented out and replaced by a new version of the
## function to work with the VM and new login method
# cosmos_login = function(database = 'cosmos_beta'){
#   # connect to cosmic database
#   library(DBI)
#   library(odbc)
#   
#   con = DBI::dbConnect(odbc::odbc(),
#                        driver = "SQL Server",
#                        server = 'sqlatlas.soton.ac.uk',
#                        database = 'cosmos_beta',
#                        uid = rstudioapi::askForPassword("Database user"),
#                        pwd = rstudioapi::askForPassword("Database password"),
#                        Trusted_Connection = "True")
#   return(con)
# }

### get a list of studies
cosmos_showStudies = function(dbCon){
  dbGetQuery(dbCon, "select idStudy, StudyName, Disease from study")
}

### use the study id to find related level 1 data sets
cosmos_showOmicsData = function(dbCon, studyID){
  if (is.null(studyID)) stop('Error Give study ID')
  dbGetQuery(dbCon, paste("select idDataset, Study_idStudy, OmicsDataType, 
                          Tissue, idDataLevel1, dl1.Type, dl1.FileName, 
                          dl1.Location from dataset inner join 
                          datalevel1 dl1 on 
                          dataset.idDataset = dl1.Dataset_idDataset
                          where dataset.Study_idStudy =",  studyID))
}

### use study id to find all available subjects and time points
cosmos_showPatients = function(dbCon, studyID){
  if (is.null(studyID)) stop('Error Give study ID')
  
  ## save result and use appropriate column names
  df = dbGetQuery(dbCon, paste("select subject.Study_idStudy, idUnit, idAnonymised,
  cd.idClinicalData, cd.Type, cd.Value, cd.Description from subject inner join
  clinicaldata cd on subject.idUnit = cd.Subject_idUnit where 
  subject.Study_idStudy =", studyID, "and cd.Type='Visit_type'"))
  
  if (nrow(df) == 0) stop('No matching study')
  
  i = which(colnames(df) == 'Value')
  colnames(df)[i] = df[1, 'Type']
  i = which(colnames(df) == 'Type')
  df = df[, -i]
  return(df)
}

## get a list of all available clinical variables
cosmos_showAvailableClinicalData = function(dbCon, studyID){
  if (is.null(studyID)) stop('Error Give study ID')
  
  dbGetQuery(dbCon, paste("select count(*) counts, Type, Description from 
  clinicaldata where Study_idStudy =", studyID, "and Type is not null
                          group by Type, Description order by Type"))
}

## get a list of all available metadata for omics samples associated with dataset
cosmos_showAvailableOmicsMetadata = function(dbCon, dataID){
  if (is.null(dataID)) stop('Error Give omics dataset ID')
  
  dbGetQuery(dbCon, paste("select count(*) counts, Type, Description,
  os.Dataset_idDataset idDataset from omicssamplemetadata inner join 
  (select * from omicssample where omicssample.Dataset_idDataset =", dataID, ")
  as os on omicssamplemetadata.OmicsSample_idOmicsSample = os.idOmicsSample 
                          group by omicssamplemetadata.Type,
                          omicssamplemetadata.Description, os.Dataset_idDataset"))
}

## get clinical data of specific type given study id
cosmos_getClinicalDataForStudy = function(dbCon, studyID, clinicalData){
  if (is.null(studyID)) stop('Error give study id')
  if (is.null(clinicalData)) stop('Error give clinical data type')
  
  df = dbGetQuery(dbCon, paste0("select subject.Study_idStudy idStudy, idUnit, idAnonymised, 
  cd.Value timepoint, cd.Description timepoint_des, 
  cd2.Type, cd2.Value, cd2.Description from subject 
  inner join clinicaldata cd 
  on subject.idUnit = cd.Subject_idUnit 
  inner join clinicaldata cd2 
  on subject.idUnit = cd2.Subject_idUnit 
  where subject.Study_idStudy =", studyID, "and cd.Type='Visit_type' 
  and cd2.Type='", clinicalData, "'"))
  
  # rearrange column names, tidy up
  i = which(colnames(df) == 'Value')
  colnames(df)[i] = df[1, 'Type']
  i = which(colnames(df) == 'Type')
  df = df[, -i]
  return(df)
}

## get all clinical data for specific study
## this table can be very large in size
cosmos_getAllClinicalDataForStudy = function(dbCon, studyID){
  ## read all the available clinical data first
  dfAllData = cosmos_showAvailableClinicalData(dbCon, studyID)
  ## sanity check if there is any data
  if (nrow(dfAllData) == 0) stop('Error - no clinical data for given study id')
  
  ## remove visit types first, as this is filled separately later
  i = which(dfAllData$Type %in% c('Visit_type'))
  dfAllData = dfAllData[-i, ]
  
  dfTime = cosmos_getClinicalDataForStudy(dbCon, studyID, 'Visit_type')
  dfTime = dfTime[, c('idStudy', 'idUnit', 'idAnonymised', 'Visit_type', 'Description')]
  
  ## fill the rest of the clinical variables one at a time
  for (i in 1:nrow(dfAllData)){
    cType = dfAllData[i, 'Type']
    dfData = cosmos_getClinicalDataForStudy(dbCon, studyID, cType)
    dfData = dfData[,c('idUnit', cType)]
    dfTime = merge.data.frame(dfTime, dfData, by='idUnit', all.x=T) # doing left outer join
  }
  return(dfTime)
}



## get clinical data of specific type given omics/translational data set
## NOTE: if the clinical data does not exist for the time point matching
## with the omics data time point, the query will return empty
cosmos_getMatchingTimePointClinicalDataForOmics = function(dbCon, dataID, clinicalData){
  if (is.null(dataID)) stop('Error give dataset id')
  if (is.null(clinicalData)) stop('Error give clinical data type')
  
  df = dbGetQuery(dbCon, 
                  paste0("select subject.Study_idStudy idStudy, 
                  omicssample.Dataset_idDataset idDataset, 
                  omicssample.idOmicsSample, osd1.Value SampleName,
                  omicssample.Subject_idUnit idUnit, 
                  subject.idAnonymised, cd1.Value timepoint, 
                  cd1.Description timepoint_des, 
                  cd2.Value ", clinicalData, ", cd2.Description
                  from omicssample 
                  inner join subject 
                  on omicssample.Subject_idUnit = subject.idUnit 
                  inner join 
                  (select * from clinicaldata where Type='Visit_type') as cd1 
                  on omicssample.Subject_idUnit = cd1.Subject_idUnit 
                  inner join (select * from clinicaldata where 
                  Type='", clinicalData, "') as cd2 
                  on omicssample.Subject_idUnit = cd2.Subject_idUnit 
                  inner join (select * from omicssamplemetadata where
                  Type='SampleName') as osd1 on 
                  omicssample.idOmicsSample = osd1.OmicsSample_idOmicsSample 
                  where omicssample.Dataset_idDataset = ", dataID, ""))
  
  return(df)
}

## get clinical data of specific type given omics/translational data set
## NOTE: if the clinical data does exists for ANY time point by matching the
## Omics Sample IDs, Subject anonymised id (regardless of the actual time point
## the omics sample was taken) it will be reported
cosmos_getAnyTimePointClinicalDataForOmics = function(dbCon, dataID, clinicalData){
  if (is.null(dataID)) stop('Error give dataset id')
  if (is.null(clinicalData)) stop('Error give clinical data type')
  df = dbGetQuery(dbCon, 
                  paste0("select subject.Study_idStudy idStudy, 
                  os.Dataset_idDataset idDataset, 
                  os.idOmicsSample idOmicsSample, 
                  os.Subject_idUnit idUnit_omics, 
                  subject.idAnonymised idAnonymised, 
                  cdvisit.Value omics_timepoint, 
                  sub2.idUnit idUnit_matched_timepoint, 
                  cdvisit2.Value clinical_timepoint, 
                  cdsel.Value ", clinicalData, " from subject 
                  inner join omicssample os 
                  on subject.idUnit = os.Subject_idUnit 
                  inner join 
                  (select * from clinicaldata where Type like 'Visit%') as cdvisit 
                  on os.Subject_idUnit = cdvisit.Subject_idUnit 
                  inner join 
                  (select * from subject) as sub2 
                  on subject.idAnonymised = sub2.idAnonymised 
                  inner join 
                  (select * from clinicaldata where Type like 'Visit%') as cdvisit2 
                  on sub2.idUnit = cdvisit2.Subject_idUnit 
                  inner join 
                  (select * from clinicaldata where Type='", clinicalData,"') as cdsel 
                  on sub2.idUnit = cdsel.Subject_idUnit where 
                         os.Dataset_idDataset=", dataID))
  return(df)
}


## get all available clinical data for a subject
## sorted by time point
cosmos_getAllClinicalDataForSubject = function(dbCon, studyID, idAnonymised){
  if (is.null(studyID)) stop('Error give study id')
  if (is.null(idAnonymised)) stop('Error give anonymised subject id')
  
  df = dbGetQuery(dbCon, 
                  paste0("select subject.Study_idStudy idStudy, 
                  idAnonymised, cdv.Value timepoint, 
                  cdv.Description timepoint_des, 
                  notcdv.Type, notcdv.Value, notcdv.Description 
                  from subject 
                  inner join
                  (select * from clinicaldata where Type like 'visit%') cdv 
                  on subject.idUnit = cdv.Subject_idUnit 
                  inner join
                  (select * from clinicaldata where Type not like 'visit%') notcdv
                  on subject.idUnit = notcdv.Subject_idUnit 
                  where subject.idAnonymised = ", idAnonymised, 
                         " and subject.Study_idStudy = ", studyID, " order by cdv.Value"))
  return(df)
}
