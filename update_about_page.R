# order GitHub Actions to update my birthday in the About page

birth_year <- 1999
current_age <- as.integer(format(Sys.Date(), "%Y")) - birth_year

lines <- readLines("about.qmd", warn = FALSE)
lines <- sub(
  "a [0-9]+-year-old from Kerala, India",
  sprintf("a %d-year-old from Kerala, India", current_age),
  lines
)

writeLines(lines, "about.qmd")