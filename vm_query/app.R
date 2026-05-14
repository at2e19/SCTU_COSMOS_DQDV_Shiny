# Name: app.R
# Auth: u.niazi@soton.ac.uk
# Date: 04/11/2025
# Desc: Wrapper to launch the query app

# 1. Source the global dependencies and data connection (if using the old method for now)
source('globals.R') 

# 2. Source the UI and Server logic files
source('query_ui.R')
source('query_server.R')

# 3. Launch the application
# Note: The 'ui' object is defined in query_ui.R
# The 'server' function is defined in query_server.R
shinyApp(ui = ui, server = server)