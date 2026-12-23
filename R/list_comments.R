#' List Comments or Replies
#'
#' Retrieves specific comments by ID or replies to one parent comment.
#'
#' @param comment_ids Optional character vector of comment IDs.
#' @param parent_id Optional parent-comment ID. Supply exactly one of
#' `comment_ids` or `parent_id`.
#' @param part Character vector of comment resource parts.
#' @param max_results With `NULL`, read one page at YouTube's default size.
#'   Maximum total number of replies to return. Ignored when
#' `comment_ids` is supplied.
#' @param text_format Comment text format, `"html"` or `"plainText"`.
#' @param page_token Optional page token at which to start.
#' @param simplify If `TRUE`, return a data frame; otherwise return the raw API
#' response with all collected items.
#' @param auth Authentication method, `"key"` or `"token"`.
#'
#' @return A data frame when `simplify = TRUE`; otherwise a comments-list
#' response.
#' @export
#' @references \url{https://developers.google.com/youtube/v3/docs/comments/list}
#' @examples
#' \dontrun{
#' list_comments(comment_ids = "COMMENT_ID")
#' list_comments(parent_id = "PARENT_COMMENT_ID", max_results = 200)
#' }
list_comments <- function(comment_ids = NULL,
                          parent_id = NULL,
                          part = c("id", "snippet"),
                          max_results = NULL,
                          text_format = "html",
                          page_token = NULL,
                          simplify = TRUE,
                          auth = "key") {
  if (!is.null(comment_ids)) {
    assert_character(
      comment_ids,
      min.len = 1,
      any.missing = FALSE,
      min.chars = 1,
      .var.name = "comment_ids"
    )
  }
  if (!is.null(parent_id)) {
    assert_string(parent_id, min.chars = 1, .var.name = "parent_id")
  }
  assert_character(part, min.len = 1, any.missing = FALSE, .var.name = "part")
  assert_int(max_results, null.ok = TRUE, lower = 1, tol = 0)
  assert_choice(text_format, c("html", "plainText"), .var.name = "text_format")
  assert_flag(simplify, .var.name = "simplify")
  assert_choice(auth, c("key", "token"), .var.name = "auth")
  if (!is.null(page_token)) {
    assert_string(page_token, min.chars = 1, .var.name = "page_token")
  }

  if (sum(!is.null(comment_ids), !is.null(parent_id)) != 1) {
    abort(
      "Supply exactly one of `comment_ids` or `parent_id`.",
      class = "tuber_invalid_comment_filter"
    )
  }

  query <- list(
    part = paste(part, collapse = ","),
    textFormat = text_format,
    parentId = parent_id
  )
  collected <- if (is.null(comment_ids)) {
    collect_pages("comments", query, max_results, 100, page_token = page_token, auth = auth)
  } else {
    collect_by_ids("comments", query, comment_ids, auth = auth)
  }

  list_result(collected, simplify, "list_comments", function(item) {
    build_comment_row(
      item$snippet %||% list(),
      item$id %||% NA_character_,
      parent_id = item$snippet$parentId %||% parent_id %||% NA_character_
    )
  })
}
