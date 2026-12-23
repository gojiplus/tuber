#' List Playlist Items
#'
#' Retrieves items from one playlist or retrieves specific playlist items by
#' their playlist-item IDs.
#'
#' @param playlist_id Optional playlist ID.
#' @param playlist_item_ids Optional character vector of playlist-item IDs.
#' Supply exactly one of `playlist_id` or `playlist_item_ids`.
#' @param video_id Optional video ID used to filter items in `playlist_id`.
#' @param part Character vector of playlist-item resource parts.
#' @param max_results With `NULL`, read one page at YouTube's default size.
#'   Maximum total number of items to return. Ignored, with
#' `page_token`, when `playlist_item_ids` is supplied: every item found is returned.
#' @param page_token Optional page token at which to start.
#' @param simplify If `TRUE`, return a data frame; otherwise return the raw API
#' response with all collected items.
#' @param auth Authentication method, `"key"` or `"token"`.
#'
#' @return A data frame when `simplify = TRUE`; otherwise a playlist-items
#' response.
#' @export
#' @references \url{https://developers.google.com/youtube/v3/docs/playlistItems/list}
#' @examples
#' \dontrun{
#' list_playlist_items(
#'   playlist_id = "PLrEnWoR732-CN09YykVof2lxdI3MLOZda",
#'   max_results = 100
#' )
#' }
list_playlist_items <- function(playlist_id = NULL,
                                playlist_item_ids = NULL,
                                video_id = NULL,
                                part = c("contentDetails", "snippet", "status"),
                                max_results = NULL,
                                page_token = NULL,
                                simplify = TRUE,
                                auth = "key") {
  assert_character(part, min.len = 1, any.missing = FALSE, .var.name = "part")
  assert_int(max_results, null.ok = TRUE, lower = 1, tol = 0)
  assert_flag(simplify, .var.name = "simplify")
  assert_choice(auth, c("key", "token"), .var.name = "auth")
  if (!is.null(playlist_id)) {
    assert_string(playlist_id, min.chars = 1, .var.name = "playlist_id")
  }
  if (!is.null(playlist_item_ids)) {
    assert_character(
      playlist_item_ids,
      min.len = 1,
      any.missing = FALSE,
      min.chars = 1,
      .var.name = "playlist_item_ids"
    )
  }
  if (!is.null(video_id)) {
    assert_string(video_id, min.chars = 1, .var.name = "video_id")
  }
  if (!is.null(page_token)) {
    assert_string(page_token, min.chars = 1, .var.name = "page_token")
  }

  if (sum(!is.null(playlist_id), !is.null(playlist_item_ids)) != 1) {
    abort(
      "Supply exactly one of `playlist_id` or `playlist_item_ids`.",
      class = "tuber_invalid_playlist_item_filter"
    )
  }
  if (!is.null(video_id) && is.null(playlist_id)) {
    abort(
      "`video_id` can only be used with `playlist_id`.",
      class = "tuber_invalid_playlist_item_filter"
    )
  }

  query <- list(
    part = paste(part, collapse = ","),
    playlistId = playlist_id,
    videoId = video_id
  )
  collected <- if (is.null(playlist_item_ids)) {
    collect_pages("playlistItems", query, max_results, 50, page_token = page_token, auth = auth)
  } else {
    collect_by_ids("playlistItems", query, playlist_item_ids, auth = auth)
  }

  list_result(collected, simplify, "list_playlist_items", function(item) {
    data.frame(
      playlist_item_id = item$id %||% NA_character_,
      playlist_id = item$snippet$playlistId %||% playlist_id %||% NA_character_,
      video_id = item$contentDetails$videoId %||%
        item$snippet$resourceId$videoId %||% NA_character_,
      title = item$snippet$title %||% NA_character_,
      description = item$snippet$description %||% NA_character_,
      published_at = item$snippet$publishedAt %||% NA_character_,
      channel_id = item$snippet$channelId %||% NA_character_,
      channel_title = item$snippet$channelTitle %||% NA_character_,
      position = item$snippet$position %||% NA_integer_,
      video_owner_channel_id = item$snippet$videoOwnerChannelId %||% NA_character_,
      video_owner_channel_title = item$snippet$videoOwnerChannelTitle %||% NA_character_,
      video_published_at = item$contentDetails$videoPublishedAt %||% NA_character_,
      privacy_status = item$status$privacyStatus %||% NA_character_,
      stringsAsFactors = FALSE
    )
  })
}
