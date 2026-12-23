#' Shared request and result code for list endpoints
#'
#' A list function validates its arguments, then calls `collect_pages()` for a
#' filter or `collect_by_ids()` for an ID lookup, and hands the outcome to
#' `list_result()` with a function that turns one API item into one row.
#'
#' @name collect
#' @keywords internal
#' @noRd
NULL

#' Collect items across pages
#'
#' @param path Endpoint path.
#' @param query Query parameters other than the page size and page token.
#' @param max_results Maximum total number of items to collect.
#' @param page_size Largest page the endpoint allows.
#' @param min_page_size Smallest page the endpoint allows. The last page can
#'   then overshoot and is trimmed.
#' @param page_token Page at which to start, or `NULL`.
#' @param max_pages Maximum number of requests.
#' @param auth `"key"` or `"token"`.
#' @return A list with `response` (the first response, holding all collected
#'   items and the token after the last page read), `api_calls` and `has_more`.
#' @keywords internal
#' @noRd
collect_pages <- function(path, query, max_results, page_size, min_page_size = 1,
                          page_token = NULL, max_pages = Inf, auth = "key") {
  fetch_page <- function(token, remaining) {
    query$pageToken <- token
    if (!is.null(max_results)) query$maxResults <- max(min_page_size, min(remaining, page_size))
    tuber_GET(path, query = query, auth = auth)
  }
  response <- fetch_page(page_token, max_results)
  if (is.null(max_results) && is.infinite(max_pages)) {
    return(list(response = response, api_calls = 1, has_more = !is.null(response$nextPageToken)))
  }
  pages <- paginate_api_request(
    response,
    fetch_page,
    max_results = max_results %||% Inf,
    max_pages = max_pages,
    initial_page_token = page_token
  )
  response$items <- pages$items %||% list()
  response$nextPageToken <- pages$final_page_token
  response$pollingIntervalMillis <- pages$polling_interval
  list(response = response, api_calls = pages$page_count, has_more = pages$has_more)
}

#' Look resources up by ID
#'
#' YouTube accepts at most 50 IDs per request, and ignores page sizes and page
#' tokens on an ID lookup.
#'
#' @inheritParams collect_pages
#' @param ids Character vector of IDs, of any length.
#' @param batch_size Number of IDs per request.
#' @return As for `collect_pages()`.
#' @keywords internal
#' @noRd
collect_by_ids <- function(path, query, ids, auth = "key", batch_size = 50) {
  ids <- unique(ids)
  batches <- unname(split(ids, ceiling(seq_along(ids) / batch_size)))
  responses <- lapply(batches, function(batch) {
    query$id <- paste(batch, collapse = ",")
    tuber_GET(path, query = query, auth = auth)
  })
  response <- responses[[1]]
  response$items <- do.call(c, lapply(responses, function(x) x$items)) %||% list()
  response$nextPageToken <- NULL
  response$pageInfo <- list(
    totalResults = length(response$items),
    resultsPerPage = length(response$items)
  )
  list(response = response, api_calls = length(batches), has_more = FALSE)
}

#' Turn collected items into what a list function returns
#'
#' @param collected What `collect_pages()` or `collect_by_ids()` returned.
#' @param simplify If `TRUE`, return a data frame; otherwise the API response.
#' @param function_name Name recorded in the result's metadata.
#' @param row_builder Function of one item that returns a one-row data frame,
#'   and a row of missing values for an empty item.
#' @return A `tuber_result`.
#' @keywords internal
#' @noRd
list_result <- function(collected, simplify, function_name, row_builder) {
  items <- collected$response$items
  add_tuber_attributes(
    if (simplify) items_to_frame(items, row_builder) else collected$response,
    api_calls_made = collected$api_calls,
    function_name = function_name,
    results_found = length(items),
    response_format = if (simplify) "data.frame" else "list"
  )
}

#' Explain a refusal, and let every other error through
#'
#' @param expr Code that makes the request.
#' @param message What the user should check.
#' @param class Class for the new error, whose parent is YouTube's.
#' @return The value of `expr`.
#' @keywords internal
#' @noRd
explain_refusal <- function(expr, message, class) {
  tryCatch(expr, error = function(e) {
    if (is_refused(e)) {
      abort(message, parent = e, class = class)
    }
    stop(e)
  })
}
