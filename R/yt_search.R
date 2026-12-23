#' Search YouTube
#'
#' Search videos, channels and playlists in YouTube's relevance order.
#'
#' @param term Character. Search term; required; no default
#' For using Boolean operators, see the API documentation.
#' Here's some of the relevant information:
#' "Your request can also use the Boolean NOT (-) and OR (|) operators to
#' exclude videos or to
#' find videos that are associated with one of several search terms. For
#' example, to search
#' for videos matching either "boating" or "sailing", set the q parameter
#' value to boating|sailing.
#' Similarly, to search for videos matching either "boating" or "sailing"
#' but not "fishing",
#' set the q parameter value to boating|sailing -fishing"
#' @param max_results With `NULL`, use YouTube's default page size.
#'   Maximum number of items that should be returned in total.
#' Integer. Optional. Can be between 1 and 500. Omit both limits for a single page. If
#' \code{get_all = TRUE}, multiple API calls are made until this many
#' results are collected (subject to YouTube limits). Requesting a large number
#' of results will consume more API quota. Search results are
#' constrained to a maximum of 500 videos if type is video and we have a
#' value of \code{channel_id}.
#' @param channel_id Character. Only return search results from this
#' channel; Optional.
#' @param channel_type Character. Optional. Takes one of two values:
#' \code{'any', 'show'}. Default is \code{'any'}
#' @param event_type Character. Optional. Takes one of three values:
#' \code{'completed', 'live', 'upcoming'}. Requires \code{type = "video"}.
#' @param location  Character.  Optional. Latitude and Longitude within
#' parentheses, e.g. "(37.42307,-122.08427)". Requires
#' \code{type = "video"} and \code{location_radius}.
#' @param location_radius Character.  Optional. e.g. "1500m", "5km",
#' "10000ft", "0.75mi"
#' @param published_after Character. Optional. An RFC 3339 date-time, for
#' instance "1970-01-01T00:00:00Z" or "1970-01-01T05:30:00+05:30".
#' @param published_before Character. Optional. An RFC 3339 date-time, in the
#' same format as \code{published_after}.
#' @param relevance_language Optional language preference such as `"en"`.
#'   By default, no language preference is sent.
#' @param type Restrict results to `"video"`, `"channel"` or `"playlist"`.
#'   Omit to search all three types.
#' @param order Character. Sort order. One of \code{'date', 'rating',
#' 'relevance', 'title', 'videoCount', 'viewCount'}.
#' @param video_caption Character. Optional. Takes one of three values:
#' \code{'any'} (return all videos; Default), \code{'closedCaption', 'none'}.
#' Type must be set to video.
#' @param video_type Character. Optional. Takes one of three values:
#' \code{'any'} (return all videos; Default), \code{'episode'}
#' (return episode of shows), 'movie' (return movies)
#' @param video_syndicated Character. Optional. Takes one of two values:
#' \code{'any'} (return all videos; Default), \code{'true'}
#' (return only syndicated videos)
#' @param region_code Character. Optional. An ISO 3166-1 alpha-2 country code.
#' @param video_definition Character. Optional.
#' Takes one of three values: \code{'any'} (return all videos; Default),
#' \code{'high', 'standard'}
#' @param video_duration Character. Optional. One of \code{'any', 'long',
#' 'medium', 'short'}. YouTube defines `short` as less than four minutes; it
#' does not identify the YouTube Shorts product.
#' @param video_license Character. Optional.
#' Takes one of three values: \code{'any'} (return all videos; Default),
#' \code{'creativeCommon'} (return videos with Creative Commons
#' license), \code{'youtube'} (return videos with standard YouTube license).
#' @param simplify Boolean. Return a data.frame if \code{TRUE}.
#' Default is \code{TRUE}.
#' If \code{FALSE}, it returns the search-list response as a list.
#' @param page_token specific page in the result set that should be
#' returned, optional
#' @param get_all Follow page tokens to reach an explicit `max_results`.
#'   With no result or page limit, the function returns one page.
#' @param max_pages Maximum number of pages to retrieve when get_all is TRUE.
#' Default is Inf (no page limit). Setting a lower value can reduce API quota
#' usage.
#' @param auth Authentication method: `"token"` or `"key"`.
#'
#' @return When `simplify = TRUE`, a data frame with `resource_type` and
#' `resource_id` for mixed searches. An explicit type gives `video_id`,
#' `channel_id` or `playlist_id` instead. Otherwise, a raw search-list response.
#' YouTube can return the same item on more than one page, so a search past 50
#' results may repeat some. To keep the first row for each video when `type = "video"`, use
#' `dplyr::distinct(results, video_id, .keep_all = TRUE)`.
#' The returned data.frame also has the following attributes:
#' \code{total_results}: The total number of results reported by the API
#' \code{actual_results}: The actual number of rows returned
#' \code{api_limit_reached}: Whether the YouTube API result limit was reached
#'
#' @export
#'
#' @references \url{https://developers.google.com/youtube/v3/docs/search/list}
#'
#' @examples
#' \dontrun{
#'
#' # Set API token via yt_oauth() first
#'
#' yt_search(term = "Barack Obama")
#' yt_search(term = "Barack Obama", published_after = "2016-10-01T00:00:00Z")
#' yt_search(term = "Barack Obama", published_before = "2016-09-01T00:00:00Z")
#' yt_search(
#'   term = "Barack Obama", published_before = "2016-03-01T00:00:00Z",
#'   published_after = "2016-02-01T00:00:00Z"
#' )
#' yt_search(
#'   term = "Barack Obama", published_before = "2016-02-10T00:00:00Z",
#'   published_after = "2016-01-01T00:00:00Z"
#' )
#'
#' # To check how many results were found vs. how many were returned:
#' results <- yt_search(term = "drone videos")
#' attr(results, "total_results") # Total number reported by YouTube
#' attr(results, "actual_results") # Number actually returned
#' attr(results, "api_limit_reached") # Whether API limit was reached
#' }
yt_search <- function(term = NULL, max_results = NULL, channel_id = NULL,
                      channel_type = NULL, type = NULL, order = NULL,
                      event_type = NULL,
                      location = NULL, location_radius = NULL,
                      published_after = NULL, published_before = NULL,
                      video_definition = "any", video_duration = "any",
                      video_caption = "any",
                      video_license = "any", video_syndicated = "any",
                      region_code = NULL, relevance_language = NULL,
                      video_type = "any", simplify = TRUE, get_all = TRUE,
                      page_token = NULL, max_pages = Inf, auth = "key") {
  assert_string(term, min.chars = 1, .var.name = "term")
  assert_int(max_results, null.ok = TRUE, lower = 1, upper = 500, tol = 0)
  assert_choice(type, c("video", "channel", "playlist"), null.ok = TRUE)
  assert_choice(
    order,
    c("date", "rating", "relevance", "title", "videoCount", "viewCount"),
    null.ok = TRUE
  )
  assert_logical(simplify, len = 1, .var.name = "simplify")
  assert_logical(get_all, len = 1, .var.name = "get_all")
  if (!identical(max_pages, Inf)) assert_int(max_pages, lower = 1, tol = 0)
  assert_choice(auth, c("token", "key"), .var.name = "auth")

  video_filters <- list(
    video_license, video_syndicated, video_type, video_definition, video_duration, video_caption
  )
  if (identical(type, "video")) {
    assert_choice(video_license, c("any", "creativeCommon", "youtube"), .var.name = "video_license")
    assert_choice(video_syndicated, c("any", "true"), .var.name = "video_syndicated")
    assert_choice(video_type, c("any", "episode", "movie"), .var.name = "video_type")
    assert_choice(video_definition, c("any", "high", "standard"), .var.name = "video_definition")
    assert_choice(video_duration, c("any", "long", "medium", "short"), .var.name = "video_duration")
    assert_choice(video_caption, c("any", "closedCaption", "none"), .var.name = "video_caption")
  } else {
    if (!all(vapply(video_filters, identical, logical(1), "any"))) {
      abort('Video filters require `type = "video"`.', class = "tuber_conflicting_parameters")
    }
    video_caption <- video_license <- video_definition <- video_duration <-
      video_type <- video_syndicated <- NULL
  }

  if (!is.null(published_after)) {
    validate_rfc3339_date(published_after, "published_after")
  }
  if (!is.null(published_before)) {
    validate_rfc3339_date(published_before, "published_before")
  }

  if (!is.null(location) && is.null(location_radius)) {
    abort(
      c(
        "`location_radius` is required when `location` is specified.",
        i = "For example, `location_radius = \"10km\"`."
      ),
      location = location,
      class = "tuber_missing_location_radius"
    )
  }
  video_only <- c(
    event_type = !is.null(event_type),
    location = !is.null(location),
    location_radius = !is.null(location_radius)
  )
  if (!identical(type, "video") && any(video_only)) {
    abort(
      paste0(
        "`", paste(names(video_only)[video_only], collapse = "`, `"),
        "` can only be used with `type = \"video\"`."
      ),
      class = "tuber_conflicting_parameters"
    )
  }

  # Build the query list
  querylist <- list(
    part = "snippet",
    q = term,
    channelId = channel_id,
    type = type,
    order = order,
    channelType = channel_type,
    eventType = event_type,
    location = location,
    locationRadius = location_radius,
    publishedAfter = published_after,
    publishedBefore = published_before,
    videoDefinition = video_definition,
    videoDuration = video_duration,
    videoCaption = video_caption,
    videoType = video_type,
    videoSyndicated = video_syndicated,
    videoLicense = video_license,
    regionCode = region_code,
    relevanceLanguage = relevance_language
  )

  # Remove NULL values
  querylist <- querylist[!sapply(querylist, is.null)]

  # Helper function to process search results
  process_results <- function(res_items, item_type) {
    id_fields <- c(videoId = "video", channelId = "channel", playlistId = "playlist")
    if (length(res_items) == 0) {
      result <- data.frame(
        resource_id = character(),
        published_at = character(),
        title = character(),
        description = character(),
        channel_id = character(),
        channel_title = character(),
        live_broadcast_content = character(),
        thumbnail_url = character(),
        stringsAsFactors = FALSE
      )
      if (is.null(item_type)) {
        result <- data.frame(resource_type = character(), result)
      } else if (item_type == "channel") {
        result$channel_id <- NULL
        names(result)[1] <- "channel_id"
      } else {
        names(result)[1] <- paste0(item_type, "_id")
      }
      return(result)
    }

    bind_rows(lapply(res_items, function(item) {
      field <- intersect(names(id_fields), names(item$id))
      if (!length(field)) return(NULL)
      resource_id <- item$id[[field[1]]]
      row <- data.frame(
        published_at = item$snippet$publishedAt %||% NA_character_,
        title = item$snippet$title %||% NA_character_,
        description = item$snippet$description %||% NA_character_,
        channel_id = item$snippet$channelId %||% NA_character_,
        channel_title = item$snippet$channelTitle %||% NA_character_,
        live_broadcast_content = item$snippet$liveBroadcastContent %||% NA_character_,
        thumbnail_url = item$snippet$thumbnails$high$url %||%
          item$snippet$thumbnails$medium$url %||%
          item$snippet$thumbnails$default$url %||% NA_character_,
        stringsAsFactors = FALSE
      )
      if (is.null(item_type)) {
        return(data.frame(resource_type = unname(id_fields[field[1]]), resource_id, row))
      }
      id_name <- paste0(item_type, "_id")
      row[[id_name]] <- resource_id
      row[, c(id_name, setdiff(names(row), id_name)), drop = FALSE]
    }))
  }

  collected <- collect_pages(
    "search",
    querylist,
    max_results,
    page_size = 50,
    page_token = page_token,
    max_pages = if (get_all) max_pages else 1,
    auth = auth
  )
  response <- collected$response

  if (!is.null(max_results) && get_all && collected$has_more && collected$api_calls >= max_pages &&
        length(response$items) < max_results) {
    warning(sprintf(
      paste0(
        "Only retrieved %d pages of results (got %d/%d items). ",
        "Set max_pages higher to get more results."
      ),
      max_pages,
      length(response$items),
      max_results
    ))
  }

  if (!simplify) {
    return(add_tuber_attributes(
      response,
      api_calls_made = collected$api_calls,
      function_name = "yt_search",
      results_found = length(response$items),
      pages_retrieved = collected$api_calls,
      response_format = "list"
    ))
  }

  result <- process_results(response$items, type)
  result <- add_tuber_attributes(
    result,
    api_calls_made = collected$api_calls,
    function_name = "yt_search",
    parameters = list(
      term = term,
      max_results = max_results,
      type = type,
      order = order,
      get_all = get_all,
      max_pages = max_pages
    ),
    results_found = nrow(result),
    pages_retrieved = collected$api_calls,
    search_exhausted = !collected$has_more,
    response_format = "data.frame"
  )
  attr(result, "total_results") <- response$pageInfo$totalResults %||% nrow(result)
  attr(result, "actual_results") <- nrow(result)
  attr(result, "api_limit_reached") <- nrow(result) >= 500
  result
}
