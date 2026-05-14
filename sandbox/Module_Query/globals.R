# Name: globals.R
# Auth: u.niazi@soton.ac.uk
# Date: 06/12/2024
# Desc: setting global variables in loading config files

library(shiny)
library(DT)
source('00_cosmosDB_utilities.R')

source('invertedIndex/createInvertedIndex.R')

dbCon = cosmos_login()

## cleaup on app exit
onStop(function() {
  dbDisconnect(dbCon)
})
