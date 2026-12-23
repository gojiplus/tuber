#' List Channel Members
#'
#' Retrieves a list of members for a channel associated with the authenticated user.
#' This endpoint requires OAuth 2.0 authentication and the channel must have memberships enabled.
#'
#' @param part Parts to retrieve. Valid values are "snippet". Default is "snippet".
#' @param max_results With `NULL`, read one page at YouTube's default size.
#'   Maximum total number of members to return.
#' @param page_token Specific page token to retrieve. Optional.
#' @param mode Member stream, `"all_current"` or `"updates"`.
#' @param has_access_to_level Filter by a specific membership level ID. Optional.
#' @param filter_by_member_channel_ids Optional member channel IDs whose
#' membership status should be checked. YouTube accepts at most 100 per call.
#' @param simplify Whether to return a simplified data.frame. Default is TRUE.
#'
#' @return A data.frame or list of channel members.
#' @export
#'
#' @references \url{https://developers.google.com/youtube/v3/docs/members/list}
#'
#' @examples
#' \dontrun{
#' yt_oauth("YOUR_CLIENT_ID", "YOUR_CLIENT_SECRET", scope = "channel_memberships")
#' members <- list_channel_members()
#' }
list_channel_members <- function(part = "snippet",
                                 max_results = NULL,
                                 page_token = NULL,
                                 mode = "all_current",
                                 has_access_to_level = NULL,
                                 filter_by_member_channel_ids = NULL,
                                 simplify = TRUE) {
  # Validation
  assert_character(part, min.len = 1, min.chars = 1, .var.name = "part")
  assert_int(max_results, null.ok = TRUE, lower = 1, tol = 0)
  assert_choice(mode, c("all_current", "updates"), .var.name = "mode")
  assert_flag(simplify, .var.name = "simplify")

  query <- list(
    part = paste(part, collapse = ","),
    mode = mode
  )

  if (!is.null(has_access_to_level)) {
    assert_character(has_access_to_level, len = 1, .var.name = "has_access_to_level")
    query$hasAccessToLevel <- has_access_to_level
  }
  if (!is.null(filter_by_member_channel_ids)) {
    assert_character(
      filter_by_member_channel_ids,
      min.len = 1,
      max.len = 100,
      any.missing = FALSE,
      min.chars = 1,
      .var.name = "filter_by_member_channel_ids"
    )
    query$filterByMemberChannelId <- paste(filter_by_member_channel_ids, collapse = ",")
  }

  collected <- explain_refusal(
    collect_pages("members", query, max_results, 1000, page_token = page_token, auth = "token"),
    message = paste(
      "Forbidden: Ensure the authenticated channel has Memberships",
      "enabled and you are using OAuth2."
    ),
    class = "tuber_members_forbidden"
  )

  list_result(collected, simplify, "list_channel_members", function(x) {
    data.frame(
      member_id = x$id %||% NA_character_,
      creator_channel_id = x$snippet$creatorChannelId %||% NA_character_,
      member_channel_id = x$snippet$memberDetails$channelId %||% NA_character_,
      member_channel_url = x$snippet$memberDetails$channelUrl %||% NA_character_,
      member_name = x$snippet$memberDetails$displayName %||% NA_character_,
      member_profile_image_url = x$snippet$memberDetails$profileImageUrl %||% NA_character_,
      highest_accessible_level = x$snippet$membershipsDetails$highestAccessibleLevel %||%
        NA_character_,
      highest_accessible_level_name =
        x$snippet$membershipsDetails$highestAccessibleLevelDisplayName %||% NA_character_,
      accessible_levels = I(list(
        x$snippet$membershipsDetails$accessibleLevels %||% character()
      )),
      member_since = x$snippet$membershipsDetails$membershipsDuration$memberSince %||%
      NA_character_,
      member_total_duration_months = as.integer(
        x$snippet$membershipsDetails$membershipsDuration$memberTotalDurationMonths %||% NA
      ),
      stringsAsFactors = FALSE
    )
  })
}
