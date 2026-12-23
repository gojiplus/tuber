#' Upload a Caption Track
#'
#' Uploads a timed caption file using YouTube's resumable media-upload
#' protocol. The request requires OAuth 2.0 authorization.
#'
#' @param file Path to a caption file containing timing information.
#' @param video_id YouTube video ID.
#' @param caption_name Name of the caption track. YouTube limits names to 150
#'   characters.
#' @param language BCP 47 language tag for the caption track, such as `"hi"`
#'   or `"en-US"`. YouTube has no default, so it is required.
#' @param is_draft Whether the caption track should remain a draft.
#' @param on_behalf_of_content_owner Optional YouTube content-owner ID. This is
#'   only available to authorized YouTube content partners.
#' @param open_url Whether to open the video's YouTube URL after a successful
#'   upload.
#' @param chunk_size Bytes sent per request. Must be a multiple of 256 KB.
#'   Uploads resume from the last byte YouTube confirms, so a smaller chunk
#'   loses less work when a connection drops.
#' @param max_tries Consecutive failed attempts to tolerate before giving up.
#'
#' @return A list containing the final HTTP response, parsed caption resource,
#'   and video URL.
#' @export
#'
#' @references
#' <https://developers.google.com/youtube/v3/docs/captions/insert>
#'
#' @examples
#' \dontrun{
#' upload_caption(
#'   file = "captions.vtt",
#'   video_id = "dQw4w9WgXcQ",
#'   caption_name = "English",
#'   language = "en"
#' )
#' }
upload_caption <- function(
  file,
  video_id,
  caption_name,
  language,
  is_draft = FALSE,
  on_behalf_of_content_owner = NULL,
  open_url = FALSE,
  chunk_size = 8 * 1024^2,
  max_tries = 5
) {
  assert_character(file, len = 1, min.chars = 1, .var.name = "file")
  assert_character(video_id, len = 1, min.chars = 1, .var.name = "video_id")
  assert_character(
    caption_name,
    len = 1,
    min.chars = 1,
    max.chars = 150,
    .var.name = "caption_name"
  )
  assert_character(language, len = 1, min.chars = 1, .var.name = "language")
  assert_logical(is_draft, len = 1, .var.name = "is_draft")
  assert_logical(open_url, len = 1, .var.name = "open_url")
  if (!is.null(on_behalf_of_content_owner)) {
    assert_character(
      on_behalf_of_content_owner,
      len = 1,
      min.chars = 1,
      .var.name = "on_behalf_of_content_owner"
    )
  }

  if (!file.exists(file)) {
    abort(
      "Caption file does not exist",
      file_path = file,
      class = "tuber_file_not_found"
    )
  }
  if (file.size(file) > 100 * 1024^2) {
    abort(
      "Caption file exceeds YouTube's 100 MB limit",
      file_path = file,
      class = "tuber_file_too_large"
    )
  }
  if (!grepl("^[A-Za-z0-9_-]{11}$", video_id)) {
    abort(
      "Invalid YouTube video ID format",
      video_id = video_id,
      class = "tuber_invalid_video_id"
    )
  }

  metadata <- list(snippet = list(
    videoId = video_id,
    language = language,
    name = caption_name,
    isDraft = is_draft
  ))
  query <- list(uploadType = "resumable", part = "snippet")
  if (!is.null(on_behalf_of_content_owner)) {
    query$onBehalfOfContentOwner <- on_behalf_of_content_owner
  }
  caption_type <- guess_type(file, empty = "application/octet-stream")

  validate_upload(file, chunk_size, max_tries)
  yt_check_token()
  track_quota_usage("captions", "insert")

  upload_url <- tuber_upload_session(
    "captions",
    query = query,
    metadata = metadata,
    file = file,
    type = caption_type
  )

  upload_response <- tuber_upload_file(
    upload_url,
    file,
    caption_type,
    chunk_size = chunk_size,
    max_tries = max_tries
  )
  tuber_check(upload_response)
  if (resp_status(upload_response) < 200 || resp_status(upload_response) >= 300) {
    abort(
      "Failed to upload caption",
      status_code = resp_status(upload_response),
      class = "tuber_caption_upload_failed"
    )
  }

  result <- tuber_json(upload_response)
  url <- paste0("https://www.youtube.com/watch?v=", video_id)
  if (open_url) browseURL(url)

  list(request = upload_response, content = result, url = url)
}
