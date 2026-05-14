# Name: app.R
# Auth: u.niazi@soton.ac.uk
# Date: 16/01/2026
# Desc: Wrapper to launch the ML/ExpressionSet Analysis app

# 1. Source the global dependencies
source('globals.R') 

# 2. Source the UI and Server logic files
source('ml_ui.R')
source('ml_server.R')

# 3. Launch the application
# 'ui' is defined in ml_ui.R, 'server' in ml_server.R
shinyApp(ui = ui, server = server)