# Name: globals.R
# Auth: u.niazi@soton.ac.uk
# Date: 16/01/2026 (Updated for Environment-Aware Paths)
# Desc: setting global variables, loading libraries, and configuring 
#       environment-specific path roots with Environment Variable support.

library(shiny)
library(DT)
library(shinyWidgets) # Added for multi-level factor selection
## libraries for working with omics data
library(Biobase)
library(BiocGenerics)
library(limma)
library(downloader)

## global parameters
gcDatabaseName = 'cosmos'

# =========================================================================
# ENVIRONMENT-AWARE PATH CONFIGURATION (Hybrid Approach)
# =========================================================================
# 1. First, check if an environment variable is set (Sys Admin's preferred way)
#    This allows the IT admin to override the path without touching the code.
env_root <- Sys.getenv("COSMOS_SHARE_ROOT")

if (env_root != "") {
  gcShareRoot = env_root
  message("Configuration: Using root from Environment Variable (COSMOS_SHARE_ROOT).")
} else {
  # 2. If no environment variable exists, use automatic detection (Your preferred way)
  if (Sys.info()["sysname"] == "Windows") {
    # Local workstation / Debugging path
    gcShareRoot = "Z:/" 
  } else {
    # Production / Linux VM default path
    gcShareRoot = "/mnt/cosmos/"
  }
  message("Configuration: No environment variable found. Using OS-based default.")
}

# Final Verification
message(paste("System detected:", Sys.info()["sysname"]))
message(paste("File share root set to:", gcShareRoot))

# Note: Use file.path(gcShareRoot, "folder", "file") later to join paths safely.
# =========================================================================

source('00_cosmosDB_utilities.R')

# source('invertedIndex/createInvertedIndex.R')

# =========================================================================
# NOTE: Database login and cleanup are handled reactively in the 
# respective server files (ml_server.R or query_server.R).
# =========================================================================