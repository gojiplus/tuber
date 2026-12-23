#' List Live Chat Messages
#'
#' Retrieves live chat messages for a specific live chat.
#' Note that live chat messages can only be retrieved for active live broadcasts.
#'
#' YouTube says how long to wait before asking for more messages, and this
#' function waits that long between pages. A large `max_results` on a busy chat
#' can therefore take a while. To keep polling, call it with `simplify = FALSE`,
#' wait `pollingIntervalMillis`, and pass `nextPageToken` as `page_token`.
#'
#' @param live_chat_id Character. The id of the live chat.
#' @param part Character. Parts to retrieve. Valid values are "snippet", "authorDetails". Default is
#' "snippet,authorDetails".
#' @param language Optional language code for localized text.
#' @param max_results With `NULL`, read one page at YouTube's default size.
#'   Maximum total number of messages to return. YouTube
#' serves live chat in pages of at least 200 messages, so when fewer than 200
#' are still wanted the surplus on the last page is dropped and the returned
#' `nextPageToken` continues after that page, not after the last message.
#' @param page_token Character. Specific page token to retrieve. Optional.
#' @param profile_image_size Integer. Size of the profile image to return. Optional.
#' @param simplify Logical. Whether to return a simplified data.frame. Default is TRUE.
#'
#' @return A data.frame or list of live chat messages.
#' @export
#'
#' @references \url{https://developers.google.com/youtube/v3/live/docs/liveChatMessages/list}
#'
#' @examples
#' \dontrun{
#' # Set API token via yt_oauth() first
#'
#' messages <- list_live_chat_messages(live_chat_id = "Cg0KC...")
#' }
list_live_chat_messages <- function(live_chat_id,
                                    part = "snippet,authorDetails",
                                    language = NULL,
                                    max_results = NULL,
                                    page_token = NULL,
                                    profile_image_size = NULL,
                                    simplify = TRUE) {
  # Validation
  assert_character(live_chat_id, len = 1, min.chars = 1, .var.name = "live_chat_id")
  assert_character(part, min.len = 1, min.chars = 1, .var.name = "part")
  assert_int(max_results, null.ok = TRUE, lower = 1, tol = 0)
  assert_flag(simplify, .var.name = "simplify")

  query <- list(
    liveChatId = live_chat_id,
    part = paste(part, collapse = ",")
  )

  if (!is.null(language)) {
    assert_string(language, min.chars = 1, .var.name = "language")
    query$hl <- language
  }
  if (!is.null(profile_image_size)) {
    assert_int(
      profile_image_size,
      tol = 0,
      lower = 16,
      upper = 720,
      .var.name = "profile_image_size"
    )
    query$profileImageSize <- profile_image_size
  }

  collected <- collect_pages(
    "liveChat/messages",
    query,
    max_results,
    page_size = 2000,
    min_page_size = 200,
    page_token = page_token,
    auth = "token"
  )

  list_result(collected, simplify, "list_live_chat_messages", function(x) {
    data.frame(
      message_id = x$id %||% NA_character_,
      type = x$snippet$type %||% NA_character_,
      live_chat_id = x$snippet$liveChatId %||% NA_character_,
      author_channel_id = x$authorDetails$channelId %||%
        x$snippet$authorChannelId %||% NA_character_,
      published_at = x$snippet$publishedAt %||% NA_character_,
      has_display_content = x$snippet$hasDisplayContent %||% NA,
      display_message = x$snippet$displayMessage %||% NA_character_,
      message_text = x$snippet$textMessageDetails$messageText %||% NA_character_,
      author_channel_url = x$authorDetails$channelUrl %||% NA_character_,
      author_name = x$authorDetails$displayName %||% NA_character_,
      author_profile_image_url = x$authorDetails$profileImageUrl %||% NA_character_,
      author_is_verified = x$authorDetails$isVerified %||% NA,
      author_is_chat_owner = x$authorDetails$isChatOwner %||% NA,
      author_is_chat_sponsor = x$authorDetails$isChatSponsor %||% NA,
      author_is_chat_moderator = x$authorDetails$isChatModerator %||% NA,
      stringsAsFactors = FALSE
    )
  })
}
