#' List Comment Threads
#'
#' Retrieves comment threads using one explicit YouTube filter.
#'
#' @param video_id Optional video ID.
#' @param channel_id Optional channel ID.
#' @param thread_ids Optional character vector of comment-thread IDs.
#' @param all_threads_for_channel_id Optional channel ID for all threads
#' related to that channel.
#' @param part Character vector of comment-thread resource parts.
#' @param text_format Comment text format, `"html"` or `"plainText"`.
#' @param max_results Maximum total number of threads to return. Ignored, with
#' `page_token`, when `thread_ids` is supplied: every thread found is returned.
#' @param page_token Optional page token at which to start.
#' @param simplify If `TRUE`, return one row per top-level comment; otherwise
#' return the raw API response with all collected items.
#' @param auth Authentication method, `"key"` or `"token"`.
#'
#' @return A data frame when `simplify = TRUE`; otherwise a comment-threads
#' response.
#' @export
#' @references \url{https://developers.google.com/youtube/v3/docs/commentThreads/list}
#' @examples
#' \dontrun{
#' list_comment_threads(video_id = "N708P-A45D0", max_results = 200)
#' }
list_comment_threads <- function(video_id = NULL,
                                 channel_id = NULL,
                                 thread_ids = NULL,
                                 all_threads_for_channel_id = NULL,
                                 part = c("id", "snippet"),
                                 text_format = "html",
                                 max_results = 100,
                                 page_token = NULL,
                                 simplify = TRUE,
                                 auth = "key") {
  scalar_filters <- list(
    video_id = video_id,
    channel_id = channel_id,
    all_threads_for_channel_id = all_threads_for_channel_id
  )
  for (filter_name in names(scalar_filters)) {
    value <- scalar_filters[[filter_name]]
    if (!is.null(value)) {
      assert_string(value, min.chars = 1, .var.name = filter_name)
    }
  }
  if (!is.null(thread_ids)) {
    assert_character(
      thread_ids,
      min.len = 1,
      any.missing = FALSE,
      min.chars = 1,
      .var.name = "thread_ids"
    )
  }
  assert_character(part, min.len = 1, any.missing = FALSE, .var.name = "part")
  assert_choice(text_format, c("html", "plainText"), .var.name = "text_format")
  assert_integerish(max_results, len = 1, lower = 1, .var.name = "max_results")
  assert_flag(simplify, .var.name = "simplify")
  assert_choice(auth, c("key", "token"), .var.name = "auth")
  if (!is.null(page_token)) {
    assert_string(page_token, min.chars = 1, .var.name = "page_token")
  }

  filter_count <- sum(
    !is.null(video_id),
    !is.null(channel_id),
    !is.null(thread_ids),
    !is.null(all_threads_for_channel_id)
  )
  if (filter_count != 1) {
    abort(
      paste0(
        "Supply exactly one of `video_id`, `channel_id`, `thread_ids`, or ",
        "`all_threads_for_channel_id`."
      ),
      class = "tuber_invalid_comment_thread_filter"
    )
  }

  query <- list(
    part = paste(part, collapse = ","),
    textFormat = text_format,
    videoId = video_id,
    channelId = channel_id,
    allThreadsRelatedToChannelId = all_threads_for_channel_id
  )
  collected <- if (is.null(thread_ids)) {
    collect_pages("commentThreads", query, max_results, 100, page_token = page_token, auth = auth)
  } else {
    collect_by_ids("commentThreads", query, thread_ids, auth = auth)
  }

  result <- list_result(collected, simplify, "list_comment_threads", function(item) {
    top_level <- item$snippet$topLevelComment %||% list()
    row <- build_comment_row(
      top_level$snippet %||% list(),
      top_level$id %||% NA_character_
    )
    row$thread_id <- item$id %||% NA_character_
    row$total_reply_count <- as.numeric(item$snippet$totalReplyCount %||% 0)
    row$is_public <- item$snippet$isPublic %||% NA
    row$can_reply <- item$snippet$canReply %||% NA
    row
  })
  if (simplify) result[order(result$published_at), , drop = FALSE] else result
}
