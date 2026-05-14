# Name: globals.R
# Auth: u.niazi@soton.ac.uk
# Date: 04/11/2025 (Updated)
# Desc: setting global variables in loading config files

library(shiny)
library(DT)
# ## libraries for working with omics data (included for the analytics app later)
# library(Biobase)
# library(BiocGenerics)
# library(limma)
# library(downloader)

## global parameters
gcDatabaseName = 'cosmos'

source('00_cosmosDB_utilities.R')

source('invertedIndex/createInvertedIndex.R')

# =========================================================================
# CRITICAL FIX: The automatic global database login has been REMOVED.
# The connection is now handled reactively within the server function.
# =========================================================================
# dbCon = cosmos_login() 

# =========================================================================
# CRITICAL FIX: The global cleanup on app exit has been REMOVED.
# The connection cleanup is now handled by the reactive 'onStop' within 
# query_server.R.
# =========================================================================
# onStop(function() {
#   dbDisconnect(dbCon)
# })