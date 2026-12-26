test_that("rtoqmd_dir converts all R scripts in a directory", {
  # Create a temporary directory structure
  temp_dir <- tempfile()
  dir.create(temp_dir)
  dir.create(file.path(temp_dir, "subdir"))
  
  # Create test R files
  writeLines(c("x <- 1", "y <- 2"), file.path(temp_dir, "script1.R"))
  writeLines(c("z <- 3", "w <- 4"), file.path(temp_dir, "script2.R"))
  writeLines(c("a <- 5", "b <- 6"), file.path(temp_dir, "subdir", "script3.R"))
  
  # Convert all scripts
  results <- rtoqmd_dir(temp_dir, render = FALSE)
  
  # Check that all QMD files were created
  expect_true(file.exists(file.path(temp_dir, "script1.qmd")))
  expect_true(file.exists(file.path(temp_dir, "script2.qmd")))
  expect_true(file.exists(file.path(temp_dir, "subdir", "script3.qmd")))
  
  # Check results data frame
  expect_equal(nrow(results), 3)
  expect_equal(sum(results$status == "success"), 3)
  
  # Cleanup
  unlink(temp_dir, recursive = TRUE)
})

test_that("rtoqmd_dir handles non-recursive mode", {
  # Create a temporary directory structure
  temp_dir <- tempfile()
  dir.create(temp_dir)
  dir.create(file.path(temp_dir, "subdir"))
  
  # Create test R files
  writeLines(c("x <- 1"), file.path(temp_dir, "script1.R"))
  writeLines(c("y <- 2"), file.path(temp_dir, "subdir", "script2.R"))
  
  # Convert only top-level scripts
  results <- rtoqmd_dir(temp_dir, recursive = FALSE, render = FALSE)
  
  # Check that only top-level QMD was created
  expect_true(file.exists(file.path(temp_dir, "script1.qmd")))
  expect_false(file.exists(file.path(temp_dir, "subdir", "script2.qmd")))
  
  expect_equal(nrow(results), 1)
  
  # Cleanup
  unlink(temp_dir, recursive = TRUE)
})

test_that("rtoqmd_dir handles exclude_pattern", {
  # Create a temporary directory
  temp_dir <- tempfile()
  dir.create(temp_dir)
  
  # Create test R files
  writeLines(c("x <- 1"), file.path(temp_dir, "script.R"))
  writeLines(c("y <- 2"), file.path(temp_dir, "test_script.R"))
  
  # Convert excluding test files (pattern matches full path)
  results <- rtoqmd_dir(temp_dir, 
                       exclude_pattern = "test_script\\.R$",
                       render = FALSE)
  
  # Check that only non-test file was converted
  expect_true(file.exists(file.path(temp_dir, "script.qmd")))
  expect_false(file.exists(file.path(temp_dir, "test_script.qmd")))
  
  expect_equal(nrow(results), 1)
  
  # Cleanup
  unlink(temp_dir, recursive = TRUE)
})

test_that("rtoqmd_dir handles empty directory", {
  # Create an empty temporary directory
  temp_dir <- tempfile()
  dir.create(temp_dir)
  
  # Try to convert
  results <- rtoqmd_dir(temp_dir, render = FALSE)
  
  # Check empty results
  expect_equal(nrow(results), 0)
  
  # Cleanup
  unlink(temp_dir, recursive = TRUE)
})

test_that("rtoqmd_dir handles non-existent directory", {
  # Try to convert non-existent directory
  expect_error(
    rtoqmd_dir("nonexistent_directory"),
    "Directory does not exist"
  )
})

test_that("rtoqmd_dir applies title_prefix correctly", {
  # Create a temporary directory
  temp_dir <- tempfile()
  dir.create(temp_dir)
  
  # Create test R file
  writeLines(c("x <- 1"), file.path(temp_dir, "analysis.R"))
  
  # Convert with title prefix
  results <- rtoqmd_dir(temp_dir, 
                       title_prefix = "Project: ",
                       render = FALSE)
  
  # Read the generated QMD and check title
  qmd_content <- readLines(file.path(temp_dir, "analysis.qmd"))
  expect_true(any(grepl('title: "Project: analysis"', qmd_content)))
  
  # Cleanup
  unlink(temp_dir, recursive = TRUE)
})

test_that("rtoqmd_dir writes qmd and book files to output_dir and configures output_html_dir", {
  root_dir <- tempfile()
  src_dir <- file.path(root_dir, "src", "package_name")
  sub_dir <- file.path(src_dir, "sub")
  docs_dir <- file.path(root_dir, "docs")
  html_dir <- file.path(docs_dir, "html")
  dir.create(sub_dir, recursive = TRUE)
  on.exit(unlink(root_dir, recursive = TRUE), add = TRUE)

  writeLines("x <- 1", file.path(src_dir, "script1.R"))
  writeLines("y <- 2", file.path(sub_dir, "script2.R"))

  results <- rtoqmd_dir(
    dir_path = src_dir,
    render_html = FALSE,
    output_dir = docs_dir,
    output_html_dir = html_dir
  )

  expect_equal(nrow(results), 2)
  expect_equal(sum(results$status == "success"), 2)

  # QMD and book files are written in output_dir, not in src_dir
  expect_true(file.exists(file.path(docs_dir, "script1.qmd")))
  expect_true(file.exists(file.path(docs_dir, "sub", "script2.qmd")))
  expect_true(file.exists(file.path(docs_dir, "index.qmd")))
  expect_true(file.exists(file.path(docs_dir, "_quarto.yml")))
  expect_true(dir.exists(html_dir))

  expect_false(file.exists(file.path(src_dir, "script1.qmd")))
  expect_false(file.exists(file.path(sub_dir, "script2.qmd")))
  expect_false(file.exists(file.path(src_dir, "index.qmd")))
  expect_false(file.exists(file.path(src_dir, "_quarto.yml")))

  yml_lines <- readLines(file.path(docs_dir, "_quarto.yml"))
  expect_true(any(grepl("^  output-dir: html$", yml_lines)))
  expect_true(any(grepl("^    - script1\\.qmd$", yml_lines)))
  expect_true(any(grepl("^        - sub/script2\\.qmd$", yml_lines)))
})

test_that("rtoqmd_dir defaults book html output to _book inside output_dir when output_html_dir is NULL", {
  root_dir <- tempfile()
  src_dir <- file.path(root_dir, "scripts")
  out_dir <- file.path(root_dir, "book")
  dir.create(src_dir, recursive = TRUE)
  on.exit(unlink(root_dir, recursive = TRUE), add = TRUE)

  writeLines("x <- 1", file.path(src_dir, "script1.R"))

  results <- rtoqmd_dir(
    dir_path = src_dir,
    render_html = FALSE,
    output_dir = out_dir
  )

  expect_equal(nrow(results), 1)
  expect_true(file.exists(file.path(out_dir, "script1.qmd")))
  expect_true(file.exists(file.path(out_dir, "index.qmd")))
  expect_true(file.exists(file.path(out_dir, "_quarto.yml")))
  expect_false(file.exists(file.path(src_dir, "script1.qmd")))

  yml_lines <- readLines(file.path(out_dir, "_quarto.yml"))
  expect_true(any(grepl("^  output-dir: _book$", yml_lines)))
})

test_that("rtoqmd_dir writes qmd files to output_dir when create_book is FALSE", {
  root_dir <- tempfile()
  src_dir <- file.path(root_dir, "scripts")
  sub_dir <- file.path(src_dir, "nested")
  out_dir <- file.path(root_dir, "qmd_out")
  dir.create(sub_dir, recursive = TRUE)
  on.exit(unlink(root_dir, recursive = TRUE), add = TRUE)

  writeLines("x <- 1", file.path(src_dir, "script1.R"))
  writeLines("y <- 2", file.path(sub_dir, "script2.R"))

  results <- rtoqmd_dir(
    dir_path = src_dir,
    render_html = FALSE,
    create_book = FALSE,
    output_dir = out_dir
  )

  expect_equal(nrow(results), 2)
  expect_true(file.exists(file.path(out_dir, "script1.qmd")))
  expect_true(file.exists(file.path(out_dir, "nested", "script2.qmd")))
  expect_false(file.exists(file.path(out_dir, "index.qmd")))
  expect_false(file.exists(file.path(out_dir, "_quarto.yml")))
  expect_false(file.exists(file.path(src_dir, "script1.qmd")))
  expect_false(file.exists(file.path(sub_dir, "script2.qmd")))
})

test_that("rtoqmd_dir writes relative output-dir in _quarto.yml when output_html_dir is outside output_dir", {
  root_dir <- tempfile()
  src_dir <- file.path(root_dir, "src")
  qmd_dir <- file.path(root_dir, "docs", "qmd")
  html_dir <- file.path(root_dir, "docs", "html")
  dir.create(src_dir, recursive = TRUE)
  on.exit(unlink(root_dir, recursive = TRUE), add = TRUE)

  writeLines("x <- 1", file.path(src_dir, "script1.R"))

  rtoqmd_dir(
    dir_path = src_dir,
    render_html = FALSE,
    output_dir = qmd_dir,
    output_html_dir = html_dir
  )

  yml_lines <- readLines(file.path(qmd_dir, "_quarto.yml"))
  expect_true(any(grepl("^  output-dir: \\.\\./html$", yml_lines)))
})
