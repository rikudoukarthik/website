# use blogdown to rebuild all Rmd files in blog at once
blogdown::build_site(build_rmd = function(files) {
    grep("^blog/", files, value = TRUE)
})

# then separately rerender all quarto blog posts
system("quarto render blog/")