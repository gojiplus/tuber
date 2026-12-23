#' List Super Chat Events
#'
#' Retrieves Super Chat events for a channel associated with the authenticated user.
#' This endpoint requires OAuth 2.0 authentication and the channel must be approved for Super Chat.
#'
#' @param part Parts to retrieve. Valid values are "snippet". Default is "snippet".
#' @param language Optional language code for localized text.
#' @param max_results With `NULL`, read one page at YouTube's default size.
#'   Maximum total number of events to return.
#' @param page_token Specific page token to retrieve. Optional.
#' @param simplify Whether to return a simplified data.frame. Default is TRUE.
#'
#' @return A data.frame or list of Super Chat events.
#' @export
#'
#' @references \url{https://developers.google.com/youtube/v3/live/docs/superChatEvents/list}
#'
#' @examples
#' \dontrun{
#' # Set API token via yt_oauth() first
#'
#' super_chats <- list_super_chat_events()
#' }
list_super_chat_events <- function(part = "snippet",
                                   language = NULL,
                                   max_results = NULL,
                                   page_token = NULL,
                                   simplify = TRUE) {
  # Validation
  assert_character(part, min.len = 1, min.chars = 1, .var.name = "part")
  assert_int(max_results, null.ok = TRUE, lower = 1, tol = 0)
  assert_flag(simplify, .var.name = "simplify")

  query <- list(part = paste(part, collapse = ","))

  if (!is.null(language)) {
    assert_string(language, min.chars = 1, .var.name = "language")
    query$hl <- language
  }

  collected <- explain_refusal(
    collect_pages(
      "superChatEvents", query, max_results, 50, page_token = page_token, auth = "token"
    ),
    message = paste(
      "Forbidden: Ensure the authenticated channel has Super Chat",
      "enabled and you are using OAuth2."
    ),
    class = "tuber_super_chat_forbidden"
  )

  list_result(collected, simplify, "list_super_chat_events", function(x) {
    data.frame(
      event_id = x$id %||% NA_character_,
      channel_id = x$snippet$channelId %||% NA_character_,
      supporter_channel_id = x$snippet$supporterDetails$channelId %||% NA_character_,
      supporter_channel_url = x$snippet$supporterDetails$channelUrl %||% NA_character_,
      supporter_name = x$snippet$supporterDetails$displayName %||% NA_character_,
      comment_text = x$snippet$commentText %||% NA_character_,
      created_at = x$snippet$createdAt %||% NA_character_,
      amount_micros = as.numeric(x$snippet$amountMicros %||% NA),
      currency = x$snippet$currency %||% NA_character_,
      display_string = x$snippet$displayString %||% NA_character_,
      message_type = x$snippet$messageType %||% NA_character_,
      stringsAsFactors = FALSE
    )
  })
}
