#' Helper Functions for Common YouTube Analysis Tasks
#'
#' High-level convenience functions that combine multiple API calls to provide
#' common YouTube analytics and research functionality out of the box.
#'
#' @name helper-functions
NULL

# Suppress R CMD check warnings for dplyr variables
utils::globalVariables(c(
  "search_term", "view_count", "like_count", "total_views",
  "avg_engagement", "comment_count"
))

#' Comprehensive channel analysis
#'
#' Performs a complete analysis of a YouTube channel including basic info,
#' statistics, recent videos, and performance metrics.
#'
#' @param channel_id Channel ID to analyze
#' @param max_videos Maximum number of recent videos to analyze (default: 50)
#' @param auth Authentication method: "token" (OAuth2) or "key" (API key)
#' @param include_comments Whether to fetch comment statistics (requires more quota)
#'
#' @return List containing comprehensive channel analysis
#' @export
#'
#' @examples
#' \dontrun{
#' # Basic channel analysis
#' analysis <- analyze_channel("UCuAXFkgsw1L7xaCfnd5JJOw")
#'
#' # Detailed analysis with comments
#' detailed <- analyze_channel("UCuAXFkgsw1L7xaCfnd5JJOw",
#'   max_videos = 100,
#'   include_comments = TRUE
#' )
#' }
analyze_channel <- function(channel_id,
                            max_videos = 50,
                            auth = "key",
                            include_comments = FALSE) {
  # Modern validation using checkmate
  assert_character(channel_id, len = 1, min.chars = 1, .var.name = "channel_id")
  assert_integerish(max_videos, len = 1, lower = 1, upper = 500, .var.name = "max_videos")
  assert_choice(auth, c("token", "key"), .var.name = "auth")
  assert_logical(include_comments, len = 1, .var.name = "include_comments")

  message("Analyzing channel: ", channel_id)

  # Get basic channel information
  message("Fetching channel statistics...")
  channel_info <- get_channel_details(
    channel_ids = channel_id,
    part = c("snippet", "statistics", "brandingSettings", "contentDetails"),
    simplify = TRUE,
    auth = auth
  )

  if (nrow(channel_info) == 0) {
    abort("Channel not found or inaccessible",
      channel_id = channel_id,
      class = "tuber_channel_not_found"
    )
  }

  # Get upload playlist ID
  upload_playlist_id <- channel_info$uploads_playlist[[1]] %||% NA_character_

  if (is.na(upload_playlist_id) || !nzchar(upload_playlist_id)) {
    warn("No uploads playlist found for channel. Analysis will be limited.",
      channel_id = channel_id,
      class = "tuber_no_uploads_playlist"
    )
    videos_info <- data.frame()
  } else {
    # Get recent videos
    message("Fetching recent videos (", max_videos, ")...")
    playlist_items <- list_playlist_items(
      playlist_id = upload_playlist_id,
      part = "snippet",
      max_results = max_videos,
      simplify = FALSE,
      auth = auth
    )

    if (length(playlist_items$items) > 0) {
      video_ids <- vapply(
        playlist_items$items,
        function(x) x$snippet$resourceId$videoId %||% NA_character_,
        character(1)
      )
      video_ids <- video_ids[!is.na(video_ids)]

      # Get detailed video information
      message("Fetching video statistics...")
      videos_info <- get_video_details(
        video_ids = video_ids,
        part = c("snippet", "statistics", "contentDetails"),
        simplify = TRUE,
        show_progress = FALSE,
        auth = auth
      )

      if (include_comments && nrow(videos_info) > 0) {
        message("Fetching comments...")
        # Keyed on the rows that came back, not the IDs that were asked for:
        # a private or deleted upload is in the playlist but not in the details.
        videos_info$comments_retrieved <- count_comments(videos_info$id, auth)
      }
    } else {
      videos_info <- data.frame()
    }
  }

  # Calculate performance metrics
  message("Calculating performance metrics...")
  performance_metrics <- list()

  if (nrow(videos_info) > 0) {
    videos_info$view_count_num <- video_statistic(videos_info, "viewCount")
    videos_info$like_count_num <- video_statistic(videos_info, "likeCount")
    videos_info$comment_count_num <- video_statistic(videos_info, "commentCount")

    performance_metrics <- list(
      avg_views_per_video = of_known(videos_info$view_count_num, mean),
      median_views_per_video = of_known(videos_info$view_count_num, median),
      avg_likes_per_video = of_known(videos_info$like_count_num, mean),
      avg_comments_per_video = of_known(videos_info$comment_count_num, mean),
      total_recent_views = of_known(videos_info$view_count_num, sum),
      engagement_rate = of_known(
        videos_info$like_count_num / pmax(videos_info$view_count_num, 1),
        mean
      ),
      videos_analyzed = nrow(videos_info),
      top_performing_video = if (nrow(videos_info) > 0) {
        videos_info[
          which.max(videos_info$view_count_num),
          c("snippet_title", "view_count_num")
        ]
      } else {
        NULL
      }
    )
  }

  # Compile results
  analysis_result <- list(
    channel_info = channel_info,
    recent_videos = videos_info,
    performance_metrics = performance_metrics,
    analysis_timestamp = Sys.time(),
    parameters = list(
      max_videos = max_videos,
      include_comments = include_comments,
      auth_method = auth
    )
  )

  class(analysis_result) <- c("tuber_channel_analysis", "list")

  message("Channel analysis complete!")
  analysis_result
}

#' Compare multiple channels
#'
#' Compares statistics and performance metrics across multiple YouTube channels.
#'
#' @param channel_ids Vector of channel IDs to compare
#' @param metrics Metrics to include in comparison
#' @param auth Authentication method: "token" (OAuth2) or "key" (API key)
#' @param simplify Whether to return a simplified comparison table
#'
#' @return List or data frame with channel comparison
#' @export
#'
#' @examples
#' \dontrun{
#' # Compare two channels
#' channels <- c("UCuAXFkgsw1L7xaCfnd5JJOw", "UCsXVk37bltHxD1rDPwtNM8Q")
#' comparison <- compare_channels(channels)
#'
#' # Custom metrics comparison
#' comparison <- compare_channels(channels,
#'   metrics = c("subscriber_count", "video_count", "view_count")
#' )
#' }
compare_channels <- function(channel_ids,
                             metrics = c("subscriber_count", "video_count", "view_count"),
                             auth = "key",
                             simplify = TRUE) {
  # Modern validation using checkmate
  assert_character(channel_ids, min.len = 2, .var.name = "channel_ids")
  assert_character(metrics, min.len = 1, .var.name = "metrics")
  assert_choice(auth, c("token", "key"), .var.name = "auth")
  assert_flag(simplify, .var.name = "simplify")

  # A repeated ID comes back once, and must not count as a missing channel.
  channel_ids <- unique(channel_ids)
  message("Comparing ", length(channel_ids), " channels...")

  # Get channel information
  channels_info <- get_channel_details(
    channel_ids = channel_ids,
    part = c("snippet", "statistics", "brandingSettings"),
    simplify = TRUE,
    auth = auth
  )

  if (nrow(channels_info) == 0) {
    abort(
      c(
        "No channel information could be retrieved.",
        i = "Check that the channel IDs are valid and accessible."
      ),
      channel_ids = channel_ids,
      class = "tuber_no_channel_data"
    )
  }

  if (nrow(channels_info) < length(channel_ids)) {
    missing_count <- length(channel_ids) - nrow(channels_info)
    warn("Some channels could not be found or are inaccessible",
      missing_count = missing_count,
      total_requested = length(channel_ids),
      found = nrow(channels_info),
      class = "tuber_partial_channel_data"
    )
  }

  # Calculate additional metrics
  comparison_data <- channels_info
  comparison_data$engagement_ratio <-
    comparison_data$view_count / pmax(comparison_data$subscriber_count, 1)
  comparison_data$videos_per_subscriber <-
    comparison_data$video_count / pmax(comparison_data$subscriber_count, 1)

  if (simplify) {
    # Create simplified comparison table
    comparison_table <- comparison_data[, c("title", metrics), drop = FALSE]

    # Add rankings
    for (metric in metrics) {
      if (metric %in% names(comparison_table)) {
        rank_col <- paste0(metric, "_rank")
        comparison_table[[rank_col]] <- rank(
          -as.numeric(comparison_table[[metric]]),
          na.last = "keep"
        )
      }
    }

    # Sort by first metric
    if (length(metrics) > 0 && metrics[1] %in% names(comparison_table)) {
      comparison_table <- comparison_table[order(-as.numeric(comparison_table[[metrics[1]]])), ]
    }

    result <- list(
      comparison = comparison_table,
      summary = list(
        channels_compared = nrow(comparison_data),
        comparison_date = Sys.time(),
        metrics_used = metrics
      )
    )
  } else {
    result <- list(
      detailed_data = comparison_data,
      summary = list(
        channels_compared = nrow(comparison_data),
        comparison_date = Sys.time(),
        metrics_available = names(comparison_data)
      )
    )
  }

  class(result) <- c("tuber_channel_comparison", "list")

  message("Channel comparison complete!")
  result
}

#' Trending analysis for search terms
#'
#' Analyzes trending videos and content for specific search terms or topics.
#'
#' @param search_terms Vector of search terms to analyze
#' @param max_results Maximum results per search term (default: 50)
#' @param time_period Time period for analysis: "week", "month", "year", "all"
#' @param order Sort order: "relevance", "date", "rating", "viewCount"
#' @param region_code Region code for localized trends
#' @param auth Authentication method: "token" (OAuth2) or "key" (API key)
#'
#' @return List containing trending analysis results
#' @export
#'
#' @examples
#' \dontrun{
#' # Analyze trending topics
#' trends <- analyze_trends(c("machine learning", "AI", "data science"))
#'
#' # Regional trending analysis
#' trends_us <- analyze_trends("music", region_code = "US", time_period = "week")
#' }
analyze_trends <- function(search_terms,
                           max_results = 50,
                           time_period = "month",
                           order = "viewCount",
                           region_code = NULL,
                           auth = "key") {
  # Modern validation using checkmate
  assert_character(search_terms, min.len = 1, .var.name = "search_terms")
  assert_choice(time_period, c("week", "month", "year", "all"), .var.name = "time_period")
  assert_choice(order, c("relevance", "date", "rating", "viewCount"), .var.name = "order")
  assert_integerish(max_results, len = 1, lower = 1, upper = 50, .var.name = "max_results")
  assert_choice(auth, c("token", "key"), .var.name = "auth")

  if (!is.null(region_code)) {
    assert_character(region_code, len = 1, pattern = "^[A-Z]{2}$", .var.name = "region_code")
  }

  message("Analyzing trends for ", length(search_terms), " search term(s)...")

  # Calculate date range
  published_after <- NULL
  if (time_period != "all") {
    days_back <- switch(time_period,
      "week" = 7,
      "month" = 30,
      "year" = 365
    )

    published_after <- format(Sys.Date() - days_back, "%Y-%m-%dT00:00:00Z")
  }

  # Search for each term
  all_results <- list()

  for (i in seq_along(search_terms)) {
    term <- search_terms[i]
    message("Searching for: '", term, "' (", i, "/", length(search_terms), ")")

    # Perform search
    search_results <- yt_search(
      term = term,
      max_results = max_results,
      order = order,
      published_after = published_after,
      region_code = region_code,
      auth = auth,
      simplify = TRUE
    )

    if (nrow(search_results) > 0 && "video_id" %in% names(search_results)) {
      # Get video details for statistics
      video_ids <- search_results$video_id
      video_ids <- video_ids[!is.na(video_ids)]

      if (length(video_ids) > 0) {
        videos_details <- get_video_details(
          video_ids = video_ids,
          part = c("statistics", "contentDetails"),
          simplify = TRUE,
          show_progress = FALSE,
          auth = auth
        )

        details <- data.frame(
          video_id = videos_details$id,
          view_count = video_statistic(videos_details, "viewCount"),
          like_count = video_statistic(videos_details, "likeCount"),
          comment_count = video_statistic(videos_details, "commentCount"),
          stringsAsFactors = FALSE
        )
        search_data <- data.frame(
          search_term = term,
          video_id = search_results$video_id,
          title = search_results$title %||% NA_character_,
          channel_title = search_results$channel_title %||% NA_character_,
          published_at = search_results$published_at %||% NA_character_,
          stringsAsFactors = FALSE
        )
        combined_results <- merge(
          search_data,
          details,
          by = "video_id",
          all.x = TRUE,
          sort = FALSE
        )

        all_results[[term]] <- combined_results
      }
    }

    # Add delay between searches to be respectful
    if (i < length(search_terms)) {
      Sys.sleep(0.2)
    }
  }

  # Combine all results
  if (length(all_results) > 0) {
    combined_data <- bind_rows(all_results)

    # Calculate trend metrics
    trend_summary <- combined_data |>
      group_by(search_term) |>
      summarize(
        total_videos = n(),
        avg_views = of_known(view_count, mean),
        total_views = of_known(view_count, sum),
        avg_engagement = of_known(like_count / pmax(view_count, 1), mean),
        top_video_views = of_known(view_count, max),
        .groups = "drop"
      ) |>
      arrange(desc(total_views))

    result <- list(
      detailed_results = combined_data,
      trend_summary = trend_summary,
      parameters = list(
        search_terms = search_terms,
        time_period = time_period,
        max_results = max_results,
        order = order,
        region_code = region_code,
        analysis_date = Sys.time()
      )
    )
  } else {
    result <- list(
      detailed_results = data.frame(),
      trend_summary = data.frame(),
      parameters = list(
        search_terms = search_terms,
        message = "No trending data found for the specified terms and criteria."
      )
    )
  }

  class(result) <- c("tuber_trend_analysis", "list")

  message("Trend analysis complete!")
  result
}

#' Bulk video performance analysis
#'
#' Analyzes performance metrics for multiple videos in bulk.
#'
#' @param video_ids Vector of video IDs to analyze
#' @param include_comments Whether to include comment analysis
#' @param benchmark_percentiles Percentiles to use for performance benchmarking
#' @param auth Authentication method: "token" (OAuth2) or "key" (API key)
#'
#' @return List containing bulk video analysis
#' @export
#'
#' @examples
#' \dontrun{
#' # Analyze multiple videos
#' video_ids <- c("dQw4w9WgXcQ", "M7FIvfx5J10", "kJQP7kiw5Fk")
#' analysis <- bulk_video_analysis(video_ids)
#'
#' # Include comment analysis
#' detailed <- bulk_video_analysis(video_ids, include_comments = TRUE)
#' }
bulk_video_analysis <- function(video_ids,
                                include_comments = FALSE,
                                benchmark_percentiles = c(0.25, 0.5, 0.75, 0.9),
                                auth = "key") {
  # Modern validation using checkmate
  assert_character(video_ids, min.len = 1, .var.name = "video_ids")
  assert_flag(include_comments, .var.name = "include_comments")
  assert_numeric(benchmark_percentiles, lower = 0, upper = 1, .var.name = "benchmark_percentiles")
  assert_choice(auth, c("token", "key"), .var.name = "auth")

  message("Analyzing ", length(video_ids), " videos...")

  # Get video details
  videos_data <- get_video_details(
    video_ids = video_ids,
    part = c("snippet", "statistics", "contentDetails"),
    simplify = TRUE,
    show_progress = TRUE,
    auth = auth
  )

  if (nrow(videos_data) == 0) {
    abort(
      c(
        "No video data could be retrieved.",
        i = "Check that the video IDs are valid and accessible."
      ),
      video_ids = video_ids,
      class = "tuber_no_video_data"
    )
  }

  videos_data$view_count_num <- video_statistic(videos_data, "viewCount")
  videos_data$like_count_num <- video_statistic(videos_data, "likeCount")
  videos_data$comment_count_num <- video_statistic(videos_data, "commentCount")

  if (include_comments) {
    videos_data$comments_retrieved <- count_comments(videos_data$id, auth)
  }

  # Calculate engagement metrics
  videos_data$engagement_rate <- videos_data$like_count_num / pmax(videos_data$view_count_num, 1)
  videos_data$comment_rate <- videos_data$comment_count_num / pmax(videos_data$view_count_num, 1)

  # Performance benchmarking
  benchmarks <- list(
    views = quantile(videos_data$view_count_num, benchmark_percentiles, na.rm = TRUE),
    likes = quantile(videos_data$like_count_num, benchmark_percentiles, na.rm = TRUE),
    comments = quantile(videos_data$comment_count_num, benchmark_percentiles, na.rm = TRUE),
    engagement_rate = quantile(videos_data$engagement_rate, benchmark_percentiles, na.rm = TRUE)
  )

  # Overall statistics
  summary_stats <- list(
    total_videos = nrow(videos_data),
    total_views = of_known(videos_data$view_count_num, sum),
    avg_views = of_known(videos_data$view_count_num, mean),
    median_views = of_known(videos_data$view_count_num, median),
    avg_engagement_rate = of_known(videos_data$engagement_rate, mean),
    top_performer = videos_data[
      which.max(videos_data$view_count_num),
      c("snippet_title", "view_count_num")
    ],
    low_performer = videos_data[
      which.min(videos_data$view_count_num),
      c("snippet_title", "view_count_num")
    ]
  )

  result <- list(
    video_data = videos_data,
    benchmarks = benchmarks,
    summary = summary_stats,
    analysis_date = Sys.time()
  )

  class(result) <- c("tuber_bulk_analysis", "list")

  message("Bulk video analysis complete!")
  result
}

#' Count the comments on each video
#'
#' The caller has already paid for the video data, so a failure here is a
#' warning that says what is missing. No further video is tried once the quota
#' is gone.
#'
#' @param video_ids Character vector of video IDs.
#' @param auth `"key"` or `"token"`.
#' @return An integer vector, `NA` where the comments could not be retrieved.
#' @keywords internal
#' @noRd
count_comments <- function(video_ids, auth) {
  counts <- rep(NA_integer_, length(video_ids))
  failure <- NULL
  for (i in seq_along(video_ids)) {
    comments <- tryCatch(get_all_comments(video_ids[[i]], auth = auth), error = identity)
    if (inherits(comments, "error")) {
      failure <- failure %||% comments
      if (inherits(comments, "tuber_quota_exhausted")) break
    } else {
      counts[[i]] <- nrow(comments)
    }
  }
  if (!is.null(failure)) {
    missed <- video_ids[is.na(counts)]
    warn(
      c(
        sprintf(
          "Could not retrieve comments for %d of %d videos.",
          length(missed), length(video_ids)
        ),
        i = "`comments_retrieved` is NA for them."
      ),
      video_ids = missed,
      parent = failure,
      class = "tuber_comments_incomplete"
    )
  }
  counts
}
