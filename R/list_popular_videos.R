#' List Most-Popular Videos
#'
#' Retrieves the `mostPopular` videos chart. Since July 21, 2025, YouTube fills it
#' from its Trending Music, Movies and Gaming charts, not from all videos, so
#' results are not comparable with earlier ones. See the
#' [revision history](https://developers.google.com/youtube/v3/revision_history).
#'
#' @param region_code Optional ISO 3166-1 alpha-2 content-region code.
#' @param category_id Optional video-category ID.
#' @param max_results With `NULL`, read one page at YouTube's default size.
#'   Maximum total number of videos to return.
#' @param part Character vector of video resource parts.
#' @param language Optional language code for localized text.
#' @param page_token Optional page token at which to start.
#' @param simplify If `TRUE`, return a data frame; otherwise return the raw API
#' response with all collected items.
#' @param auth Authentication method, `"key"` or `"token"`.
#'
#' @return A data frame when `simplify = TRUE`; otherwise a videos-list
#' response.
#' @export
#' @references \url{https://developers.google.com/youtube/v3/docs/videos/list}
#' @examples
#' \dontrun{
#' list_popular_videos(region_code = "US", max_results = 10)
#' }
list_popular_videos <- function(region_code = NULL,
                                category_id = NULL,
                                max_results = NULL,
                                part = c("snippet", "statistics"),
                                language = NULL,
                                page_token = NULL,
                                simplify = TRUE,
                                auth = "key") {
  assert_int(max_results, null.ok = TRUE, lower = 1, tol = 0)
  assert_character(part, min.len = 1, any.missing = FALSE, .var.name = "part")
  assert_flag(simplify, .var.name = "simplify")
  assert_choice(auth, c("key", "token"), .var.name = "auth")
  if (!is.null(region_code)) {
    assert_string(region_code, pattern = "^[A-Z]{2}$", .var.name = "region_code")
  }
  if (!is.null(category_id)) {
    assert_string(category_id, min.chars = 1, .var.name = "category_id")
  }
  if (!is.null(language)) {
    assert_string(language, min.chars = 1, .var.name = "language")
  }
  if (!is.null(page_token)) {
    assert_string(page_token, min.chars = 1, .var.name = "page_token")
  }

  query <- list(
    chart = "mostPopular",
    part = paste(part, collapse = ","),
    hl = language,
    regionCode = region_code,
    videoCategoryId = category_id
  )
  collected <- collect_pages(
    "videos", query, max_results, 50, page_token = page_token, auth = auth
  )

  list_result(collected, simplify, "list_popular_videos", function(item) {
    data.frame(
      video_id = item$id %||% NA_character_,
      title = item$snippet$title %||% NA_character_,
      description = item$snippet$description %||% NA_character_,
      localized_title = item$snippet$localized$title %||% NA_character_,
      localized_description = item$snippet$localized$description %||% NA_character_,
      channel_id = item$snippet$channelId %||% NA_character_,
      channel_title = item$snippet$channelTitle %||% NA_character_,
      published_at = item$snippet$publishedAt %||% NA_character_,
      category_id = item$snippet$categoryId %||% NA_character_,
      live_broadcast_content = item$snippet$liveBroadcastContent %||% NA_character_,
      view_count = as.numeric(item$statistics$viewCount %||% NA),
      like_count = as.numeric(item$statistics$likeCount %||% NA),
      comment_count = as.numeric(item$statistics$commentCount %||% NA),
      etag = item$etag %||% NA_character_,
      stringsAsFactors = FALSE
    )
  })
}
