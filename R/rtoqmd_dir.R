#' Convert All R Scripts in a Directory to Quarto Markdown
#'
#' This function recursively searches for all R script files (.R) in a directory
#' and its subdirectories, and converts each one to a Quarto markdown document (.qmd).
#' By default, output files are created in the same directories as the input files,
#' or in \code{output_dir} if specified.
#' 
#' Supports all features of \code{\link{rtoqmd}}, including:
#' \itemize{
#'   \item Metadata detection (Title, Author, Date, Description)
#'   \item RStudio section headers
#'   \item Callouts (note, tip, warning, caution, important)
#'   \item Code blocks and comments
#' }
#' 
#' See \code{\link{rtoqmd}} for details on callout syntax and metadata detection.
#'
#' @param dir_path Path to the directory containing R scripts
#' @param title_prefix Optional prefix to add to all document titles (default: NULL)
#' @param author Author name for all documents (default: "Your name")
#' @param format Output format - always "html" (parameter kept for backward compatibility)
#' @param theme Quarto theme for HTML output (default: NULL uses Quarto's default). See \url{https://quarto.org/docs/output-formats/html-themes.html}
#' @param render_html Logical, whether to render the .qmd files to HTML after creation (default: FALSE)
#' @param output_html_dir Directory path for HTML output files (optional, defaults to same directory as .qmd files, or \code{_book} inside the book directory when \code{create_book = TRUE})
#' @param open_html Logical, whether to open the HTML files in browser after rendering (default: FALSE)
#' @param code_fold Logical, whether to fold code blocks in HTML output (default: FALSE)
#' @param number_sections Logical, whether to number sections automatically (default: TRUE)
#' @param recursive Logical, whether to search subdirectories recursively (default: TRUE)
#' @param pattern Regular expression pattern to filter R files (default: "\\.R$")
#' @param exclude_pattern Optional regular expression pattern to exclude certain files (default: NULL)
#' @param create_book Logical, whether to create a Quarto book structure with _quarto.yml (default: TRUE)
#' @param book_title Title for the Quarto book (default: "R Scripts Documentation")
#' @param output_dir Output directory for generated .qmd files (and book files when \code{create_book = TRUE}). Defaults to NULL, which writes .qmd files in the same directories as the input R scripts.
#' @param language Language for the documentation ("en" or "fr", default: "en")
#' @param use_styler Logical, whether to apply styler code formatting and show differences in tabsets (default: FALSE). Requires the styler package to be installed.
#' @param use_lintr Logical, whether to run lintr code quality checks and display issues in tabsets (default: FALSE). Requires the lintr package to be installed.
#' @param apply_styler Logical, whether to apply styler formatting directly to the source R script files (default: FALSE). If TRUE, all input files will be modified with styled code. Requires use_styler = TRUE to take effect.
#' @returns Invisibly returns a data frame with conversion results (file paths and status)
#' @note Existing .qmd and .html files will be automatically overwritten during generation to ensure fresh output.
#' @importFrom cli cli_alert_success cli_alert_info cli_alert_warning cli_alert_danger cli_h1 cli_h2
#' @importFrom utils capture.output
#' @export
#' @examples
#' \dontrun{
#' # Convert all R scripts in a directory
#' rtoqmd_dir("path/to/scripts")
#' 
#' # Convert and render all scripts
#' rtoqmd_dir("path/to/scripts", render_html = TRUE)
#' 
#' # Create a Quarto book with automatic navigation
#' rtoqmd_dir(
#'   dir_path = "path/to/scripts",
#'   output_html_dir = "path/to/scripts/documentation",
#'   render_html = TRUE,
#'   author = "Your Name",
#'   book_title = "My R Scripts Documentation",
#'   open_html = TRUE
#' )
#' 
#' # Create a Quarto book in French
#' rtoqmd_dir(
#'   dir_path = "path/to/scripts",
#'   output_html_dir = "path/to/scripts/documentation",
#'   render_html = TRUE,
#'   author = "Votre Nom",
#'   book_title = "Documentation des Scripts R",
#'   language = "fr"
#' )
#' 
#' # Convert with custom author and title prefix
#' rtoqmd_dir("path/to/scripts", 
#'            title_prefix = "Analysis: ",
#'            author = "Data Team")
#' 
#' # Exclude certain files (e.g., test files)
#' rtoqmd_dir("path/to/scripts", 
#'            exclude_pattern = "test_.*\\.R$")
#' 
#' # Non-recursive (only current directory)
#' rtoqmd_dir("path/to/scripts", recursive = FALSE)
#' 
#' # Reproducible example with sample scripts
#' example_dir <- system.file("examples", "book_example", package = "quartify")
#' if (example_dir != "") {
#'   rtoqmd_dir(
#'     dir_path = example_dir,
#'     output_html_dir = file.path(example_dir, "documentation"),
#'     render_html = TRUE,
#'     open_html = TRUE
#'   )
#' }
#' }
normalize_dir_path <- function(path, create = FALSE) {
  expanded <- path.expand(path)
  if (create && !dir.exists(expanded)) {
    dir.create(expanded, recursive = TRUE, showWarnings = FALSE)
  }
  normalized <- normalizePath(expanded, winslash = "/", mustWork = FALSE)
  if (nchar(normalized) > 1 && !grepl("^[A-Za-z]:/$", normalized)) {
    normalized <- sub("/+$", "", normalized)
  }
  normalized
}

relative_dir_path <- function(from_dir, to_dir) {
  from_parts <- strsplit(from_dir, "/")[[1]]
  to_parts <- strsplit(to_dir, "/")[[1]]

  common_len <- 0
  max_len <- min(length(from_parts), length(to_parts))
  for (i in seq_len(max_len)) {
    if (from_parts[i] == to_parts[i]) {
      common_len <- i
    } else {
      break
    }
  }

  if (common_len == 0) {
    return(to_dir)
  }
  if (common_len == length(from_parts) && common_len == length(to_parts)) {
    return(".")
  }
  if (common_len == length(from_parts)) {
    return(paste(to_parts[(common_len + 1):length(to_parts)], collapse = "/"))
  }

  ups <- length(from_parts) - common_len
  downs <- if (common_len < length(to_parts)) {
    to_parts[(common_len + 1):length(to_parts)]
  } else {
    character(0)
  }
  paste(c(rep("..", ups), downs), collapse = "/")
}

rtoqmd_dir <- function(dir_path,
                       title_prefix = NULL,
                       author = "Your name",
                       format = "html",
                       theme = NULL,
                       render_html = FALSE,
                       output_html_dir = NULL,
                       open_html = TRUE,
                       code_fold = FALSE,
                       number_sections = TRUE,
                       recursive = TRUE,
                       pattern = "\\.R$",
                       exclude_pattern = NULL,
                       create_book = TRUE,
                       book_title = "R Scripts Documentation",
                       output_dir = NULL,
                       language = "en",
                       use_styler = FALSE,
                       use_lintr = FALSE,
                       apply_styler = FALSE) {
  
  # Check if directory exists
  if (!dir.exists(dir_path)) {
    cli::cli_alert_danger("Directory does not exist: {.file {dir_path}}")
    stop("Directory does not exist: ", dir_path, call. = FALSE)
  }
  
  # Get absolute path
  dir_path <- normalize_dir_path(dir_path)
  
  # Auto-enable book creation if output_html_dir is specified and render_html is TRUE
  if (is.null(create_book)) {
    create_book <- !is.null(output_html_dir) && render_html
  }
  
  cli::cli_h1("Converting R Scripts to Quarto Markdown")
  cli::cli_alert_info("Searching directory: {.file {dir_path}}")
  cli::cli_alert_info("Recursive: {recursive}")
  
  # Find all R files
  r_files <- list.files(
    path = dir_path,
    pattern = pattern,
    recursive = recursive,
    full.names = TRUE,
    ignore.case = TRUE
  )
  
  # Apply exclusion pattern if provided
  if (!is.null(exclude_pattern)) {
    excluded <- grepl(exclude_pattern, r_files, ignore.case = TRUE)
    if (any(excluded)) {
      cli::cli_alert_info("Excluding {sum(excluded)} file{?s} matching pattern: {exclude_pattern}")
      r_files <- r_files[!excluded]
    }
  }
  
  # Check if any files found
  if (length(r_files) == 0) {
    cli::cli_alert_warning("No R script files found in directory")
    return(invisible(data.frame(
      file = character(),
      status = character(),
      output = character(),
      stringsAsFactors = FALSE
    )))
  }
  
  cli::cli_alert_success("Found {length(r_files)} R script{?s} to convert")
  cli::cli_h2("Converting files...")
  
  # Determine output directory for .qmd files (defaults to dir_path)
  has_output_dir <- !is.null(output_dir) && length(output_dir) > 0 && nzchar(output_dir)
  qmd_output_dir <- if (has_output_dir) {
    resolved_output_dir <- normalize_dir_path(output_dir, create = TRUE)
    if (!dir.exists(resolved_output_dir)) {
      cli::cli_alert_danger("Failed to create output directory: {.file {output_dir}}")
      return(invisible(data.frame(
        file = character(),
        status = character(),
        output = character(),
        stringsAsFactors = FALSE
      )))
    }
    resolved_output_dir
  } else {
    dir_path
  }

  # Create HTML output directory if specified and doesn't exist
  has_output_html_dir <- !is.null(output_html_dir) && length(output_html_dir) > 0 && nzchar(output_html_dir)
  if (has_output_html_dir) {
    output_html_dir <- normalize_dir_path(output_html_dir, create = TRUE)
    if (!dir.exists(output_html_dir)) {
      cli::cli_alert_danger("Failed to create HTML output directory: {.file {output_html_dir}}")
      return(invisible(data.frame(
        file = character(),
        status = character(),
        output = character(),
        stringsAsFactors = FALSE
      )))
    }
  } else {
    output_html_dir <- NULL
  }

  # Clean up existing book files to prevent conflicts
  # If creating a book: clean to start fresh
  # If NOT creating a book: clean to prevent Quarto from detecting book structure during individual renders
  quarto_yml <- file.path(qmd_output_dir, "_quarto.yml")
  quarto_yml_backup <- NULL
  
  if (create_book) {
    # Remove old book files completely
    index_qmd <- file.path(qmd_output_dir, "index.qmd")
    
    for (file_to_clean in c(index_qmd, quarto_yml)) {
      if (file.exists(file_to_clean)) {
        unlink(file_to_clean)
        cli::cli_alert_info("Cleaned existing book file: {.file {basename(file_to_clean)}}")
      }
    }
  } else {
    # If not creating a book but _quarto.yml exists, backup and remove it temporarily
    # to prevent Quarto from treating individual file renders as book chapters
    if (file.exists(quarto_yml)) {
      quarto_yml_backup <- file.path(qmd_output_dir, "_quarto.yml.backup")
      file.copy(quarto_yml, quarto_yml_backup, overwrite = TRUE)
      unlink(quarto_yml)
      cli::cli_alert_info("Temporarily moved existing _quarto.yml to prevent book detection")
    }
  }
  
  # Initialize results tracking
  results <- data.frame(
    file = character(length(r_files)),
    status = character(length(r_files)),
    output = character(length(r_files)),
    stringsAsFactors = FALSE
  )
  
  dir_prefix <- if (endsWith(dir_path, "/")) dir_path else paste0(dir_path, "/")

  # Convert each file
  for (i in seq_along(r_files)) {
    r_file <- r_files[i]
    r_file_norm <- normalizePath(r_file, winslash = "/")
    rel_r_file <- if (startsWith(r_file_norm, dir_prefix)) {
      substring(r_file_norm, nchar(dir_prefix) + 1)
    } else {
      basename(r_file_norm)
    }
    
    # Generate output filename inside qmd_output_dir preserving subdirectory structure
    rel_qmd_file <- sub("\\.R$", ".qmd", rel_r_file, ignore.case = TRUE)
    qmd_file <- file.path(qmd_output_dir, rel_qmd_file)
    qmd_parent_dir <- dirname(qmd_file)
    if (!dir.exists(qmd_parent_dir)) {
      dir.create(qmd_parent_dir, recursive = TRUE, showWarnings = FALSE)
    }
    
    # Extract title from filename if no prefix
    base_title <- tools::file_path_sans_ext(basename(r_file))
    title <- if (!is.null(title_prefix)) {
      paste0(title_prefix, base_title)
    } else {
      base_title
    }
    
    # Store file info
    results$file[i] <- r_file
    results$output[i] <- qmd_file
    
    # Delete existing .qmd file to ensure fresh generation
    if (file.exists(qmd_file)) {
      file.remove(qmd_file)
    }
    
    # Calculate HTML output path if directory specified
    html_file <- if (!is.null(output_html_dir)) {
      html_filename <- sub("\\.qmd$", ".html", basename(qmd_file))
      html_path <- file.path(output_html_dir, html_filename)
      # Delete existing .html file to ensure fresh generation
      if (file.exists(html_path)) {
        file.remove(html_path)
      }
      html_path
    } else {
      NULL
    }
    
    # Convert the file
    # Skip rendering individual files if creating a book (book will render all files)
    render_individual <- render_html && !create_book
    
    tryCatch({
      rtoqmd(
        input_file = r_file,
        output_file = qmd_file,
        title = title,
        author = author,
        format = format,
        theme = theme,
        render_html = render_individual,
        output_html_file = html_file,
        open_html = FALSE,  # Never open individual files when creating a book
        code_fold = code_fold,
        number_sections = number_sections,
        use_styler = use_styler,
        use_lintr = use_lintr,
        apply_styler = apply_styler
      )
      
      results$status[i] <- "success"
      
    }, error = function(e) {
      cli::cli_alert_danger("Failed to convert: {.file {basename(r_file)}}")
      cli::cli_alert_info("Error: {e$message}")
      results$status[i] <- paste0("error: ", e$message)
    })
  }
  
  # Restore backed up _quarto.yml if we didn't create a book
  if (!create_book && !is.null(quarto_yml_backup) && file.exists(quarto_yml_backup)) {
    file.copy(quarto_yml_backup, quarto_yml, overwrite = TRUE)
    unlink(quarto_yml_backup)
    cli::cli_alert_info("Restored original _quarto.yml")
  }
  
  # Summary
  cli::cli_h2("Conversion Summary")
  n_success <- sum(results$status == "success")
  n_failed <- length(r_files) - n_success
  
  cli::cli_alert_success("Successfully converted: {n_success} file{?s}")
  if (n_failed > 0) {
    cli::cli_alert_danger("Failed: {n_failed} file{?s}")
  }
  
  # Create Quarto book if requested
  if (create_book && n_success > 0) {
    cli::cli_h2("Creating Quarto Book")
    
    # Determine book output directory
    book_output_dir <- if (!is.null(output_html_dir)) {
      output_html_dir
    } else {
      file.path(qmd_output_dir, "_book")
    }
    
    # Create book output directory if needed and normalize
    book_output_dir <- normalize_dir_path(book_output_dir, create = TRUE)
    
    # Clean up existing HTML files in output directory
    index_html_output <- file.path(book_output_dir, "index.html")
    index_html_root <- file.path(qmd_output_dir, "index.html")
    
    for (html_file_to_clean in c(index_html_output, index_html_root)) {
      if (file.exists(html_file_to_clean)) {
        unlink(html_file_to_clean)
        cli::cli_alert_info("Cleaned existing HTML: {.file {basename(html_file_to_clean)}}")
      }
    }
    
    # Get successfully converted qmd files relative to qmd_output_dir
    successful_qmd <- results$output[results$status == "success"]
    qmd_prefix <- if (endsWith(qmd_output_dir, "/")) qmd_output_dir else paste0(qmd_output_dir, "/")
    
    # Build chapter structure respecting directory hierarchy
    chapters <- list()
    for (qmd_file in successful_qmd) {
      qmd_file_norm <- gsub("\\\\", "/", qmd_file)
      rel_path <- if (startsWith(qmd_file_norm, qmd_prefix)) {
        substring(qmd_file_norm, nchar(qmd_prefix) + 1)
      } else {
        basename(qmd_file_norm)
      }
      
      # Extract directory structure
      path_parts <- strsplit(rel_path, "/")[[1]]
      
      if (length(path_parts) == 1) {
        # Root level file
        chapters[[length(chapters) + 1]] <- rel_path
      } else {
        # Nested file - create section structure
        dir_name <- path_parts[1]
        
        # Find or create section for this directory
        section_idx <- NULL
        for (i in seq_along(chapters)) {
          if (is.list(chapters[[i]]) && !is.null(names(chapters[[i]])) && 
              names(chapters[[i]])[1] == "part") {
            if (chapters[[i]]$part == dir_name) {
              section_idx <- i
              break
            }
          }
        }
        
        if (is.null(section_idx)) {
          # Create new section
          chapters[[length(chapters) + 1]] <- list(
            part = dir_name,
            chapters = list(rel_path)
          )
        } else {
          # Add to existing section
          chapters[[section_idx]]$chapters[[length(chapters[[section_idx]]$chapters) + 1]] <- rel_path
        }
      }
    }
    
    # Create index.qmd (required for Quarto books)
    index_path <- file.path(qmd_output_dir, "index.qmd")
    
    # Build index content based on language
    if (language == "fr") {
      index_content <- paste0(
        "# Bienvenue\n\n",
        "Cette documentation a \u00e9t\u00e9 g\u00e9n\u00e9r\u00e9e automatiquement \u00e0 partir de scripts R.\n\n",
        "## Navigation\n\n",
        "Utilisez la barre lat\u00e9rale pour naviguer entre les diff\u00e9rents chapitres.\n\n",
        "## Contenu\n\n",
        "Cette documentation contient ", length(successful_qmd), " script(s) R converti(s) en Quarto.\n"
      )
    } else {
      index_content <- paste0(
        "# Welcome\n\n",
        "This documentation was automatically generated from R scripts.\n\n",
        "## Navigation\n\n",
        "Use the sidebar to navigate through the different chapters.\n\n",
        "## Contents\n\n",
        "This documentation contains ", length(successful_qmd), " R script(s) converted to Quarto.\n"
      )
    }
    
    writeLines(index_content, index_path)
    cli::cli_alert_success("Created: {.file {index_path}}")
    
    # Create _quarto.yml
    # Calculate relative path from qmd_output_dir to book_output_dir
    output_dir_for_yml <- relative_dir_path(qmd_output_dir, book_output_dir)
    
    # Build _quarto.yml content manually to avoid yaml package boolean formatting issues
    quarto_yml_path <- file.path(qmd_output_dir, "_quarto.yml")
    
    # Convert booleans to proper YAML literals
    code_fold_yaml <- if (code_fold) "true" else "false"
    number_sections_yaml <- if (number_sections) "true" else "false"
    
    # Build chapters YAML - start with index.qmd
    chapters_yaml <- "    - index.qmd\n"
    for (chapter in chapters) {
      if (is.character(chapter)) {
        chapters_yaml <- paste0(chapters_yaml, "    - ", chapter, "\n")
      } else if (is.list(chapter) && !is.null(chapter$part)) {
        chapters_yaml <- paste0(chapters_yaml, "    - part: \"", chapter$part, "\"\n")
        chapters_yaml <- paste0(chapters_yaml, "      chapters:\n")
        for (subchapter in chapter$chapters) {
          chapters_yaml <- paste0(chapters_yaml, "        - ", subchapter, "\n")
        }
      }
    }
    
    # Build complete YAML
    toc_title <- if (language == "fr") "Sommaire" else "Table of contents"
    
    yaml_content <- paste0(
      "project:\n",
      "  type: book\n",
      "  output-dir: ", output_dir_for_yml, "\n",
      "\n",
      "book:\n",
      "  title: \"", book_title, "\"\n",
      "  author: \"", author, "\"\n",
      "  chapters:\n",
      chapters_yaml,
      "\n",
      "format:\n",
      "  html:\n",
      "    theme: ", if (!is.null(theme)) theme else "cosmo", "\n",
      "    toc-title: \"", toc_title, "\"\n",
      "    code-fold: ", code_fold_yaml, "\n",
      "    number-sections: ", number_sections_yaml, "\n"
    )
    
    writeLines(yaml_content, quarto_yml_path)
    cli::cli_alert_success("Created: {.file {quarto_yml_path}}")
    
    # Render book if requested
    if (render_html) {
      cli::cli_alert_info("Rendering Quarto book...")
      tryCatch({
        old_wd <- getwd()
        on.exit(setwd(old_wd), add = TRUE)
        setwd(qmd_output_dir)
        
        # Capture output but filter out WARNING lines
        output <- capture.output({
          result <- quarto::quarto_render(quiet = FALSE, as_job = FALSE)
        }, type = "output")
        
        # Print all lines except those starting with [WARNING]
        for (line in output) {
          if (!grepl("^\\[WARNING\\]", line)) {
            message(line)
          }
        }
        
        cli::cli_alert_success("Book rendered to: {.file {book_output_dir}}")
        
        # Open index.html if requested
        if (open_html) {
          index_html <- file.path(book_output_dir, "index.html")
          if (file.exists(index_html)) {
            utils::browseURL(index_html)
          }
        }
      }, error = function(e) {
        cli::cli_alert_danger("Failed to render book: {e$message}")
      })
    }
  }
  
  invisible(results)
}
